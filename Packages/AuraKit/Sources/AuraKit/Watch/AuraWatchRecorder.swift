// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import Foundation
    import Observation
    import UserNotifications
    import WatchConnectivity
    import WatchKit

    /// A recording timed on the Apple Watch on its own (N9 part 1): the same engine and rules as
    /// the iPhone (alert at the plan's minutes from Start, the 12-minute stop), with haptics and
    /// notifications on the Watch. Every tap is saved on the Watch first, then sent to the iPhone
    /// with the events so far; the system keeps the messages while the iPhone is out of range. The
    /// Watch's copy is removed once the iPhone says the recording is saved.
    @MainActor @Observable
    public final class AuraWatchRecorder: NSObject, WCSessionDelegate {
        public static let shared = AuraWatchRecorder()

        public private(set) var events: [RecordingEvent] = []
        public private(set) var session: RecordingSession?
        public private(set) var view: RecordingView?
        public private(set) var context = AuraWatchRecorder.loadContext()
        /// The iPhone has saved the last recording.
        public private(set) var savedOnPhone = false

        @ObservationIgnored private let scheduler = SystemAlertScheduler()
        @ObservationIgnored private var lastAlert: AlertState?

        override init() {
            super.init()
            load()
            if WCSession.isSupported() {
                WCSession.default.delegate = self
                WCSession.default.activate()
            }
        }

        var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
        public var plan: EmergencyPlan { EmergencyPlan(context.settings) }
        public var isRecording: Bool { session?.status == .running }
        public var phoneIsRecording: Bool { context.phoneIsRecording(nowMs: nowMs) }

        // MARK: Taps

        public func start() {
            guard !isRecording, !phoneIsRecording else { return }
            let id = UUID().uuidString.lowercased()
            let recordedBy = RecordedBy(rawValue: context.recordedBy) ?? .carer
            let event = RecordingEvent(
                id: UUID().uuidString.lowercased(), atMs: nowMs,
                kind: .start(
                    seizureId: id, patientId: context.patientId, recordedBy: recordedBy,
                    timeZone: TimeZone.current.identifier))
            events = [event]
            session = RecordingEngine.reduce(nil, event)
            savedOnPhone = false
            lastAlert = nil
            refresh()
            saveAndSend()
            WKInterfaceDevice.current().play(.start)
            let startMs = event.atMs
            let plan = self.plan
            Task {
                await scheduler.requestPermission()
                await scheduler.schedule(
                    AlertSchedule.make(startMs: startMs, plan: plan, nowMs: startMs),
                    nowMs: startMs)
            }
        }

        public func send(_ kind: RecordingEvent.Kind) {
            guard isRecording else { return }
            apply(RecordingEvent(id: UUID().uuidString.lowercased(), atMs: nowMs, kind: kind))
            WKInterfaceDevice.current().play(.click)
        }

        private func apply(_ event: RecordingEvent) {
            guard let current = session else { return }
            events.append(event)
            session = RecordingEngine.reduce(current, event)
            refresh()
            saveAndSend()
            if session?.status != .running {
                let scheduler = self.scheduler
                Task { await scheduler.cancelAll() }
            }
        }

        /// Recomputes the screen from the clock; plays the warning and alert haptics once each and
        /// sends the 12-minute stop when it is due.
        public func refresh() {
            guard let session else {
                view = nil
                return
            }
            let derived = RecordingEngine.derive(session, nowMs: nowMs, plan: plan)
            view = derived
            if session.status == .running, derived.alert != lastAlert {
                switch derived.alert {
                case .warning: WKInterfaceDevice.current().play(.notification)
                case .alert: WKInterfaceDevice.current().play(.failure)
                default: break
                }
                lastAlert = derived.alert
            }
            if derived.autoStopDue {
                apply(
                    RecordingEvent(id: UUID().uuidString.lowercased(), atMs: nowMs, kind: .autoStop)
                )
                WKInterfaceDevice.current().play(.stop)
            }
        }

        /// The finished recording's screen is closed; the copy stays until the iPhone has it.
        public func dismiss() {
            guard !isRecording else { return }
            session = nil
            view = nil
            if savedOnPhone {
                events = []
                Self.removeFile()
            }
        }

        // MARK: Saving and sending

        private func saveAndSend() {
            guard let id = session?.seizureId else { return }
            let message = AuraWatchRecordingMessage(recordingId: id, events: events)
            Self.write(message)
            guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
                return
            }
            WCSession.default.transferUserInfo(message.userInfo)
        }

        /// On launch: the recording kept on the Watch. One past its 12 minutes ends at once.
        private func load() {
            guard let message = Self.read() else { return }
            events = message.events.sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
            guard let replayed = RecordingEngine.replay(events) else { return }
            // The same stop the engine applies, kept as an event so the iPhone replays the same.
            let stop = RecordingEvent(
                id: UUID().uuidString.lowercased(),
                atMs: replayed.startMs + Int64(EmergencyPlan.autoStopSec) * 1000, kind: .autoStop)
            let settled = RecordingEngine.settle(replayed, nowMs: nowMs, eventId: stop.id)
            session = settled
            savedOnPhone = context.saved.contains(message.recordingId)
            if settled != replayed {
                events.append(stop)
                saveAndSend()
            }
            refresh()
        }

        /// Sends the kept recording again (after activation, in case it never left).
        private func resendKept() {
            guard let id = session?.seizureId ?? Self.read()?.recordingId,
                !context.saved.contains(id), !events.isEmpty
            else { return }
            WCSession.default.transferUserInfo(
                AuraWatchRecordingMessage(recordingId: id, events: events).userInfo)
        }

        private func receive(_ context: AuraWatchContext) {
            self.context = context
            Self.saveContext(context)
            if let id = Self.read()?.recordingId, context.saved.contains(id) {
                savedOnPhone = true
                if !isRecording, session == nil {
                    events = []
                    Self.removeFile()
                }
            }
        }

        // MARK: WCSessionDelegate

        nonisolated public func session(
            _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState,
            error: (any Error)?
        ) {
            let context = AuraWatchContext(applicationContext: session.receivedApplicationContext)
            Task { @MainActor in
                if let context { self.receive(context) }
                if state == .activated { self.resendKept() }
            }
        }

        nonisolated public func session(
            _ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]
        ) {
            guard let context = AuraWatchContext(applicationContext: applicationContext) else {
                return
            }
            Task { @MainActor in self.receive(context) }
        }

        // MARK: Files

        /// The recording kept on the Watch, protected until the Watch is first unlocked.
        private static var fileURL: URL? {
            guard
                let folder = FileManager.default.urls(
                    for: .applicationSupportDirectory, in: .userDomainMask
                ).first
            else { return nil }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            return folder.appendingPathComponent("watch-recording.json")
        }

        private static func write(_ message: AuraWatchRecordingMessage) {
            guard let url = fileURL else { return }
            let body: AuraJSON = .object([
                "recordingId": .string(message.recordingId),
                "events": .array(message.events.map(SeizureRecordMapper.json)),
            ])
            try? Data(body.stableText.utf8).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }

        private static func read() -> AuraWatchRecordingMessage? {
            guard let url = fileURL, let data = try? Data(contentsOf: url),
                let json = try? JSONDecoder().decode(AuraJSON.self, from: data),
                let object = json.objectValue, let id = object["recordingId"]?.stringValue,
                let items = object["events"]?.arrayValue
            else { return nil }
            return AuraWatchRecordingMessage(
                recordingId: id, events: items.compactMap(SeizureRecordMapper.event))
        }

        private static func removeFile() {
            guard let url = fileURL else { return }
            try? FileManager.default.removeItem(at: url)
        }

        private static func loadContext() -> AuraWatchContext {
            guard let data = UserDefaults.standard.data(forKey: AuraWatchContext.key),
                let context = try? JSONDecoder().decode(AuraWatchContext.self, from: data)
            else { return AuraWatchContext() }
            return context
        }

        private static func saveContext(_ context: AuraWatchContext) {
            if let data = try? JSONEncoder().encode(context) {
                UserDefaults.standard.set(data, forKey: AuraWatchContext.key)
            }
        }
    }
#endif
