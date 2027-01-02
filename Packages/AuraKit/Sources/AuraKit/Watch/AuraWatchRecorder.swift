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
    import WidgetKit

    /// A recording timed on the Apple Watch on its own (N9 part 1): the same engine and rules as
    /// the iPhone (alert at the plan's minutes from Start, the 12-minute stop), with haptics and
    /// notifications on the Watch. Every tap is saved on the Watch first.
    ///
    /// D-35 (care-circle.md rule 19): the watch belongs to its iPhone's person. Heart rate is read
    /// only on an own watch, for its owner's recordings; a Caregiver watch shows one Start per
    /// person. D-32 (sharing.md rule 15): a recording goes to the iPhone at once only with Send Automatically,
    /// otherwise it waits on the watch for Send to iPhone. That a recording started or ended always
    /// goes (`AuraWatchAlertMessage`). A kept recording is removed only once the iPhone says it is
    /// saved.
    @MainActor @Observable
    public final class AuraWatchRecorder: NSObject, WCSessionDelegate {
        public static let shared = AuraWatchRecorder()

        public private(set) var events: [RecordingEvent] = []
        public private(set) var session: RecordingSession?
        public private(set) var view: RecordingView?
        public private(set) var context = AuraWatchRecorder.loadContext()
        /// What was chosen on this watch: the send choice.
        public private(set) var settings = AuraWatchRecorder.loadSettings()
        /// Every recording kept on the watch, the current one included.
        public private(set) var kept: [AuraWatchKeptRecording] = []
        /// Automatic Recording outcomes waiting with their recordings (Only When I Choose).
        public private(set) var heldDetections: [AuraWatchDetectionMessage] = []
        /// Heart rate read during this recording (D-28), only on an own watch (D-35).
        public private(set) var heartRate: [HeartRateSample] = []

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
        /// The plan of the person being recorded for (each person has their own).
        public var plan: EmergencyPlan {
            EmergencyPlan(context.settings(for: session?.patientId ?? context.owner ?? ""))
        }
        public var isRecording: Bool { session?.status == .running }
        public var phoneIsRecording: Bool { context.phoneIsRecording(nowMs: nowMs) }

        /// The Start buttons, one per person, the owner first (D-35).
        public var starts: [AuraWatchPerson] { AuraWatchSharing.starts(context) }

        /// This watch is its owner's own (paired with a patient's own iPhone).
        public var isOwnWatch: Bool { !(context.owner ?? "").isEmpty }

        public var offersAutomaticRecording: Bool {
            AuraWatchSharing.offersAutomaticRecording(owner: context.owner)
        }

        /// Recordings waiting for Send to iPhone.
        public var notSentYet: [AuraWatchKeptRecording] { AuraWatchSharing.notSentYet(kept) }

        /// The current recording may leave the watch.
        public var currentReleased: Bool {
            guard let id = session?.seizureId else { return false }
            return kept.first { $0.id == id }?.released ?? false
        }

        /// The iPhone has saved the current recording.
        public var savedOnPhone: Bool {
            guard let id = session?.seizureId else { return false }
            return context.saved.contains(id)
        }

        // MARK: Choices

        /// Applies to recordings made from now on; the ones waiting stay in Not Sent Yet.
        public func setSendChoice(_ choice: AuraWatchSendChoice) {
            settings.sendChoice = choice
            Self.saveSettings(settings)
        }

        private func stopMonitoringIfNotOffered() {
            if !offersAutomaticRecording { AuraWatchMonitor.shared.stop() }
        }

        // MARK: Taps

        /// Start from outside the app (Action button, complication, Siri): for the owner or the
        /// only person, else for whoever the iPhone records for (it always starts).
        public func start() {
            start(for: AuraWatchSharing.quickStartPerson(context), atMs: nowMs, detected: false)
        }

        /// Start for a person (D-35: one Start per person on a Caregiver's watch).
        public func start(for person: String) {
            start(for: person, atMs: nowMs, detected: false)
        }

        /// Starts a recording; a detection starts it from the estimated onset, its Start marked
        /// `detected` (detection.md rule 9). An empty person is filled in by the iPhone.
        func start(for person: String, atMs: Int64, detected: Bool) {
            guard !isRecording, !phoneIsRecording else { return }
            let id = UUID().uuidString.lowercased()
            let recordedBy = AuraWatchSharing.recordedBy(owner: context.owner, patientId: person)
            let eventId =
                (detected ? SeizureRecordMapper.detectedStartPrefix : "")
                + UUID().uuidString.lowercased()
            let event = RecordingEvent(
                id: eventId, atMs: atMs,
                kind: .start(
                    seizureId: id, patientId: person, recordedBy: recordedBy,
                    timeZone: TimeZone.current.identifier))
            events = [event]
            session = RecordingEngine.reduce(nil, event)
            lastAlert = nil
            heartRate = []
            kept.append(
                AuraWatchKeptRecording(
                    message: AuraWatchRecordingMessage(recordingId: id, events: events),
                    released: AuraWatchSharing.sendsAtOnce(settings.sendChoice)))
            refresh()
            saveAndSend()
            sendAlertMessage()
            publishForComplications()
            WKInterfaceDevice.current().play(.start)
            let startMs = event.atMs
            let plan = self.plan
            // Heart rate, and the workout session that reads it, only on an own watch for its
            // owner (D-35). On anyone else's recording the scheduled notifications carry the alert.
            if AuraWatchSharing.keepsHeartRate(owner: context.owner, patientId: person) {
                Task { [weak self] in
                    await AuraWatchWorkout.shared.begin("recording") { date, bpm in
                        self?.addHeartRate(date, bpm)
                    }
                }
            }
            let scheduler = self.scheduler
            alertWork = Task {
                await scheduler.requestPermission()
                await scheduler.schedule(
                    AlertSchedule.make(startMs: startMs, plan: plan, nowMs: startMs),
                    nowMs: startMs)
            }
        }

        /// The alerts' scheduling, so a cancel always comes after it (the first permission prompt
        /// can still be open when End Seizure is tapped).
        @ObservationIgnored private var alertWork: Task<Void, Never>?

        private func cancelAlerts() {
            let scheduler = self.scheduler
            let previous = alertWork
            alertWork = Task {
                await previous?.value
                await scheduler.cancelAll()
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
            // Once the seizure has ended there is no alert, though recovery is still timed (C1).
            if current.seizureEndMs == nil, session?.seizureEndMs != nil,
                session?.status == .running
            {
                cancelAlerts()
                // The iPhone tells the caregivers, so their reminder is withdrawn too (C2).
                sendAlertMessage()
            }
            if session?.status != .running {
                sendAlertMessage()
                cancelAlerts()
                AuraWatchWorkout.shared.end("recording")
                publishForComplications()
            }
        }

        /// The complications show the running time; they get the Start only (no names, no records).
        private func publishForComplications() {
            let defaults = UserDefaults(suiteName: "group.eu.greymatter.auratrack7")
            if let session, session.status == .running {
                defaults?.set(Double(session.startMs), forKey: "aura.watch.runningStartMs")
            } else {
                defaults?.removeObject(forKey: "aura.watch.runningStartMs")
            }
            WidgetCenter.shared.reloadAllTimelines()
        }

        /// One heart-rate reading, kept as whole seconds from Start; sent with the next tap or the end.
        private func addHeartRate(_ date: Date, _ bpm: Double) {
            guard let session, session.status == .running else { return }
            let second = Int((date.timeIntervalSince1970 * 1000 - Double(session.startMs)) / 1000)
            guard second >= 0, !heartRate.contains(where: { $0.second == second }) else { return }
            heartRate.append(HeartRateSample(second: second, bpm: Int(bpm.rounded())))
            heartRate.sort { $0.second < $1.second }
            // Kept on the Watch at once; sent every 30 seconds so the iPhone is not woken for each.
            if heartRate.count % 6 == 0 { saveAndSend() } else { keepCurrent() }
        }

        private var message: AuraWatchRecordingMessage {
            AuraWatchRecordingMessage(
                recordingId: session?.seizureId ?? "", events: events, heartRate: heartRate)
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
            events = []
            heartRate = []
            letGoOfSaved()
        }

        // MARK: Send to iPhone

        /// Send to iPhone (rule 15): this recording, and the Automatic Recording outcome that
        /// started it, may leave the watch now.
        public func sendToPhone(_ id: String) {
            guard let index = kept.firstIndex(where: { $0.id == id }) else { return }
            kept[index].released = true
            Self.write(kept[index])
            transfer(kept[index].message)
            let detections = heldDetections.filter { $0.recordingId == id }
            heldDetections.removeAll { $0.recordingId == id }
            Self.saveDetections(heldDetections)
            detections.forEach { transfer($0.userInfo) }
            WKInterfaceDevice.current().play(.click)
        }

        /// Send All in Not Sent Yet: every waiting recording and Automatic Recording outcome.
        public func sendAllToPhone() {
            for item in notSentYet { sendToPhone(item.id) }
            let rest = heldDetections
            heldDetections = []
            Self.saveDetections([])
            rest.forEach { transfer($0.userInfo) }
        }

        /// An Automatic Recording outcome (detection.md rule 9): sent with Send Automatically,
        /// otherwise kept with its recording until that is sent.
        func sendDetection(_ message: AuraWatchDetectionMessage) {
            let released =
                message.recordingId.flatMap { id in kept.first { $0.id == id }?.released }
                ?? AuraWatchSharing.sendsAtOnce(settings.sendChoice)
            if released {
                transfer(message.userInfo)
            } else {
                heldDetections.append(message)
                Self.saveDetections(heldDetections)
            }
        }

        // MARK: Saving and sending

        /// Keeps the current recording on the watch, without sending.
        private func keepCurrent() {
            guard let id = session?.seizureId,
                let index = kept.firstIndex(where: { $0.id == id })
            else { return }
            kept[index].message = message
            Self.write(kept[index])
        }

        private func saveAndSend() {
            keepCurrent()
            if currentReleased { transfer(message) }
        }

        /// That the recording started or ended: always sent (rules 15, 25).
        private func sendAlertMessage() {
            guard let session else { return }
            transfer(
                AuraWatchAlertMessage(
                    recordingId: session.seizureId, patientId: session.patientId,
                    startMs: session.startMs,
                    endedAtMs: session.status == .running ? nil : (session.endedAtMs ?? nowMs),
                    seizureEndMs: session.seizureEndMs
                ).userInfo)
        }

        private func transfer(_ message: AuraWatchRecordingMessage) {
            guard !message.recordingId.isEmpty else { return }
            transfer(message.userInfo)
        }

        private func transfer(_ userInfo: [String: Any]) {
            guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
                return
            }
            WCSession.default.transferUserInfo(userInfo)
        }

        /// On launch: the recordings kept on the watch. One still running past its 12 minutes
        /// ends at once and is shown again.
        private func load() {
            Self.moveOldFile()
            kept = Self.readAll()
            heldDetections = Self.readDetections()
            guard
                let running = kept.filter(\.isRunning).max(by: { $0.startMs < $1.startMs }),
                let replayed = running.session
            else { return }
            events = running.message.events.sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
            heartRate = running.message.heartRate
            // The same stop the engine applies, kept as an event so the iPhone replays the same.
            let stop = RecordingEvent(
                id: UUID().uuidString.lowercased(),
                atMs: replayed.startMs + Int64(EmergencyPlan.autoStopSec) * 1000, kind: .autoStop)
            let settled = RecordingEngine.settle(replayed, nowMs: nowMs, eventId: stop.id)
            session = settled
            if settled != replayed {
                events.append(stop)
                saveAndSend()
                sendAlertMessage()
            }
            refresh()
            publishForComplications()
        }

        /// Sends the released recordings again (after activation, in case they never left).
        private func resendKept() {
            for item in kept where item.released && !context.saved.contains(item.id) {
                transfer(item.message)
            }
        }

        /// Removes the recordings the iPhone has saved; never the current one on screen.
        private func letGoOfSaved() {
            let gone = AuraWatchSharing.releasable(kept, saved: context.saved)
                .subtracting(session.map { [$0.seizureId] } ?? [])
            guard !gone.isEmpty else { return }
            kept.removeAll { gone.contains($0.id) }
            gone.forEach(Self.remove)
        }

        private func receive(_ context: AuraWatchContext) {
            self.context = context
            Self.saveContext(context)
            letGoOfSaved()
            stopMonitoringIfNotOffered()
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

        /// Everything here is protected until the Watch is first unlocked.
        private static let protection: Data.WritingOptions = [
            .atomic, .completeFileProtectionUntilFirstUserAuthentication,
        ]

        private static var folder: URL? {
            guard
                let base = FileManager.default.urls(
                    for: .applicationSupportDirectory, in: .userDomainMask
                ).first
            else { return nil }
            try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            return base
        }

        /// One file per kept recording.
        private static var recordingsFolder: URL? {
            guard let url = folder?.appendingPathComponent("watch-recordings", isDirectory: true)
            else { return nil }
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }

        private static func fileURL(_ id: String) -> URL? {
            // Ids are made on the watch (UUIDs); anything else is not used as a file name.
            guard UUID(uuidString: id) != nil else { return nil }
            return recordingsFolder?.appendingPathComponent("\(id).json")
        }

        private static func write(_ item: AuraWatchKeptRecording) {
            guard let url = fileURL(item.id) else { return }
            try? Data(item.json.stableText.utf8).write(to: url, options: protection)
        }

        /// Files that can't be read stay where they are (D-18); they are not listed.
        private static func readAll() -> [AuraWatchKeptRecording] {
            guard let folder = recordingsFolder,
                let urls = try? FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil)
            else { return [] }
            return urls.filter { $0.pathExtension == "json" }.compactMap { url in
                guard let data = try? Data(contentsOf: url),
                    let json = try? JSONDecoder().decode(AuraJSON.self, from: data)
                else { return nil }
                return AuraWatchKeptRecording(json: json)
            }
        }

        private static func remove(_ id: String) {
            guard let url = fileURL(id) else { return }
            try? FileManager.default.removeItem(at: url)
        }

        /// The one recording file from before Part 0: it was already sent, so it is kept as
        /// released until the iPhone says it is saved.
        private static func moveOldFile() {
            guard let old = folder?.appendingPathComponent("watch-recording.json"),
                let data = try? Data(contentsOf: old),
                let json = try? JSONDecoder().decode(AuraJSON.self, from: data),
                var item = AuraWatchKeptRecording(json: json)
            else { return }
            item.released = true
            write(item)
            try? FileManager.default.removeItem(at: old)
        }

        private static var detectionsURL: URL? {
            folder?.appendingPathComponent("watch-detections.json")
        }

        private static func saveDetections(_ items: [AuraWatchDetectionMessage]) {
            guard let url = detectionsURL else { return }
            let list = AuraJSON.array(items.map { AuraJSON.object($0.storedFields) })
            try? Data(list.stableText.utf8).write(to: url, options: protection)
        }

        private static func readDetections() -> [AuraWatchDetectionMessage] {
            guard let url = detectionsURL, let data = try? Data(contentsOf: url),
                let json = try? JSONDecoder().decode(AuraJSON.self, from: data),
                let items = json.arrayValue
            else { return [] }
            return items.compactMap(AuraWatchDetectionMessage.init(stored:))
        }

        private static var contextURL: URL? {
            folder?.appendingPathComponent("watch-context.json")
        }

        private static func loadContext() -> AuraWatchContext {
            guard let url = contextURL, let data = try? Data(contentsOf: url),
                let context = try? JSONDecoder().decode(AuraWatchContext.self, from: data)
            else { return AuraWatchContext() }
            return context
        }

        /// The context holds the Care Circle's names, so it is a protected file, not a preference.
        private static func saveContext(_ context: AuraWatchContext) {
            UserDefaults.standard.removeObject(forKey: AuraWatchContext.key)
            if let url = contextURL, let data = try? JSONEncoder().encode(context) {
                try? data.write(to: url, options: protection)
            }
        }

        private static var settingsURL: URL? {
            folder?.appendingPathComponent("watch-settings.json")
        }

        private static func loadSettings() -> AuraWatchSettings {
            guard let url = settingsURL, let data = try? Data(contentsOf: url),
                let settings = try? JSONDecoder().decode(AuraWatchSettings.self, from: data)
            else { return AuraWatchSettings() }
            return settings
        }

        private static func saveSettings(_ settings: AuraWatchSettings) {
            if let url = settingsURL, let data = try? JSONEncoder().encode(settings) {
                try? data.write(to: url, options: protection)
            }
        }
    }
#endif
