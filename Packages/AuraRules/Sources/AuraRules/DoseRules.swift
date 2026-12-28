// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

public enum DoseStatus: String, Sendable, Equatable {
    case taken, early, assumed, late, missed
}

/// A dose due on a day.
public struct ScheduledDose: Sendable, Equatable {
    public let medicationId: String
    public let time: String
    public let slotMs: Int64
    public let dose: Double?
    public let unit: String
}

/// A log the store should write for a dose never logged (a plan only; the store writes it once).
public struct MissedDoseDraft: Sendable, Equatable {
    public let medicationId: String
    public let scheduledTime: String
    public let day: String
    public let slotMs: Int64
    public let status: DoseStatus
    /// The dose and unit as they were then.
    public let dose: Double?
    public let unit: String
}

/// Scheduled doses and their status (docs/spec/rules.md#scheduled-doses-and-their-status).
public enum DoseRules {
    /// A dose logged up to this long after its slot (inclusive) is `taken`; later is `late`.
    public static let graceMs: Int64 = 90 * 60_000
    /// A dose marked more than this far from its slot asks first; marked this much before, it
    /// is `early`.
    public static let farMs: Int64 = 12 * 3_600_000
    /// Back-filling goes back at most this many days.
    public static let maxBackfillDays = 31

    /// Never logged: missed. More than 12 hours before the slot: early. Up to 90 minutes after
    /// it: taken. Later: late.
    public static func status(slotMs: Int64, loggedAtMs: Int64?) -> DoseStatus {
        guard let loggedAtMs else { return .missed }
        if loggedAtMs < slotMs - farMs { return .early }
        return loggedAtMs <= slotMs + graceMs ? .taken : .late
    }

    /// Whether marking a dose now is far from its slot (more than 12 hours either way), so the
    /// person is asked first.
    public static func isFar(slotMs: Int64, nowMs: Int64) -> Bool {
        abs(nowMs - slotMs) > farMs
    }

    /// The day a log stands for: its stored day; for a log without one, the day whose slot is
    /// nearest to when it was taken. An extra dose has none.
    public static func day(of log: DoseLog, zone: TimeZone) -> String? {
        guard let time = log.scheduledTime else { return nil }
        return log.scheduledDay
            ?? slotDay(scheduledTime: time, takenAtMs: log.takenAtMs, zone: zone)
    }

    /// The day whose slot is nearest to when the dose was taken, so a 23:00 dose taken at 00:20
    /// belongs to the evening before.
    public static func slotDay(scheduledTime: String, takenAtMs: Int64, zone: TimeZone) -> String? {
        let takenDay = LocalDates.dateKey(ms: takenAtMs, zone: zone)
        var best: (day: String, distance: Int64)?
        for offset in [-1, 0, 1] {
            guard let day = LocalDates.addingDays(offset, to: takenDay, zone: zone),
                let slot = LocalDates.instant(day: day, time: scheduledTime, zone: zone)
            else { continue }
            let distance = abs(slot - takenAtMs)
            if distance < (best?.distance ?? .max) { best = (day, distance) }
        }
        return best?.day
    }

    /// Doses due on a day, in time order. Active, not rescue, not PRN, and the weekday listed; each
    /// slot uses the regimen in force at that slot's time. With `includeStopped` (Dose History,
    /// docs/spec/rules.md#the-days-doses 4) stopped medicines count too, up to their stop.
    public static func scheduled(
        day: String, medications: [Medication], changes: [MedicationChange], zone: TimeZone,
        includeStopped: Bool = false
    ) -> [ScheduledDose] {
        guard let weekday = LocalDates.weekday(of: day, zone: zone) else { return [] }
        var doses: [ScheduledDose] = []
        for medication in medications
        where (medication.active || includeStopped) && !medication.isRescue {
            let own = changes.filter { $0.medicationId == medication.id }
            var times = Set(medication.regimen.scheduledTimes)
            for change in own {
                times.formUnion(change.from?.scheduledTimes ?? [])
                times.formUnion(change.to?.scheduledTimes ?? [])
            }
            for time in times {
                guard let slot = LocalDates.instant(day: day, time: time, zone: zone),
                    let regimen = RegimenRules.regimen(
                        at: slot, medication: medication, changes: own),
                    regimen.frequency != "PRN", regimen.scheduledTimes.contains(time),
                    regimen.scheduledDays.isEmpty || regimen.scheduledDays.contains(weekday)
                else { continue }
                doses.append(
                    ScheduledDose(
                        medicationId: medication.id, time: time, slotMs: slot,
                        dose: RegimenRules.slotDose(regimen, time: time),
                        unit: RegimenRules.slotUnit(regimen, time: time)))
            }
        }
        return doses.sorted { ($0.slotMs, $0.medicationId) < ($1.slotMs, $1.medicationId) }
    }

    /// Doses never logged. A dose is due once its 90 minutes have passed (a slot exactly 90 minutes
    /// old is due). Without `assume` only today is filled; with it, days back to `assumeSince`, at
    /// most 31 days.
    public static func planMissed(
        nowMs: Int64, medications: [Medication], changes: [MedicationChange], logs: [DoseLog],
        assume: Bool, assumeSince: String?, zone: TimeZone
    ) -> [MissedDoseDraft] {
        let today = LocalDates.dateKey(ms: nowMs, zone: zone)
        var firstDay = today
        if assume, let since = assumeSince {
            let limit = LocalDates.addingDays(-maxBackfillDays, to: today, zone: zone) ?? since
            firstDay = max(since, limit)
        }
        let cutoff = nowMs - graceMs
        let loggedSlots: Set<String> = Set(
            logs.compactMap { log in
                // An extra dose has no time: it never stands for a scheduled one.
                guard let time = log.scheduledTime else { return nil }
                return day(of: log, zone: zone).map { "\(log.medicationId)|\(time)|\($0)" }
            })

        var drafts: [MissedDoseDraft] = []
        var day = firstDay
        while day <= today {
            for dose in scheduled(day: day, medications: medications, changes: changes, zone: zone)
            where dose.slotMs <= cutoff
                && !loggedSlots.contains("\(dose.medicationId)|\(dose.time)|\(day)")
            {
                drafts.append(
                    MissedDoseDraft(
                        medicationId: dose.medicationId, scheduledTime: dose.time, day: day,
                        slotMs: dose.slotMs, status: assume ? .assumed : .missed,
                        dose: dose.dose, unit: dose.unit))
            }
            guard let next = LocalDates.addingDays(1, to: day, zone: zone) else { break }
            day = next
        }
        return drafts
    }
}
