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
        ) async -> Bool {
            guard let store else { return false }
            let phases = SeizurePhases(
                startMs: startMs, auraEndMs: auraSec > 0 ? startMs + Int64(auraSec) * 1000 : nil,
                seizureEndMs: startMs + Int64(seizureSec) * 1000,
                recoveryEndMs: recoverySec > 0
                    ? startMs + Int64(seizureSec + recoverySec) * 1000 : nil)
            let fields = SeizureRecordMapper.manualFields(
                patientId: patientId, timeZone: TimeZone.current.identifier, startMs: startMs,
                phases: phases, prodromeSecondsBefore: prodromeSec)
            do {
                try await store.create(type: SeizureRecordMapper.recordType, values: fields)
                await refresh()
                return true
            } catch {
                return false
            }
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
