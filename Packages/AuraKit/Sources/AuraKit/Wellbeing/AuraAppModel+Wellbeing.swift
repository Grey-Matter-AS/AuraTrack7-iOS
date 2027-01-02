// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import UserNotifications

    /// The daily wellbeing reminder (docs/spec/rules.md#wellbeing 4): local notifications for the
    /// next 7 days without a check-in. It names nothing but the check-in.
    enum AuraWellbeingReminderScheduler {
        static let prefix = "aura.wellbeing."

        static func schedule(_ times: [Int64]) async {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests().map(\.identifier)
            center.removePendingNotificationRequests(
                withIdentifiers: pending.filter { $0.hasPrefix(prefix) })
            for at in times {
                let content = UNMutableNotificationContent()
                content.title = String(localized: "Wellbeing")
                content.body = String(localized: "Time for the daily check-in.")
                content.sound = .default
                content.interruptionLevel = .active
                let date = Date(timeIntervalSince1970: Double(at) / 1000)
                let parts = Calendar.current.dateComponents(
                    [.year, .month, .day, .hour, .minute], from: date)
                try? await center.add(
                    UNNotificationRequest(
                        identifier: prefix + String(at), content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
                )
            }
        }
    }

    extension AuraAppModel {
        // MARK: Wellbeing (F-106, F-406, F-551 to F-554; rebuilt in N12d)

        var wellbeingOn: Bool { settings.bool("wellbeingEnabled") }

        /// The person tracks their menstrual cycle in the check-in (N12d D4).
        var tracksMenstrualCycle: Bool { settings.bool("trackMenstrualCycle") }

        /// The person has medications on a schedule: Missed Medication then comes from the dose
        /// records (rules.md#wellbeing 7).
        var hasScheduledMedications: Bool {
            medications.contains {
                $0.active && !$0.isRescue && !$0.regimen.scheduledTimes.isEmpty
            }
        }

        /// The factors the person has chosen (their own list, else the usual ones), before the
        /// menstrual switch and the doses are applied: what the Factors page lists.
        var wellbeingFactors: [WellbeingFactor] {
            Wellbeing.factors(
                own: settings.wellbeingFactors,
                usual: catalogue.map(Wellbeing.usualFactors) ?? [])
        }

        /// The factors asked by hand at a check-in, in group order.
        var askedFactors: [WellbeingFactor] {
            guard let catalogue else { return wellbeingFactors }
            return Wellbeing.asked(
                own: settings.wellbeingFactors, catalogue: catalogue,
                menstrualCycle: tracksMenstrualCycle,
                scheduledMedications: hasScheduledMedications)
        }

        /// Every factor the overview counts: the ones asked, and Missed Medication from the doses.
        var overviewFactors: [WellbeingFactor] {
            var list = askedFactors
            if hasScheduledMedications,
                let missed = catalogue?.wellbeingFactors.first(where: {
                    $0.code == WellbeingFactor.missedMedication
                })
            {
                list.append(missed)
            }
            return list
        }

        /// Days with a missed dose, when Missed Medication comes from the doses.
        var missedDoseDays: Set<String>? {
            hasScheduledMedications ? Wellbeing.missedMedicationDays(doseLogs) : nil
        }

        /// Whether a day had a missed dose (the check-in's "From your doses" line).
        func missedDose(on day: String) -> Bool {
            Wellbeing.missedMedicationDays(doseLogs).contains(day)
        }

        /// Today's latest check-in, for the Home card.
        var todaysCheckIn: WellbeingEntry? {
            Wellbeing.entries(on: todayKey, wellbeingEntries).first
        }

        /// This device reads the current person's Apple Health: it is their own device and Read
        /// From Apple Health is on (D-35; a Caregiver device never reads Health).
        var readsHealthForThisPerson: Bool {
            !patientId.isEmpty && ownPatientHere == patientId && settings.bool("readsHealth")
        }

        /// Saves a check-in, cleaned (rules 2). Returns whether it was saved.
        /// `keeping`: answers to factors no longer asked, kept as they were on an edited check-in.
        func saveCheckIn(_ entry: WellbeingEntry, keeping: Set<String> = []) async -> Bool {
            guard let store = recordStore else { return false }
            var cleaned = entry
            if cleaned.patientId.isEmpty { cleaned.patientId = patientId }
            cleaned.dayKey = LocalDates.dateKey(ms: entry.recordedAtMs, zone: .current)
            cleaned.factors = Wellbeing.clean(askedFactors, entry.factors)
            for code in keeping { cleaned.factors[code] = entry.factors[code] }
            if let catalogue {
                cleaned.feelings = Wellbeing.cleanFeelings(entry.feelings, catalogue: catalogue)
            }
            guard (try? await store.saveWellbeing(cleaned)) != nil else { return false }
            await refreshDetails()
            return true
        }

        func deleteCheckIn(_ id: String) async -> Bool {
            guard let store = recordStore, (try? await store.deleteWellbeing(id: id)) != nil else {
                return false
            }
            await refreshDetails()
            return true
        }

        /// The person's own factor list; an empty list means the usual ones again.
        func setOwnFactors(_ factors: [WellbeingFactor]) async -> Bool {
            await setSetting("wellbeingFactors", .array(factors.map(Wellbeing.json)))
        }

        /// Adds the Care Circle's own factor name and returns its code.
        func addOwnFactorCode(_ label: String) async -> String? {
            guard let store = recordStore,
                let code = try? await store.addCustomCode(kind: "factor", label: label)
            else { return nil }
            return code.code
        }

        /// The label of a factor: its own words, or the shared label.
        func factorLabel(_ factor: WellbeingFactor) -> String {
            if let label = factor.label, !label.isEmpty { return label }
            return AuraLabels.text(factor.code)
        }

        /// Schedules the daily reminder again, or clears it.
        func rescheduleWellbeingReminders() async {
            guard remindersEnabled else { return }
            let on = wellbeingOn && settings.bool("wellbeingDailyReminderEnabled")
            let times =
                on
                ? Wellbeing.reminderTimes(
                    nowMs: currentMs, time: settings.string("wellbeingReminderTime"),
                    entries: wellbeingEntries, zone: .current)
                : []
            await AuraWellbeingReminderScheduler.schedule(times)
        }

        // MARK: EEG diary (F-107, F-214, F-407, F-581 to F-585; a timeline since N12d)

        var eegOn: Bool { settings.bool("eegEnabled") }

        var activeEegSession: EegSession? {
            EegDiary.activeSession(eegSessions, patientId: patientId)
        }

        /// The diary entries that are moments (no length).
        var eegMomentCodes: Set<String> { catalogue.map(EegDiary.momentCodes) ?? [] }

        func eegItems(of sessionId: String) -> [EegActivity] {
            eegActivities.filter { $0.sessionId == sessionId }
        }

        /// Entries still going in a session (several may overlap).
        func openEegEntries(in sessionId: String) -> [EegActivity] {
            EegDiary.openEntries(eegActivities, sessionId: sessionId, momentCodes: eegMomentCodes)
        }

        func isEegMoment(_ entry: EegActivity) -> Bool {
            entry.kind == EegActivity.activity && eegMomentCodes.contains(entry.activityCode ?? "")
        }

        /// The doses taken during a session, from the dose records (D9).
        func eegDoses(in session: EegSession) -> [DoseLog] {
            EegDiary.doses(in: session, logs: doseLogs, nowMs: currentMs)
        }

        private func eegWrite(_ work: (RecordStore) async throws -> Void) async -> Bool {
            guard let store = recordStore else { return false }
            do {
                try await work(store)
            } catch {
                await refreshDetails()
                return false
            }
            await refreshDetails()
            return true
        }

        func startEegSession(
            title: String, preset: String, customHours: Double?, notes: String,
            recorderOffsetSec: Int? = nil
        ) async -> Bool {
            let session = EegSession(
                patientId: patientId, startMs: currentMs, durationPreset: preset,
                customHours: preset == "custom" ? customHours : nil, title: title, notes: notes,
                recorderOffsetSec: recorderOffsetSec)
            return await eegWrite { try await $0.startEegSession(session) }
        }

        func updateEegSession(_ session: EegSession) async -> Bool {
            await eegWrite { try await $0.updateEegSession(session) }
        }

        func endEegSession(_ id: String) async -> Bool {
            let now = currentMs
            let person = patientId
            let moments = eegMomentCodes
            return await eegWrite {
                try await $0.endEegSession(
                    id: id, patientId: person, atMs: now, momentCodes: moments)
            }
        }

        /// Adds an entry at its own time; `ending` are the open entries the person chose to end
        /// at its start (rules.md#eeg-diary 3).
        func addEegEntry(_ entry: EegActivity, ending: [EegActivity] = []) async -> Bool {
            var new = entry
            if new.patientId.isEmpty { new.patientId = patientId }
            let adding = new
            return await eegWrite { try await $0.addEegEntry(adding, ending: ending) }
        }

        /// Finished: an open entry ends now.
        func finishEegEntry(_ entry: EegActivity) async -> Bool {
            let now = currentMs
            return await eegWrite { try await $0.stopEegActivity(entry, atMs: now) }
        }

        func updateEegActivity(_ activity: EegActivity) async -> Bool {
            await eegWrite { try await $0.updateEegActivity(activity) }
        }

        func deleteEegActivity(_ id: String) async -> Bool {
            await eegWrite { try await $0.deleteEegActivity(id: id) }
        }

        func deleteEegSession(_ id: String) async -> Bool {
            let person = patientId
            return await eegWrite { try await $0.deleteEegSession(id: id, patientId: person) }
        }
    }
#endif
