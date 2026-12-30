// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation

    /// The emergency plan the recording reads, kept in step with the settings.
    @MainActor final class AuraPlanBox {
        var value = EmergencySettings()

        func update(_ settings: Settings.Resolved) {
            value = EmergencySettings(
                emergencyAlertMinutes: settings.int("emergencyAlertMinutes"),
                clusterMinCount: settings.int("clusterMinCount"),
                clusterWindowMinutes: settings.int("clusterWindowMinutes"))
        }
    }

    /// What this device keeps outside the records: which person it records for, the day it was
    /// first used, whether the old preferences were copied, and the app lock's copy (read before
    /// anything is unlocked, N12 decision 7).
    enum AuraDevicePreferences {
        private static let currentKey = "aura.people.current"
        private static let firstUseKey = "aura.firstUseMs"
        private static let migratedKey = "aura.settings.migrated"
        private static let lockOnKey = "aura.lock.enabled"
        private static let lockSecondsKey = "aura.lock.seconds"

        static var currentPatientId: String? {
            get { UserDefaults.standard.string(forKey: currentKey) }
            set { UserDefaults.standard.set(newValue, forKey: currentKey) }
        }

        static func firstUseMs(now: Int64) -> Int64 {
            if let stored = UserDefaults.standard.object(forKey: firstUseKey) as? NSNumber {
                return stored.int64Value
            }
            UserDefaults.standard.set(NSNumber(value: now), forKey: firstUseKey)
            return now
        }

        /// The set-up wizard was finished or put off once; Settings → Set Up Again runs it again.
        static var setUpDone: Bool {
            get { UserDefaults.standard.bool(forKey: "aura.setUp.done") }
            set { UserDefaults.standard.set(newValue, forKey: "aura.setUp.done") }
        }

        static var migrated: Bool {
            get { UserDefaults.standard.bool(forKey: migratedKey) }
            set { UserDefaults.standard.set(newValue, forKey: migratedKey) }
        }

        /// The app lock as it was last set; on, after a minute, until changed.
        static var lock: AppLockSettings {
            get {
                let defaults = UserDefaults.standard
                let on = defaults.object(forKey: lockOnKey) as? Bool ?? true
                let seconds = defaults.object(forKey: lockSecondsKey) as? Int ?? 60
                return AppLockSettings(
                    enabled: on, timeout: AppLockTimeout(rawValue: seconds) ?? .oneMinute)
            }
            set {
                UserDefaults.standard.set(newValue.enabled, forKey: lockOnKey)
                UserDefaults.standard.set(newValue.timeout.rawValue, forKey: lockSecondsKey)
            }
        }

        /// The preferences N10 and N11 kept here, if they were ever set: copied once into setting
        /// records, then left alone.
        static func oldPreferences() -> [(String, AuraJSON)] {
            let defaults = UserDefaults.standard
            var found: [(String, AuraJSON)] = []
            if defaults.object(forKey: "aura.history.pageSize") != nil {
                found.append(
                    ("historyPageSize", .int(defaults.integer(forKey: "aura.history.pageSize"))))
            }
            for (old, key) in [
                ("aura.widgets.showLastSeizure", "lastEntryWidget"),
                ("aura.meds.assumeDosesTaken", "assumeDosesTaken"),
                ("aura.meds.doseReminders", "doseReminders"),
            ] where defaults.object(forKey: old) != nil {
                found.append((key, .bool(defaults.bool(forKey: old))))
            }
            if let since = defaults.string(forKey: "aura.meds.assumeDosesTakenSince") {
                found.append(("assumeDosesTakenSince", .string(since)))
            }
            if let style = defaults.string(forKey: "aura.meds.reminderStyle") {
                found.append(("doseReminderStyle", .string(style)))
            }
            return found
        }
    }

    /// The quick-note labels shown until the person sets their own.
    let auraDefaultQuickNotes = ["Fell", "Cried Out", "Eyes Open", "Stiffened"]

    extension AuraAppModel {
        // MARK: People (F-601, F-111)

        /// The person being recorded for now.
        public var patient: Patient? { patients.first { $0.id == patientId } }

        /// The switcher and the colour dots show from two people on.
        var showsPeople: Bool { patients.count >= 2 }

        /// Finds the people (making the first one if there is none), picks the one this device
        /// recorded for last, copies the old preferences once, and reads the settings.
        func loadPeopleAndSettings(_ store: RecordStore) async {
            var people = await store.patients()
            if let ensured = try? await store.ensurePatient() { people = ensured }
            patients = people
            let saved = usesDevicePreferences ? AuraDevicePreferences.currentPatientId : nil
            if patientId.isEmpty || !people.contains(where: { $0.id == patientId }) {
                patientId = people.first { $0.id == saved }?.id ?? people.first?.id ?? ""
            }
            if usesDevicePreferences && !AuraDevicePreferences.migrated {
                for (key, value) in AuraDevicePreferences.oldPreferences()
                where Settings.isValid(value, for: key) {
                    try? await store.setSetting(key, value, patientId: patientId)
                }
                AuraDevicePreferences.migrated = true
            }
            await refreshPeople(store)
        }

        func refreshPeople(_ store: RecordStore) async {
            patients = await store.patients()
            settings = await store.settings(patientId: patientId)
            planBox.update(settings)
            controller?.refresh()
            _ = try? await store.sweepEegLinks(nowMs: currentMs, momentCodes: eegMomentCodes)
            wellbeingEntries = await store.wellbeingEntries(patientId: patientId)
            eegSessions = await store.eegSessions(patientId: patientId)
            eegActivities = await store.eegActivities(patientId: patientId)
            seizureStartsMs = await store.seizures(patientId: patientId)
                .filter { !$0.cancelled }.map(\.start.atMs)
            await rescheduleWellbeingReminders()
        }

        /// Records for another person from now on. Not during a recording.
        func switchPatient(to id: String) async {
            guard !isRecording, id != patientId, patients.contains(where: { $0.id == id }) else {
                return
            }
            patientId = id
            if usesDevicePreferences { AuraDevicePreferences.currentPatientId = id }
            historyPage = 1
            await refresh()
            // The Lock Screen start now records for this person.
            await mergeLockedStart()
        }

        /// Adds a person; their id, or `nil` when it could not be saved.
        func addPatient(_ person: Patient) async -> String? {
            guard let store = recordStore, let id = try? await store.addPatient(person) else {
                return nil
            }
            patients = await store.patients()
            return id
        }

        func updatePatient(_ person: Patient) async -> Bool {
            guard let store = recordStore, (try? await store.updatePatient(person)) != nil else {
                return false
            }
            patients = await store.patients()
            return true
        }

        /// How many records go with a person, and how many of them are seizures.
        func recordsOwned(by id: String) async -> (total: Int, seizures: Int) {
            await recordStore?.recordsOwned(by: id) ?? (0, 0)
        }

        /// Removes a person and all their records: only with two or more people, never during a
        /// recording. Returns whether it was done.
        func removePatient(id: String) async -> Bool {
            guard let store = recordStore, !isRecording, patients.count >= 2,
                (try? await store.removePatient(id: id)) != nil
            else { return false }
            if id == patientId {
                patientId = ""
                await loadPeopleAndSettings(store)
                if usesDevicePreferences { AuraDevicePreferences.currentPatientId = patientId }
                await mergeLockedStart()
            }
            await refresh()
            return true
        }

        // MARK: Settings (F-602 to F-607)

        /// Changes a setting. The screen shows the new value at once; the record follows. Returns
        /// whether it was saved.
        @discardableResult
        func setSetting(_ key: String, _ value: AuraJSON) async -> Bool {
            guard Settings.isValid(value, for: key), let store = recordStore else { return false }
            var values = settings.values
            values[key] = value
            settings = Settings.Resolved(values: values)
            planBox.update(settings)
            do {
                try await store.setSetting(key, value, patientId: patientId)
            } catch {
                settings = await store.settings(patientId: patientId)
                planBox.update(settings)
                return false
            }
            // The locked side's copy of the Lock Screen text follows the plan (D-26).
            if key.hasPrefix("plan") { publishLockedStart() }
            return true
        }

        /// Another person's settings (their page in People).
        func settings(of personId: String) async -> Settings.Resolved {
            guard let store = recordStore else { return Settings.Resolved(values: [:]) }
            return await store.settings(patientId: personId)
        }

        /// Changes a setting of a given person; the current person's goes through `setSetting`
        /// so the screen follows at once.
        @discardableResult
        func setSetting(_ key: String, _ value: AuraJSON, for personId: String) async -> Bool {
            if personId == patientId { return await setSetting(key, value) }
            guard Settings.isValid(value, for: key), let store = recordStore else { return false }
            do {
                try await store.setSetting(key, value, patientId: personId)
                return true
            } catch {
                return false
            }
        }

        /// For a binding: shown at once, saved in the background.
        func set(_ key: String, _ value: AuraJSON) {
            Task { await setSetting(key, value) }
        }

        /// Carer mode has the phase tiles; self mode has one Stop (F-204).
        public var recordedBy: RecordedBy {
            RecordedBy(rawValue: settings.string("recordedBy")) ?? .carer
        }

        /// The person's own quick-note labels, else the usual four.
        public var quickNoteLabels: [String] {
            let own = settings.strings("quickNoteLabels")
            return own.isEmpty ? auraDefaultQuickNotes : own
        }

        /// Seizures per History page, 5 to 100 (F-602).
        public var pageSize: Int {
            get { settings.int("historyPageSize") }
            set { set("historyPageSize", .int(newValue)) }
        }

        /// The last seizure in the Home Screen widget (X-107): off unless turned on.
        public var showInWidgets: Bool {
            get { settings.bool("lastEntryWidget") }
            set {
                set("lastEntryWidget", .bool(newValue))
                writeWidget()
            }
        }

        /// Unlogged doses become "assumed" instead of "missed" (F-507), from the day it was
        /// turned on.
        public var assumeDosesTaken: Bool {
            get { settings.bool("assumeDosesTaken") }
            set {
                Task {
                    await setSetting("assumeDosesTaken", .bool(newValue))
                    if newValue && assumeSince == nil {
                        await setSetting(
                            "assumeDosesTakenSince",
                            .string(LocalDates.dateKey(ms: currentMs, zone: .current)))
                    }
                    await refresh()
                }
            }
        }

        /// The local day "assume doses taken" was turned on.
        var assumeSince: String? {
            let day = settings.string("assumeDosesTakenSince")
            return day.isEmpty ? nil : day
        }

        /// Dose reminders on this device (F-509).
        public var doseReminders: Bool {
            get { settings.bool("doseReminders") }
            set {
                Task {
                    await setSetting("doseReminders", .bool(newValue))
                    await rescheduleReminders()
                }
            }
        }

        public var reminderStyle: AuraReminderStyle {
            get {
                AuraReminderStyle(rawValue: settings.string("doseReminderStyle")) ?? .notification
            }
            set {
                Task {
                    await setSetting("doseReminderStyle", .string(newValue.rawValue))
                    await rescheduleReminders()
                }
            }
        }

        /// A medicine's reminder was turned on: dose reminders on this iPhone go on too (asking
        /// for notifications), so a reminder set in the form is never silently off.
        func medicineReminderTurnedOn(_ on: Bool) async {
            guard on, !doseReminders else { return }
            await requestNotifications()
            await setSetting("doseReminders", .bool(true))
            await rescheduleReminders()
        }

        /// Back to alert 5 minutes, cluster 3 in 8 minutes.
        func resetPlan() async {
            for key in ["emergencyAlertMinutes", "clusterMinCount", "clusterWindowMinutes"] {
                if let fallback = Settings.definitions[key]?.defaultValue {
                    await setSetting(key, fallback)
                }
            }
        }

        // MARK: Backup (F-603)

        /// Makes the sealed backup file in a temporary folder, for the share sheet or Files.
        /// Records the time it was made.
        func makeBackup(passphrase: String) async throws -> URL {
            guard let store = recordStore else { throw BackupError.invalid("no store") }
            let file = try await BackupService.export(
                from: store, passphrase: passphrase, catalogueVersion: catalogue?.version ?? 0,
                nowMs: currentMs)
            let data = try BackupService.fileData(file)
            let day = LocalDates.dateKey(ms: currentMs, zone: .current)
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("auratrack-backup-\(day).atbak")
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            return url
        }

        /// The backup was shared or saved: the reminder counts from now.
        func backupSaved() async {
            await setSetting("lastBackupAt", .int(Int(currentMs)))
            await setSetting("backupSnoozedUntil", .int(0))
        }

        /// The backup reminder for Home (F-906).
        var backupReminder: BackupReminder.State {
            BackupReminder.state(
                nowMs: currentMs, enabled: settings.bool("backupReminderEnabled"),
                intervalDays: settings.int("backupReminderIntervalDays"),
                lastBackupMs: Int64(settings.int("lastBackupAt")),
                snoozedUntilMs: Int64(settings.int("backupSnoozedUntil")),
                firstUseMs: AuraDevicePreferences.firstUseMs(now: currentMs))
        }

        func snoozeBackupReminder() async {
            await setSetting("backupSnoozedUntil", .int(Int(currentMs + BackupReminder.snoozeMs)))
        }

        // MARK: App lock (F-607)

        /// The app lock: a setting record, and the copy read before anything is unlocked.
        func setAppLock(enabled: Bool? = nil, seconds: Int? = nil) async {
            if let enabled { await setSetting("appLockEnabled", .bool(enabled)) }
            if let seconds { await setSetting("autoLockSeconds", .int(seconds)) }
            guard usesDevicePreferences else { return }
            AuraDevicePreferences.lock = AppLockSettings(
                enabled: settings.bool("appLockEnabled"),
                timeout: AppLockTimeout(rawValue: settings.int("autoLockSeconds")) ?? .oneMinute)
        }
    }
#endif
