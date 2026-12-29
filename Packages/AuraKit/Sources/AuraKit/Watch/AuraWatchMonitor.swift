// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

// Monitoring exists only in debug builds until regulatory approval (docs/spec/detection.md rule 11).
// scripts/check-detection-flag.sh fails a Release build that contains the marker below.
#if os(watchOS) && DEBUG
    import AuraDetect
    import AuraModel
    import CoreMotion
    import Foundation
    import Observation
    import SwiftUI
    import WatchConnectivity
    import WatchKit

    /// The release check looks for this text in the binary.
    let auraDetectionMarker = "AURA_DETECTION_MONITORING_DEBUG_ONLY"

    /// Monitoring on the Watch (detection.md): the wearer starts and stops it; movement and heart
    /// rate go through the detector on the Watch and are never stored or sent. A detection shows a
    /// 20-second countdown with I'm OK; without an answer, a recording starts from the estimated
    /// onset.
    @MainActor @Observable
    final class AuraWatchMonitor {
        static let shared = AuraWatchMonitor()
        static let countdownSeconds: TimeInterval = 20

        private(set) var isMonitoring = false
        private(set) var countdownEnds: Date?
        @ObservationIgnored private var pending: Detector.Detection?
        @ObservationIgnored private var detector = Detector()
        @ObservationIgnored private let motion = CMMotionManager()
        @ObservationIgnored private var countdownTask: Task<Void, Never>?

        var available: Bool { motion.isDeviceMotionAvailable }

        func start() async {
            guard !isMonitoring, available else { return }
            _ = auraDetectionMarker
            _ = await AuraWatchWorkout.shared.requestPermission()
            detector = Detector()
            isMonitoring = true
            await AuraWatchWorkout.shared.begin("monitoring") { [weak self] date, bpm in
                self?.detector.addHeartRate(
                    atMs: Int64(date.timeIntervalSince1970 * 1000), bpm: bpm)
            }
            motion.deviceMotionUpdateInterval = 1.0 / 50
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                guard let data else { return }
                let a = data.userAcceleration
                let magnitude = (a.x * a.x + a.y * a.y + a.z * a.z).squareRoot()
                let atMs = Int64(Date().timeIntervalSince1970 * 1000)
                MainActor.assumeIsolated { self?.add(atMs: atMs, magnitude: magnitude) }
            }
        }

        func stop() {
            guard isMonitoring else { return }
            motion.stopDeviceMotionUpdates()
            AuraWatchWorkout.shared.end("monitoring")
            isMonitoring = false
        }

        private func add(atMs: Int64, magnitude: Double) {
            guard countdownEnds == nil, !AuraWatchRecorder.shared.isRecording,
                let found = detector.addMotion(atMs: atMs, magnitude: magnitude)
            else { return }
            pending = found
            let ends = Date().addingTimeInterval(Self.countdownSeconds)
            countdownEnds = ends
            countdownTask = Task { [weak self] in
                for _ in 0..<Int(Self.countdownSeconds) {
                    WKInterfaceDevice.current().play(.notification)
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { return }
                }
                self?.countdownFinished()
            }
        }

        /// I'm OK: a false alarm, kept and counted.
        func imOK() {
            countdownTask?.cancel()
            guard let found = pending else { return }
            send(found, outcome: "cancelled", recordingId: nil)
            pending = nil
            countdownEnds = nil
        }

        private func countdownFinished() {
            guard let found = pending else { return }
            pending = nil
            countdownEnds = nil
            let recorder = AuraWatchRecorder.shared
            recorder.start(atMs: found.onsetMs, detected: true)
            send(found, outcome: "recorded", recordingId: recorder.session?.seizureId)
        }

        private func send(_ found: Detector.Detection, outcome: String, recordingId: String?) {
            let message = AuraWatchDetectionMessage(
                id: UUID().uuidString.lowercased(), atMs: found.atMs, onsetMs: found.onsetMs,
                outcome: outcome, recordingId: recordingId,
                patientId: AuraWatchRecorder.shared.context.patientId, detector: found.detector)
            guard WCSession.isSupported(), WCSession.default.activationState == .activated else {
                return
            }
            WCSession.default.transferUserInfo(message.userInfo)
        }
    }

    /// Start or stop monitoring, under Start. Marked as a test feature.
    struct AuraWatchMonitorRow: View {
        @Bindable var monitor = AuraWatchMonitor.shared

        var body: some View {
            if monitor.available {
                Toggle(
                    "Monitoring (Test)",
                    isOn: Binding(
                        get: { monitor.isMonitoring },
                        set: { on in
                            if on { Task { await monitor.start() } } else { monitor.stop() }
                        })
                )
                .font(.footnote)
                .accessibilityIdentifier("aura.watch.monitor")
            }
        }
    }

    /// The countdown after a detection: one large I'm OK.
    struct AuraWatchCountdownView: View {
        @Bindable var monitor: AuraWatchMonitor

        var body: some View {
            VStack(spacing: 8) {
                if let ends = monitor.countdownEnds {
                    Text("A recording starts in")
                        .font(.footnote)
                    Text(timerInterval: Date()...ends, countsDown: true)
                        .font(.title.monospacedDigit().bold())
                }
                Button {
                    monitor.imOK()
                } label: {
                    Text("I'm OK")
                        .font(.title3.bold())
                        .frame(maxWidth: .infinity, minHeight: 60)
                }
                .buttonStyle(.borderedProminent)
                .handGestureShortcut(.primaryAction)
                .accessibilityIdentifier("aura.watch.imOK")
            }
        }
    }
#endif
