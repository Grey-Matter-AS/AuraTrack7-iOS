// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation

    /// A rescue dose given around a seizure (F-403): from 5 minutes before the start until two
    /// hours after the seizure (or its recovery) ended, as the PWA shows it.
    struct AuraRescueDose: Identifiable, Equatable {
        let id: String
        let name: String
        let takenAtMs: Int64
        let dose: Double?
        let unit: String
        /// Seconds after the start; negative before it.
        let afterStartSec: Int
    }

    /// The medicine actions of the app (N11): what the screens call. Each writes through the
    /// store, then reads everything again and refills the reminders.
    extension AuraAppModel {
        var todayKey: String { LocalDates.dateKey(ms: currentMs, zone: .current) }

        /// Today's scheduled doses of the medicines being taken (F-104).
        func todayRows() -> [DoseRow] {
            DoseDay.rows(
                day: todayKey, medications: medications, changes: medicationChanges,
                logs: doseLogs, nowMs: currentMs, zone: .current)
        }

        func medication(_ id: String) -> Medication? { medications.first { $0.id == id } }

        /// A medicine's change records, newest first.
        func changes(of id: String) -> [MedicationChange] {
            medicationChanges.filter { $0.medicationId == id }.reversed()
        }

        /// Plans and writes a change. Returns why it was refused, or `nil` when it was saved.
        func applyChange(
            before: Medication?, next: MedicationChanges.Next, type: String,
            effectiveAtMs: Int64, note: String
        ) async -> String? {
            guard let store = recordStore else { return Self.saveProblem }
            switch MedicationChanges.plan(
                before: before, next: next, type: type, effectiveAtMs: effectiveAtMs,
                recordedAtMs: currentMs, note: note, patientId: patientId)
            {
            case .failure(let problem):
                return Self.text(problem)
            case .success(let plan):
                do {
                    try await store.apply(plan)
                } catch {
                    return Self.saveProblem
                }
                await refresh()
                return nil
            }
        }

        /// A different medicine, not a rename (F-503): the old one stops now and the new one
        /// starts now, each with its own history.
        /// Both are saved together or neither is.
        func replaceWithNew(before: Medication, next: MedicationChanges.Next) async -> String? {
            guard let store = recordStore else { return Self.saveProblem }
            let now = currentMs
            let stop = MedicationChanges.plan(
                before: before, next: .init(regimen: before.regimen), type: "stopped",
                effectiveAtMs: now, recordedAtMs: now, note: "", patientId: patientId)
            let start = MedicationChanges.plan(
                before: nil, next: next, type: "started", effectiveAtMs: now,
                recordedAtMs: now, note: "", patientId: patientId)
            let plans: [MedicationChanges.Plan]
            switch (stop, start) {
            case (.failure(let problem), _), (_, .failure(let problem)):
                return Self.text(problem)
            case (.success(let first), .success(let second)):
                plans = [first, second]
            }
            do {
                try await store.apply(plans)
            } catch {
                return Self.saveProblem
            }
            await refresh()
            return nil
        }

        /// Marks doses taken now (F-104): taken, or late after 90 minutes. A dose already filled
        /// in as missed gets its log changed (shown as Edited), never a second log.
        func markTaken(_ rows: [DoseRow]) async -> Bool {
            guard let store = recordStore, !rows.isEmpty else { return false }
            let now = currentMs
            do {
                try await store.logDoses(
                    rows.filter { $0.log == nil }.map {
                        DoseDay.taken($0, takenAtMs: now, patientId: patientId)
                    })
                for row in rows {
                    guard let log = row.log, log.status == "missed" else { continue }
                    let taken = DoseDay.taken(row, takenAtMs: now, patientId: patientId)
                    try await store.editDose(
                        id: log.id, status: taken.status, takenAtMs: now, note: log.note)
                }
            } catch {
                return false
            }
            await refresh()
            return true
        }

        /// An extra dose (F-105).
        func logExtra(_ medication: Medication, amount: Double?, atMs: Int64, note: String) async
            -> Bool
        {
            guard let store = recordStore else { return false }
            do {
                try await store.logDoses([
                    DoseDay.extra(medication, takenAtMs: atMs, amount: amount, note: note)
                ])
            } catch {
                return false
            }
            await refresh()
            return true
        }

        /// Changes a dose in Dose History (F-405): the log if there is one, else a new log.
        func setDose(_ row: DoseRow, status: String, takenAtMs: Int64, note: String) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                if let log = row.log {
                    try await store.editDose(
                        id: log.id, status: status, takenAtMs: takenAtMs, note: note)
                } else {
                    try await store.logDoses([
                        DoseLog(
                            patientId: patientId, medicationId: row.medicationId,
                            scheduledTime: row.time, scheduledDay: row.day,
                            takenAtMs: takenAtMs, status: status,
                            note: note, doseSnapshot: row.dose, unitSnapshot: row.unit)
                    ])
                }
            } catch {
                return false
            }
            await refresh()
            return true
        }

        /// A medicine entered by mistake (F-504). Its history and doses stay.
        func deleteMedication(_ id: String) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                try await store.deleteMedication(id: id)
            } catch {
                return false
            }
            await refresh()
            return true
        }

        /// Taken from a reminder: logs each of its doses still not logged, now.
        func takeReminder(_ payload: AuraDoseReminderPayload) async {
            if patientId.isEmpty { await load() }
            let rows = DoseDay.rows(
                day: payload.day,
                medications: medications.filter { payload.medicationIds.contains($0.id) },
                changes: medicationChanges, logs: doseLogs, nowMs: currentMs, zone: .current
            ).filter { $0.time == payload.time && $0.log == nil }
            _ = await markTaken(rows)
            AuraDoseReminderScheduler.removeDelivered(payload)
        }

        /// Works out the next reminders again and hands them to the system (X-110).
        func rescheduleReminders() async {
            guard remindersEnabled else { return }
            guard doseReminders else {
                await AuraDoseReminderScheduler.cancelAll()
                return
            }
            let reminders = DoseReminders.upcoming(
                nowMs: currentMs, medications: medications, changes: medicationChanges,
                logs: doseLogs, zone: .current)
            await AuraDoseReminderScheduler.schedule(reminders, style: reminderStyle)
        }

        /// Rescue medicine given around a seizure, in time order (F-403).
        func rescueGiven(for seizure: SeizureRecord) -> [AuraRescueDose] {
            let rescue = Dictionary(
                medications.filter(\.isRescue).map { ($0.id, $0.name) },
                uniquingKeysWith: { a, _ in a })
            let start = seizure.start.atMs
            let end =
                (seizure.recoveryEnd?.atMs ?? seizure.seizureEnd?.atMs ?? start) + 2 * 3_600_000
            return doseLogs.filter {
                rescue[$0.medicationId] != nil && $0.status != "missed"
                    && $0.takenAtMs >= start - 5 * 60_000 && $0.takenAtMs <= end
            }
            .map {
                AuraRescueDose(
                    id: $0.id, name: rescue[$0.medicationId] ?? "", takenAtMs: $0.takenAtMs,
                    dose: $0.doseSnapshot, unit: $0.unitSnapshot,
                    afterStartSec: Int(($0.takenAtMs - start) / 1000))
            }
        }

        /// Fake medicines for previews, the audit and the UI tests: Keppra twice a day with
        /// reminders, Buccolam as rescue medicine, and Lamictal, stopped two days ago. Returns
        /// Keppra's id.
        @discardableResult
        func seedMedicinePreview() async -> String? {
            let day: Int64 = 86_400_000
            let now = currentMs
            let keppra = Regimen(
                name: "Keppra", activeIngredient: "Levetiracetam", form: "form.tablet",
                dose: 500, unit: "mg", slotDoses: ["08:00": 500, "20:00": 750],
                slotUnits: ["08:00": "mg", "20:00": "mg"], frequency: "BD",
                scheduledTimes: ["08:00", "20:00"], scheduledDays: [0, 1, 2, 3, 4, 5, 6])
            let buccolam = Regimen(
                name: "Buccolam", activeIngredient: "Midazolam", form: "form.buccal", dose: 10,
                unit: "mg", frequency: "PRN", scheduledTimes: [], scheduledDays: [])
            let lamictal = Regimen(
                name: "Lamictal", activeIngredient: "Lamotrigine", form: "form.tablet", dose: 100,
                unit: "mg", slotDoses: ["08:00": 100], slotUnits: ["08:00": "mg"],
                frequency: "OD", scheduledTimes: ["08:00"], scheduledDays: [0, 1, 2, 3, 4, 5, 6])
            _ = await applyChange(
                before: nil, next: .init(regimen: keppra, reminderEnabled: true), type: "started",
                effectiveAtMs: now - 10 * day, note: "")
            _ = await applyChange(
                before: nil, next: .init(regimen: buccolam, isRescue: true, showInEmergency: true),
                type: "started", effectiveAtMs: now - 10 * day, note: "")
            _ = await applyChange(
                before: nil, next: .init(regimen: lamictal), type: "started",
                effectiveAtMs: now - 10 * day, note: "")
            if let stopped = medications.first(where: { $0.name == "Lamictal" }) {
                _ = await applyChange(
                    before: stopped, next: .init(regimen: lamictal), type: "stopped",
                    effectiveAtMs: now - 2 * day, note: "Fake note for the audit.")
            }
            return medications.first { $0.name == "Keppra" }?.id
        }

        static let saveProblem = String(localized: "This could not be saved. Nothing was changed.")

        static func text(_ problem: MedicationChanges.Problem) -> String {
            switch problem {
            case .nameEmpty: String(localized: "The medication needs a name.")
            case .future: String(localized: "A change cannot take effect in the future.")
            case .noTimes: String(localized: "Add at least one time, or choose When Needed.")
            case .noChange: String(localized: "Nothing was changed.")
            case .alreadyStopped: String(localized: "This medication is already stopped.")
            case .notStopped: String(localized: "This medication is still being taken.")
            }
        }
    }
#endif
