// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import Observation

    /// One row of Home's list: a saved seizure and its danger flags.
    public struct AuraRecentSeizure: Identifiable, Equatable {
        public let summary: SeizureSummary
        public let flags: DangerFlags
        public var id: String { summary.id }
    }

    /// What the screens read: the store, the running recording, the recent seizures and what the
    /// alert relies on. If the store cannot be opened, nothing is written and Home says so.
    @MainActor @Observable
    public final class AuraAppModel {
        public private(set) var controller: RecordingController?
        public private(set) var recent: [AuraRecentSeizure] = []
        /// Records of a type this version does not know: kept, never shown, counted.
        public private(set) var unknownRecords = 0
        public private(set) var permissions = AlertPermissions()
        public private(set) var storeProblem: String?
        public private(set) var patientId = ""
        /// Carer mode has the phase tiles; self mode has one Stop (F-204). A setting from N12.
        public var recordedBy: RecordedBy = .carer
        /// Quick note labels. Placeholders until the settings of N12.
        public var quickNoteLabels = ["Fell", "Cried Out", "Eyes Open", "Stiffened"]

        @ObservationIgnored private var store: RecordStore?
        @ObservationIgnored private var lockedStart: LockedStartVault?
        @ObservationIgnored private let scheduler: any AlertScheduler
        @ObservationIgnored private let nowMs: @Sendable () -> Int64

        public var isRecording: Bool { controller?.isRecording ?? false }

        /// Locked-start drop box events merged on the last load, for a notice on Home.
        public private(set) var lockedStartMerged = 0
        /// Entries kept apart (they did not open): reported, never dropped.
        public private(set) var lockedStartKeptApart = 0
        /// Whether Start from the Lock Screen is set up, for Set-up.
        public private(set) var lockedStartReady = false

        init(
            store: RecordStore?, scheduler: any AlertScheduler, problem: String? = nil,
            lockedStart: LockedStartVault? = nil,
            now: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
        ) {
            self.lockedStart = lockedStart
            self.store = store
            self.scheduler = scheduler
            self.storeProblem = problem
            self.nowMs = now
            if let store {
                let made = RecordingController(store: store, scheduler: scheduler, now: now)
                controller = made
                AuraRecordingBridge.controller = made
            }
        }

        /// The real store: the device key in the Keychain, one sealed file per record in the app's
        /// own folder.
        public static func live() -> AuraAppModel {
            do {
                let folder = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
                    create: true
                ).appendingPathComponent("AuraTrack7/Store", isDirectory: true)
                let store = try RecordStore.open(
                    storage: try FileRecordStorage(folder: folder), keyProvider: KeychainDeviceKey()
                )
                let vault = AuraLockedStart.sharedFolder().map {
                    LockedStartVault(
                        sharedFolder: $0,
                        privateFolder: folder.deletingLastPathComponent(),
                        keyProvider: KeychainDeviceKey())
                }
                return AuraAppModel(
                    store: store, scheduler: AuraAlertScheduler(), lockedStart: vault)
            } catch {
                var text = "The store could not be opened. Nothing was changed."
                #if DEBUG
                    // The cause, for the developer only: an error code holds no record content.
                    text += " (\(error))"
                #endif
                return AuraAppModel(store: nil, scheduler: SystemAlertScheduler(), problem: text)
            }
        }

        /// Opens what is saved: finds or makes the patient, rebuilds a recording that was lost,
        /// lists the recent seizures and reads the permissions.
        public func load() async {
            guard let store else { return }
            if let existing = await store.records(ofType: "patient").first {
                patientId = existing.id
            } else if let made = try? await store.create(
                type: "patient", values: ["name": .string("")])
            {
                patientId = made.id
            }
            await mergeLockedStart()
            await controller?.recover()
            if controller?.isRecording != true { await AuraLiveActivity.end() }
            if controller?.isRecording != true { AuraLockedStart.clearMarker() }
            await refresh()
        }

        /// Takes in what was started from outside the app while the phone was locked, and keeps
        /// the shared config (public key, patient id, alert time) current. A failure here never
        /// stops the app: the entries stay where they are and the next load tries again.
        public func mergeLockedStart() async {
            guard let store, let lockedStart else { return }
            let plan = controller?.plan ?? EmergencyPlan()
            do {
                try lockedStart.publish(
                    enabled: true, patientId: patientId, alertMinutes: plan.alertMinutes,
                    recordedBy: recordedBy)
                let report = try await lockedStart.merge(into: store)
                lockedStartMerged = report.recordings
                lockedStartKeptApart += report.quarantined
                lockedStartReady = AuraLockedStart.isSetUp
            } catch {
                lockedStartReady = false
            }
        }

        public func refresh() async {
            guard let store else { return }
            let plan = controller?.plan ?? EmergencyPlan()
            recent = await store.recentSeizures(limit: 5, plan: plan).map {
                AuraRecentSeizure(summary: $0.0, flags: $0.1)
            }
            unknownRecords = await store.counts().unknownTypes
            permissions = await scheduler.permissions()
            await refreshDetails()
        }

        public func start() {
            controller?.start(patientId: patientId, recordedBy: recordedBy)
            if let session = controller?.session {
                let startedAt = Date(timeIntervalSince1970: Double(session.startMs) / 1000)
                Task { await AuraLiveActivity.start(startedAt: startedAt) }
            }
        }

        /// Sound alarms (AlarmKit): off until the person turns them on. Turning them on asks for
        /// the system's permission; without it the notifications still fire.
        public var alarmsOn = AuraAlertPreferences.alarmsOn

        public func setAlarms(_ on: Bool) async {
            alarmsOn = on
            AuraAlertPreferences.alarmsOn = on
            #if canImport(AlarmKit)
                if on { await AlarmKitAlertScheduler().requestPermission() }
            #endif
            permissions = await scheduler.permissions()
        }

        public func requestNotifications() async {
            await scheduler.requestPermission()
            permissions = await scheduler.permissions()
        }

        /// Log past seizure: saves a seizure typed in afterwards. Every time is marked as entered later.
        public func saveManual(
            startMs: Int64, prodromeSec: Int, auraSec: Int, seizureSec: Int, recoverySec: Int
        ) async -> String? {
            guard let store else { return nil }
            let phases = SeizurePhases(
                startMs: startMs, auraEndMs: auraSec > 0 ? startMs + Int64(auraSec) * 1000 : nil,
                seizureEndMs: startMs + Int64(seizureSec) * 1000,
                recoveryEndMs: recoverySec > 0
                    ? startMs + Int64(seizureSec + recoverySec) * 1000 : nil)
            let fields = SeizureRecordMapper.manualFields(
                patientId: patientId, timeZone: TimeZone.current.identifier, startMs: startMs,
                phases: phases, prodromeSecondsBefore: prodromeSec)
            do {
                let made = try await store.create(
                    type: SeizureRecordMapper.recordType, values: fields)
                await refresh()
                return made.id
            } catch {
                return nil
            }
        }

        // MARK: Editor (N8)

        /// The code catalogue shipped with the app; `nil` only if the bundle is broken.
        @ObservationIgnored public private(set) lazy var catalogue: Catalogue? =
            try? Catalogue.bundled()

        /// Seizures saved but not yet looked at (status `recorded`), newest first: Home asks for
        /// their details. Cancelled ones are left to their own question.
        public private(set) var needDetails: [SeizureRecord] = []
        /// Between-seizures entries, newest first (shown on Home until the History chart, N10).
        public private(set) var betweenEntries: [InterictalEvent] = []
        public private(set) var ownSymptoms: [CustomCode] = []
        public private(set) var ownFindings: [CustomCode] = []
        /// Goes up after every refresh, so a screen showing one record reloads it after an edit
        /// even when the lists on Home did not change.
        public private(set) var revision = 0

        /// The editor for one seizure, or `nil` if it cannot be opened.
        func editor(for id: String) async -> AuraEditorModel? {
            guard let store, let catalogue, let seizure = await store.seizure(id: id) else {
                return nil
            }
            return AuraEditorModel(store: store, catalogue: catalogue, seizure: seizure)
        }

        func seizure(id: String) async -> SeizureRecord? { await store?.seizure(id: id) }

        func history(id: String) async -> [EditHistoryLine] {
            await store?.editHistory(type: SeizureRecord.type, id: id) ?? []
        }

        func refreshDetails() async {
            guard let store else { return }
            needDetails = await store.seizures(patientId: patientId).filter {
                $0.status == "recorded" && !$0.cancelled
            }
            betweenEntries = await store.interictalEvents(patientId: patientId)
            ownSymptoms = await store.customCodes(kind: "symptom")
            ownFindings = await store.customCodes(kind: "finding")
            revision += 1
        }

        /// A between-seizures entry (F-313). Refused in the future.
        func saveBetween(
            occurredAtMs: Int64, symptomCode: String, area: BodyArea?, notes: String
        ) async -> Bool {
            guard let store else { return false }
            let event = InterictalEvent(
                id: UUID().uuidString.lowercased(), patientId: patientId,
                occurredAtMs: occurredAtMs, timeZone: TimeZone.current.identifier,
                symptomCode: symptomCode, area: area, notes: notes,
                recordedBy: recordedBy.rawValue)
            do {
                try await store.addInterictalEvent(event, nowMs: nowMs())
                await refreshDetails()
                return true
            } catch {
                return false
            }
        }

        func addOwnSymptom(_ label: String) async -> String? {
            guard let store,
                let code = try? await store.addCustomCode(kind: "symptom", label: label)
            else { return nil }
            ownSymptoms = await store.customCodes(kind: "symptom")
            return code.code
        }

        /// A seizure with symptoms, findings and two profiles, all fake, for the editor's audit
        /// screens. Returns its id.
        func seedEditorPreview() async -> String? {
            guard let store, let catalogue else { return nil }
            let start = nowMs() - 3_600_000
            _ = try? await store.addProfile(
                patientId: patientId, name: "Usual Seizure",
                ilae: IlaeAnswers(seizureClass: "focal", recall: "no"),
                signs: [SignItem(code: "symptom.eyes.staring_blankly", phase: "seizure")])
            _ = try? await store.addProfile(
                patientId: patientId, name: "Big One",
                ilae: IlaeAnswers(seizureClass: "generalized", generalized: "tonic_clonic"),
                signs: [])
            var fields = SeizureRecordMapper.manualFields(
                patientId: patientId, timeZone: "UTC", startMs: start,
                phases: SeizurePhases(
                    startMs: start, auraEndMs: start + 20_000, seizureEndMs: start + 95_000,
                    recoveryEndMs: start + 400_000),
                prodromeSecondsBefore: 600)
            let items = [
                DraftItem(
                    id: "p1", code: "symptom.awareness.confused_dream_like", phase: "prodrome"),
                DraftItem(id: "a1", code: "symptom.hearing_and_smell.strange_smell", phase: "aura"),
                DraftItem(
                    id: "s1", code: "symptom.eyes.staring_blankly", phase: "seizure",
                    area: SeizureEditing.startingArea(
                        code: "symptom.eyes.staring_blankly", catalogue: catalogue),
                    gap: .s10),
                DraftItem(
                    id: "s2", code: "symptom.big_shaking_jerking.rhythmic_shaking",
                    phase: "seizure",
                    area: BodyArea(region: "body.arms", subRegion: "body.arms.left_arm"), gap: .same
                ),
                DraftItem(
                    id: "r1", code: "symptom.awareness.total_blackout", phase: "recovery", gap: .m1),
            ]
            fields["symptoms"] = .array(SeizureEditing.entries(items).map(\.json))
            fields["afterFindings"] = .array([FindingEntry(code: "after.drowsy").json])
            fields["notes"] = .string("Fake note for the audit.")
            let made = try? await store.create(type: SeizureRecord.type, values: fields)
            await refresh()
            return made?.id
        }

        // MARK: Profiles and saved sets screens

        func profiles() async -> [SeizureProfile] {
            await store?.profiles(patientId: patientId) ?? []
        }

        /// Saves a profile; the reason it could not be saved, or `nil` when it was.
        func saveProfile(_ profile: SeizureProfile) async -> String? {
            await saving { try await $0.saveProfile(profile) }
        }

        private func saving(_ work: (RecordStore) async throws -> Void) async -> String? {
            guard let store else {
                return String(localized: "It could not be saved. Nothing was changed.")
            }
            do {
                try await work(store)
                return nil
            } catch EditorStoreError.newerDetails {
                return String(
                    localized:
                        "This was recorded by a newer version of the app. Update the app to edit it. Nothing was saved."
                )
            } catch {
                return String(localized: "It could not be saved. Nothing was changed.")
            }
        }

        func deleteProfile(_ id: String) async -> Bool {
            (try? await store?.delete(type: SeizureProfile.type, id: id)) != nil
        }

        func reorderProfiles(_ ids: [String]) async -> Bool {
            (try? await store?.reorderProfiles(ids)) != nil
        }

        func symptomSets() async -> [SymptomSet] {
            await store?.symptomSets(patientId: patientId) ?? []
        }

        func saveSymptomSet(_ set: SymptomSet) async -> String? {
            await saving { try await $0.saveSymptomSet(set) }
        }

        func deleteSymptomSet(_ id: String) async -> Bool {
            (try? await store?.delete(type: SymptomSet.type, id: id)) != nil
        }

        /// A model with an in-memory store, for previews and the audit. `startedSecondsAgo` begins a
        /// recording that long ago on a clock that can be moved.
        public static func preview(
            seeded: Bool = true, recordingStartedSecondsAgo: Int? = nil
        ) -> AuraAppModel {
            let clock = PreviewClock()
            let now: @Sendable () -> Int64 = { clock.now() }
            guard
                let store = try? RecordStore.open(
                    storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey(), now: now)
            else { return AuraAppModel(store: nil, scheduler: NoAlertScheduler()) }
            let model = AuraAppModel(store: store, scheduler: NoAlertScheduler(), now: now)
            Task { @MainActor in
                await model.load()
                if seeded {
                    for (daysAgo, length) in [(1, 95), (3, 310), (9, 60)] {
                        let start = clock.now() - Int64(daysAgo) * 86_400_000
                        let phases = SeizurePhases(
                            startMs: start, seizureEndMs: start + Int64(length) * 1000)
                        _ = try? await store.create(
                            type: SeizureRecordMapper.recordType,
                            values: SeizureRecordMapper.manualFields(
                                patientId: model.patientId, timeZone: "UTC", startMs: start,
                                phases: phases))
                    }
                    await model.refresh()
                }
                if let ago = recordingStartedSecondsAgo {
                    model.start()
                    clock.shift(seconds: ago)
                    model.controller?.refresh()
                }
            }
            return model
        }
    }

    /// A clock that can be moved forward, for previews and the audit.
    private final class PreviewClock: @unchecked Sendable {
        private let lock = NSLock()
        private var offsetMs: Int64 = 0

        func now() -> Int64 {
            lock.lock()
            defer { lock.unlock() }
            return Int64(Date().timeIntervalSince1970 * 1000) + offsetMs
        }

        func shift(seconds: Int) {
            lock.lock()
            defer { lock.unlock() }
            offsetMs += Int64(seconds) * 1000
        }
    }
#endif
