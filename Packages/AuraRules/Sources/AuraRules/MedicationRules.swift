// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// Changing a medication (docs/spec/rules.md#changing-a-medication): pure; the store writes what
/// the plan holds, the medicine and then its change record.
public enum MedicationChanges {
    public enum Problem: String, Sendable, Error {
        case nameEmpty = "name_empty"
        case future
        case noTimes = "no_times"
        case noChange = "no_change"
        case alreadyStopped = "already_stopped"
        case notStopped = "not_stopped"
    }

    /// Why a confirmed medicine is renamed (F-503).
    public enum RenameReason: String, Sendable, CaseIterable {
        case typo, brand, different
    }

    /// A clock a few minutes off is fine; a change cannot take effect later than this.
    public static let futureSlackMs: Int64 = 5 * 60_000
    public static let maxNoteLength = 5000

    /// The regimen and the flags to apply.
    public struct Next: Sendable, Equatable {
        public var regimen: Regimen
        public var isRescue: Bool
        public var showInEmergency: Bool
        public var reminderEnabled: Bool

        public init(
            regimen: Regimen, isRescue: Bool = false, showInEmergency: Bool = false,
            reminderEnabled: Bool = false
        ) {
            self.regimen = regimen
            self.isRescue = isRescue
            self.showInEmergency = showInEmergency
            self.reminderEnabled = reminderEnabled
        }
    }

    /// What to write: the medicine as it is to be (an empty id for a new one: the store gives it
    /// one and puts it in the change record too), and the change record.
    public struct Plan: Sendable, Equatable {
        public var medication: Medication
        public var isNew: Bool
        public var change: MedicationChange
    }

    /// A typo is a correction, a brand name a change; a different medicine is no rename (`nil`):
    /// the old one is stopped and a new one started.
    public static func type(renaming reason: RenameReason) -> String? {
        switch reason {
        case .typo: "correction"
        case .brand: "changed"
        case .different: nil
        }
    }

    public static func plan(
        before: Medication?, next: Next, type: String, effectiveAtMs: Int64, recordedAtMs: Int64,
        note: String, patientId: String
    ) -> Result<Plan, Problem> {
        guard effectiveAtMs <= recordedAtMs + futureSlackMs else { return .failure(.future) }
        var change = MedicationChange(
            patientId: patientId, type: type, effectiveAtMs: effectiveAtMs,
            recordedAtMs: recordedAtMs, note: String(note.prefix(maxNoteLength)))

        if type == "stopped" {
            guard var medication = before, medication.active else {
                return .failure(.alreadyStopped)
            }
            change.patientId = medication.patientId
            change.medicationId = medication.id
            change.medicationName = medication.name
            change.from = medication.regimen
            medication.active = false
            medication.stoppedAtMs = effectiveAtMs
            return .success(Plan(medication: medication, isNew: false, change: change))
        }

        var regimen = next.regimen
        regimen.name = regimen.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !regimen.name.isEmpty else { return .failure(.nameEmpty) }
        guard regimen.frequency == "PRN" || !regimen.scheduledTimes.isEmpty else {
            return .failure(.noTimes)
        }
        change.medicationName = regimen.name

        func applied(to base: Medication) -> Medication {
            var medication = base
            medication.regimen = regimen
            medication.isRescue = next.isRescue
            medication.showInEmergency = next.showInEmergency
            medication.reminderEnabled = next.reminderEnabled
            return medication
        }

        if type == "started" {
            if let before, before.active { return .failure(.notStopped) }
            var medication = applied(
                to: before ?? Medication(id: "", patientId: patientId, regimen: regimen))
            medication.patientId = patientId
            medication.active = true
            medication.startedAtMs = effectiveAtMs
            medication.stoppedAtMs = nil
            change.medicationId = medication.id
            change.to = regimen
            return .success(Plan(medication: medication, isNew: before == nil, change: change))
        }

        // Changed, or a correction of what was entered wrongly.
        guard let before else { return .failure(.noChange) }
        let fields = RegimenRules.diff(from: before.regimen, to: regimen)
        let flagsChanged =
            before.isRescue != next.isRescue || before.showInEmergency != next.showInEmergency
            || before.reminderEnabled != next.reminderEnabled
        guard !fields.isEmpty || flagsChanged else { return .failure(.noChange) }
        change.patientId = before.patientId
        change.medicationId = before.id
        change.from = before.regimen
        change.to = regimen
        change.changedFields = fields
        return .success(Plan(medication: applied(to: before), isNew: false, change: change))
    }
}

/// A dose of a day with what was logged for it (docs/spec/rules.md#the-days-doses).
public struct DoseRow: Sendable, Equatable, Identifiable {
    public static let upcoming = "upcoming"
    public static let due = "due"

    /// `<medicationId>|<time>|<day>`
    public var id: String { "\(medicationId)|\(time)|\(day)" }
    public let medicationId: String
    public let name: String
    public let day: String
    public let time: String
    public let slotMs: Int64
    public let dose: Double?
    public let unit: String
    public let log: DoseLog?
    /// `upcoming`, `due`, or the log's status (`taken`, `late`, `missed`, `assumed`, or a value
    /// from a newer version, shown as it is).
    public let state: String

    /// Taken or late: nothing more to mark.
    public var isDone: Bool { log != nil }
}

/// Taken, late, assumed and missed doses of a medicine.
public struct Adherence: Sendable, Equatable {
    public var taken = 0
    public var early = 0
    public var late = 0
    public var assumed = 0
    public var missed = 0
}

