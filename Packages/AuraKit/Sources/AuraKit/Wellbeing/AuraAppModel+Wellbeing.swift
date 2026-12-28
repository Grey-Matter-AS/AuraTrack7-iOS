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
        // MARK: Wellbeing (F-106, F-406, F-551 to F-554)

        var wellbeingOn: Bool { settings.bool("wellbeingEnabled") }

        /// The factors asked at a check-in: the person's own list, else the usual ten.
        var wellbeingFactors: [WellbeingFactor] {
            Wellbeing.factors(
                own: settings.wellbeingFactors, usual: catalogue?.wellbeingFactors ?? [])
        }

        /// Today's latest check-in, for the Home card.
        var todaysCheckIn: WellbeingEntry? {
            Wellbeing.entries(on: todayKey, wellbeingEntries).first
        }

        /// Saves a check-in, cleaned (rules 2). Returns whether it was saved.
        /// `keeping`: answers to factors no longer asked, kept as they were on an edited check-in.
        func saveCheckIn(_ entry: WellbeingEntry, keeping: Set<String> = []) async -> Bool {
            guard let store = recordStore else { return false }
            var cleaned = entry
            cleaned.patientId = patientId
            cleaned.dayKey = LocalDates.dateKey(ms: entry.recordedAtMs, zone: .current)
            cleaned.factors = Wellbeing.clean(wellbeingFactors, entry.factors)
            for code in keeping { cleaned.factors[code] = entry.factors[code] }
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

        /// The person's own factor list; an empty list means the usual ten again.
        func setOwnFactors(_ factors: [WellbeingFactor]) async -> Bool {
            await setSetting("wellbeingFactors", .array(factors.map(Wellbeing.json)))
        }

        /// Adds the household's own factor name and returns its code.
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

        // MARK: EEG diary (F-107, F-214, F-407, F-581 to F-585)

        var eegOn: Bool { settings.bool("eegEnabled") }

        var activeEegSession: EegSession? {
            EegDiary.activeSession(eegSessions, patientId: patientId)
        }

        func eegItems(of sessionId: String) -> [EegActivity] {
            eegActivities.filter { $0.sessionId == sessionId }
        }

        func runningEegActivity(in sessionId: String) -> EegActivity? {
            EegDiary.runningActivity(eegActivities, sessionId: sessionId)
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

        func startEegSession(title: String, preset: String, customHours: Double?, notes: String)
            async -> Bool
        {
            let session = EegSession(
                patientId: patientId, startMs: currentMs, durationPreset: preset,
                customHours: preset == "custom" ? customHours : nil, title: title, notes: notes)
            return await eegWrite { try await $0.startEegSession(session) }
        }

        func endEegSession(_ id: String) async -> Bool {
            let now = currentMs
            let person = patientId
            return await eegWrite {
                try await $0.endEegSession(id: id, patientId: person, atMs: now)
            }
        }

        func startEegActivity(
            sessionId: String, code: String?, customText: String, notes: String,
            moodCode: String? = nil
        ) async -> Bool {
            let activity = EegActivity(
                patientId: patientId, sessionId: sessionId, activityCode: code,
                customText: customText, moodCode: moodCode, notes: notes, startMs: currentMs)
            return await eegWrite { try await $0.startEegActivity(activity) }
        }

        func stopEegActivity(_ activity: EegActivity) async -> Bool {
            let now = currentMs
            return await eegWrite { try await $0.stopEegActivity(activity, atMs: now) }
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
