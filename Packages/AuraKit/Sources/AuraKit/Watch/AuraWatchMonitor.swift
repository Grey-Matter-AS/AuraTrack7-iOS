// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

// Automatic Recording (docs/spec/detection.md, D-30): in every build, off until the wearer turns it
// on and accepts the notice. On screen it is never called detection.
#if os(watchOS)
    import AuraDetect
    import AuraModel
    import CoreMotion
    import Foundation
    import Observation
    import SwiftUI
    import WatchKit

    /// Automatic Recording on the Watch (detection.md): the wearer turns it on and off; movement and heart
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
            // Only on an own watch, for its owner (D-35, care-circle.md rule 19).
            guard !isMonitoring, available, AuraWatchRecorder.shared.offersAutomaticRecording
            else { return }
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
            recorder.start(
                for: recorder.context.owner ?? "", atMs: found.onsetMs, detected: true)
            send(found, outcome: "recorded", recordingId: recorder.session?.seizureId)
        }

        private func send(_ found: Detector.Detection, outcome: String, recordingId: String?) {
            let message = AuraWatchDetectionMessage(
                id: UUID().uuidString.lowercased(), atMs: found.atMs, onsetMs: found.onsetMs,
                outcome: outcome, recordingId: recordingId,
                patientId: AuraWatchRecorder.shared.context.owner ?? "", detector: found.detector)
            // Follows the send choice, like the recordings (D-32, sharing.md rule 15).
            AuraWatchRecorder.shared.sendDetection(message)
        }
    }

    /// Automatic Recording on or off, under Start. Off by default; the first time it is turned on
    /// the wearer reads and accepts the notice (detection.md rule 11).
    /// Offered only on an own watch (D-35, care-circle.md rule 19).
    struct AuraWatchMonitorRow: View {
        @Bindable var monitor = AuraWatchMonitor.shared
        var recorder = AuraWatchRecorder.shared
        @AppStorage("aura.watch.automaticRecording.noticeAccepted") private var accepted = false
        @State private var showNotice = false

        var body: some View {
            if monitor.available, !recorder.offersAutomaticRecording {
                Text("Automatic Recording is only on the own watch of someone with seizures.")
                    .font(.footnote)
                    .accessibilityIdentifier("aura.watch.monitor.notWearer")
            } else if monitor.available {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle(
                        "Automatic Recording",
                        isOn: Binding(
                            get: { monitor.isMonitoring },
                            set: { on in
                                if !on {
                                    monitor.stop()
                                } else if accepted {
                                    Task { await monitor.start() }
                                } else {
                                    showNotice = true
                                }
                            })
                    )
                    .accessibilityIdentifier("aura.watch.monitor")
                    Text("Starts a recording when strong, rhythmic movement is noticed.")
                        .font(.footnote)
                }
                .sheet(isPresented: $showNotice) {
                    AuraWatchAutomaticRecordingNotice {
                        accepted = true
                        showNotice = false
                        Task { await monitor.start() }
                    }
                }
            }
        }
    }

    /// What Automatic Recording does and does not do, before it is first turned on.
    struct AuraWatchAutomaticRecordingNotice: View {
        let turnOn: () -> Void
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Automatic Recording")
                        .font(.headline)
                    Text(
                        "While it is on, Apple Watch looks for strong, rhythmic movement with a rise in heart rate. When it notices them, it counts down for 20 seconds, then starts a recording as if you had pressed Start."
                    )
                    Text(
                        "It is not a medical device. It can miss seizures, and it can start a recording when there is no seizure. It does not replace supervision or the emergency plan."
                    )
                    Text(
                        "Movement and heart rate stay on the watch and are not kept. It uses more battery while it is on."
                    )
                    Button("Turn On", action: turnOn)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("aura.watch.monitor.turnOn")
                    Button("Not Now") { dismiss() }
                        .accessibilityIdentifier("aura.watch.monitor.notNow")
                }
                .font(.footnote)
            }
        }
    }

    /// The countdown when strong, rhythmic movement is noticed: one large I'm OK.
    struct AuraWatchCountdownView: View {
        @Bindable var monitor: AuraWatchMonitor

        var body: some View {
            VStack(spacing: 8) {
                if let ends = monitor.countdownEnds {
                    Text("Strong, rhythmic movement noticed.")
                        .font(.footnote.bold())
                        .multilineTextAlignment(.center)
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