public enum DoseDay {
    /// The doses scheduled on a day, each with its log and state, in time order.
    public static func rows(
        day: String, medications: [Medication], changes: [MedicationChange], logs: [DoseLog],
        nowMs: Int64, zone: TimeZone, includeStopped: Bool = false
    ) -> [DoseRow] {
        let names = Dictionary(
            medications.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return DoseRules.scheduled(
            day: day, medications: medications, changes: changes, zone: zone,
            includeStopped: includeStopped
        ).map { dose in
            let log = logs.first {
                $0.medicationId == dose.medicationId && $0.scheduledTime == dose.time
                    && DoseRules.day(of: $0, zone: zone) == day
            }
            let state =
                log?.status ?? (dose.slotMs <= nowMs ? DoseRow.due : DoseRow.upcoming)
            return DoseRow(
                medicationId: dose.medicationId, name: names[dose.medicationId] ?? "",
                day: day, time: dose.time, slotMs: dose.slotMs, dose: dose.dose, unit: dose.unit,
                log: log, state: state)
        }
    }

    /// The log for a scheduled dose marked taken at `takenAtMs`, for the row's day: taken, early
    /// (more than 12 hours before), or late (more than 90 minutes after).
    public static func taken(
        _ row: DoseRow, takenAtMs: Int64, patientId: String, note: String = ""
    ) -> DoseLog {
        DoseLog(
            patientId: patientId, medicationId: row.medicationId, scheduledTime: row.time,
            scheduledDay: row.day, takenAtMs: takenAtMs,
            status: DoseRules.status(slotMs: row.slotMs, loggedAtMs: takenAtMs).rawValue,
            note: note, doseSnapshot: row.dose, unitSnapshot: row.unit)
    }

    /// A dose not on the schedule: rescue medicine, or one taken outside its time.
    public static func extra(
        _ medication: Medication, takenAtMs: Int64, amount: Double?, note: String = ""
    ) -> DoseLog {
        DoseLog(
            patientId: medication.patientId, medicationId: medication.id, scheduledTime: nil,
            takenAtMs: takenAtMs, status: DoseStatus.taken.rawValue, note: note,
            doseSnapshot: amount ?? medication.regimen.dose, unitSnapshot: medication.regimen.unit)
    }

    /// Dose History: every day from `toDay` back to `fromDay`, stopped medicines included.
    public static func grid(
        fromDay: String, toDay: String, medications: [Medication], changes: [MedicationChange],
        logs: [DoseLog], nowMs: Int64, zone: TimeZone
    ) -> [(day: String, rows: [DoseRow])] {
        var days: [(day: String, rows: [DoseRow])] = []
        var day = fromDay
        while day <= toDay {
            days.append(
                (
                    day,
                    rows(
                        day: day, medications: medications, changes: changes, logs: logs,
                        nowMs: nowMs, zone: zone, includeStopped: true)
                ))
            guard let next = LocalDates.addingDays(1, to: day, zone: zone) else { break }
            day = next
        }
        return days.reversed()
    }

    /// Per medicine; extra doses are not part of the schedule and are not counted.
    public static func adherence(_ logs: [DoseLog]) -> [String: Adherence] {
        var out: [String: Adherence] = [:]
        for log in logs where log.scheduledTime != nil {
            var row = out[log.medicationId] ?? Adherence()
            switch log.status {
            case "taken": row.taken += 1
            case "early": row.early += 1
            case "late": row.late += 1
            case "assumed": row.assumed += 1
            case "missed": row.missed += 1
            default: continue
            }
            out[log.medicationId] = row
        }
        return out
    }
}

/// One reminder: the doses of one person at one time (docs/spec/rules.md#dose-reminders).
public struct DoseReminder: Sendable, Equatable, Identifiable {
    public var id: String { "\(patientId)|\(day)|\(time)" }
    public let patientId: String
    public let day: String
    public let time: String
    public let slotMs: Int64
    public let medicationIds: [String]
}

public enum DoseReminders {
    public static let days = 7
    public static let limit = 24
    public static let snoozeMs: Int64 = 10 * 60_000

    /// The next reminders, in time order: doses of active medicines with reminders on, after now,
    /// not logged yet; one per person and time.
    public static func upcoming(
        nowMs: Int64, medications: [Medication], changes: [MedicationChange], logs: [DoseLog],
        zone: TimeZone, days: Int = days, limit: Int = limit
    ) -> [DoseReminder] {
        let reminded = medications.filter { $0.active && $0.reminderEnabled }
        let people = Set(reminded.map(\.patientId)).sorted()
        let today = LocalDates.dateKey(ms: nowMs, zone: zone)
        var out: [DoseReminder] = []
        for offset in 0..<max(0, days) {
            guard let day = LocalDates.addingDays(offset, to: today, zone: zone) else { continue }
            for person in people {
                let own = reminded.filter { $0.patientId == person }
                let ids = Set(own.map(\.id))
                let rows = DoseDay.rows(
                    day: day, medications: own,
                    changes: changes.filter { ids.contains($0.medicationId) },
                    logs: logs.filter { ids.contains($0.medicationId) }, nowMs: nowMs, zone: zone)
                let open = rows.filter { $0.slotMs > nowMs && $0.log == nil }
                for slot in Set(open.map(\.slotMs)).sorted() {
                    let at = open.filter { $0.slotMs == slot }
                    out.append(
                        DoseReminder(
                            patientId: person, day: day, time: at[0].time, slotMs: slot,
                            medicationIds: at.map(\.medicationId).sorted()))
                }
            }
        }
        return Array(
            out.sorted { ($0.slotMs, $0.patientId) < ($1.slotMs, $1.patientId) }
                .prefix(max(0, limit)))
    }
}
