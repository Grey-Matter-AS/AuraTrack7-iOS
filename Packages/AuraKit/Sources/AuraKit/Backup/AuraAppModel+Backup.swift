// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraCrypto
    import AuraModel
    import AuraReports
    import AuraRules
    import AuraStore
    import BackgroundTasks
    import Foundation
    import UniformTypeIdentifiers

    extension UTType {
        /// The sealed backup file (`.atbak`), declared in the app's Info.plist.
        static let auraBackup = UTType(
            exportedAs: "eu.greymatter.auratrack7.backup", conformingTo: .data)
    }

    /// A file handed to the app ("Open in AuraTrack7").
    public struct AuraOpenedFile: Identifiable, Equatable {
        public let url: URL
        public var id: URL { url }
        public init(url: URL) { self.url = url }
    }

    /// One line of the restore comparison: a record type in the file, on this iPhone before, and
    /// after (docs/spec/backup.md#restore).
    struct AuraRestoreLine: Identifiable, Equatable {
        let type: String
        let inFile: Int
        let before: Int
        let after: Int
        var id: String { type }
        var known: Bool { KnownRecordTypes.all.contains(type) }
    }

    /// What a restore did, for the comparison report.
    struct AuraRestoreSummary: Equatable {
        let lines: [AuraRestoreLine]
        let report: RestoreReport
    }

    extension AuraAppModel {
        // MARK: Restore (F-802)

        /// Opens and checks a backup file the person chose; nothing is written.
        nonisolated static func openBackup(at url: URL, passphrase: String) throws -> BackupContents
        {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            guard let file = try? JSONDecoder().decode(BackupFile.self, from: data) else {
                throw BackupError.invalid("not a backup file")
            }
            return try BackupService.open(file, passphrase: passphrase)
        }

        /// The records on this iPhone now, per type, for the comparison.
        func storeCounts() async -> StoreCounts? {
            await recordStore?.counts()
        }

        /// Restores what was checked, then reloads everything. Never during a recording.
        func restore(_ contents: BackupContents) async throws -> AuraRestoreSummary {
            guard let store = recordStore, !isRecording else {
                throw BackupError.invalid("not now")
            }
            let before = await store.counts().records
            let report = try await BackupService.restore(contents, into: store)
            let after = await store.counts().records
            await reloadEverything()
            let types = Set(contents.perType.keys).union(before.keys).union(after.keys)
            let lines = types.sorted().map {
                AuraRestoreLine(
                    type: $0, inFile: contents.perType[$0] ?? 0, before: before[$0] ?? 0,
                    after: after[$0] ?? 0)
            }
            return AuraRestoreSummary(lines: lines, report: report)
        }

        /// People, settings and every list again, after a restore, an import or Clear All Data.
        func reloadEverything() async {
            guard let store = recordStore else { return }
            await loadPeopleAndSettings(store)
            await refresh()
        }

        // MARK: CSV import (F-801)

        /// What a CSV file would bring in, checked against what is here; nothing is written.
        func planImport(text: String, order: CSVReader.DateOrder) async -> CSVImportPlan? {
            guard let store = recordStore, !patientId.isEmpty else { return nil }
            let all = await store.allRecords()
            var existing = CSVExisting(keys: Set(all.map { "\($0.type)/\($0.id)" }))
            for seizure in await store.seizures() {
                existing.seizureMinutes.insert(
                    "\(seizure.patientId)|\(CSVExisting.minute(seizure.start.atMs))")
            }
            for event in await store.interictalEvents() {
                existing.betweenMinutes.insert(
                    "\(event.patientId)|\(CSVExisting.minute(event.occurredAtMs))|\(event.symptomCode)"
                )
            }
            for entry in await store.wellbeingEntries(patientId: patientId) {
                existing.wellbeingMinutes.insert(
                    "\(entry.patientId)|\(CSVExisting.minute(entry.recordedAtMs))")
            }
            // There are no Care Circles yet (N16): the person's id stands in, so the same file
            // gives the same ids on every import, also after a restore on another iPhone.
            return CSVImport.plan(
                text: text, order: order, zone: .current, careCircleId: patientId,
                patientId: patientId, existing: existing)
        }

        /// Writes the plan's records in one go: all of them, or none if any cannot be written.
        func commitImport(_ plan: CSVImportPlan) async -> Bool {
            guard let store = recordStore, !isRecording else { return false }
            do {
                try await store.createAll(plan.records.map { ($0.type, $0.id, $0.values) })
            } catch {
                return false
            }
            await reloadEverything()
            return true
        }

        // MARK: Clear All Data (F-805)

        /// Deletes every record and video on this iPhone and turns the automatic backup off. Never
        /// during a recording. Other devices keep their copies; nothing is sent anywhere.
        func clearAllData() async -> Bool {
            guard let store = recordStore, !isRecording else { return false }
            do {
                try await store.clearAll()
            } catch {
                await reloadEverything()
                return false
            }
            try? videoFiles?.deleteAll()
            AutoBackupKeychain().delete()
            await reloadEverything()
            return true
        }

        // MARK: Automatic backup (D-27)

        /// Turns the automatic backup on: the folder and the passphrase go to this iPhone's
        /// Keychain only. Makes the first backup straight away, so a wrong folder shows now.
        func turnOnAutoBackup(folder: URL, passphrase: String) async -> Bool {
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            guard let bookmark = try? folder.bookmarkData() else { return false }
            do {
                try AutoBackupKeychain().save(passphrase: passphrase, folderBookmark: bookmark)
            } catch {
                return false
            }
            await setSetting(
                "autoBackupFolderName", .string(String(folder.lastPathComponent.prefix(200))))
            await setSetting("autoBackupEnabled", .bool(true))
            let made = await runAutoBackup()
            AuraAutoBackupTask.schedule(model: self)
            return made
        }

        /// Off: the stored passphrase and folder are deleted from the Keychain.
        func turnOffAutoBackup() async {
            AutoBackupKeychain().delete()
            await setSetting("autoBackupEnabled", .bool(false))
            await setSetting("autoBackupFolderName", .string(""))
            await setSetting("autoBackupFailedAt", .int(0))
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: AuraAutoBackupTask.identifier)
        }

        /// Runs the automatic backup if it is on and due (on opening the app, and in the night).
        @discardableResult
        public func runAutoBackupIfDue() async -> Bool {
            guard settings.bool("autoBackupEnabled"),
                AutoBackup.isDue(
                    nowMs: currentMs, lastMs: Int64(settings.int("autoBackupLastAt")),
                    intervalDays: settings.int("autoBackupIntervalDays"))
            else { return true }
            return await runAutoBackup()
        }

        /// Makes the backup now. A failure is recorded and shown on Home, never silent.
        @discardableResult
        func runAutoBackup() async -> Bool {
            let secrets = AutoBackupKeychain()
            var stale = false
            guard let store = recordStore, let passphrase = secrets.passphrase(),
                let bookmark = secrets.folderBookmark(),
                let folder = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
            else {
                await setSetting("autoBackupFailedAt", .int(Int(currentMs)))
                return false
            }
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            let now = currentMs
            do {
                try await AutoBackup.run(
                    store: store, passphrase: passphrase, folder: folder,
                    keep: settings.int("autoBackupKeep"),
                    day: LocalDates.dateKey(ms: now, zone: .current),
                    catalogueVersion: catalogue?.version ?? 0, nowMs: now)
            } catch {
                await setSetting("autoBackupFailedAt", .int(Int(now)))
                return false
            }
            if stale, let fresh = try? folder.bookmarkData() {
                try? secrets.save(passphrase: passphrase, folderBookmark: fresh)
            }
            await setSetting("autoBackupLastAt", .int(Int(now)))
            await setSetting("autoBackupFailedAt", .int(0))
            // The reminder counts an automatic backup like one made by hand (F-110).
            await backupSaved()
            return true
        }

        /// A URL the system handed to the app: a backup file opens the restore screen.
        public func open(_ url: URL) {
            guard url.isFileURL, url.pathExtension.lowercased() == "atbak" else { return }
            openedBackup = AuraOpenedFile(url: url)
        }

        /// The automatic backup failed after its last success: Home says so.
        var autoBackupFailed: Bool {
            settings.bool("autoBackupEnabled")
                && settings.int("autoBackupFailedAt") > settings.int("autoBackupLastAt")
        }
    }

    /// The night-time run (`BGProcessingTask`, identifier in Info.plist). Registered before launch
    /// ends; scheduled whenever the app goes to the background with automatic backup on.
    public enum AuraAutoBackupTask {
        public static let identifier = "eu.greymatter.auratrack7.backup"

        /// Call once, before the app finishes launching.
        @MainActor public static func register() {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) {
                task in
                MainActor.assumeIsolated {
                    let work = Task { @MainActor in
                        let made = await AuraAppModel.current?.runAutoBackupIfDue() ?? false
                        task.setTaskCompleted(success: made)
                        if let model = AuraAppModel.current { schedule(model: model) }
                    }
                    task.expirationHandler = { work.cancel() }
                }
            }
        }

        /// Asks for the next run, from 2 a.m. or the interval after the last backup.
        @MainActor public static func schedule(model: AuraAppModel) {
            guard model.settings.bool("autoBackupEnabled") else { return }
            let request = BGProcessingTaskRequest(identifier: identifier)
            request.requiresNetworkConnectivity = false
            request.requiresExternalPower = false
            let last = Double(model.settings.int("autoBackupLastAt")) / 1000
            let interval = Double(max(1, model.settings.int("autoBackupIntervalDays"))) * 86_400
            request.earliestBeginDate = Date(timeIntervalSince1970: max(last + interval - 7_200, 0))
            try? BGTaskScheduler.shared.submit(request)
        }
    }
#endif
