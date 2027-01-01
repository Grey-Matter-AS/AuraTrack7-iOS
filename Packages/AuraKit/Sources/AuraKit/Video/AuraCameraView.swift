// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AVFoundation
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI

    /// The capture session, run on its own queue (AVFoundation's rule: never on the main thread).
    /// Filming writes one movie file; the result comes back through `finished`.
    final class AuraCapture: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
        let session = AVCaptureSession()
        private let output = AVCaptureMovieFileOutput()
        private let queue = DispatchQueue(label: "eu.greymatter.auratrack7.camera")
        private var videoInput: AVCaptureDeviceInput?
        private var finished: (@Sendable (URL?) -> Void)?

        /// Whether this device has a camera at all (the simulator has none).
        static var hasCamera: Bool {
            AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
                || AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                    != nil
        }

        /// Sets up the camera on `position`, with the microphone when allowed. False when the
        /// camera cannot be used.
        func configure(position: AVCaptureDevice.Position, audio: Bool) async -> Bool {
            await withCheckedContinuation { continuation in
                queue.async {
                    continuation.resume(returning: self.setUp(position: position, audio: audio))
                }
            }
        }

        private func setUp(position: AVCaptureDevice.Position, audio: Bool) -> Bool {
            guard
                let camera = AVCaptureDevice.default(
                    .builtInWideAngleCamera, for: .video, position: position),
                let input = try? AVCaptureDeviceInput(device: camera)
            else { return false }
            session.beginConfiguration()
            session.sessionPreset = .high
            if let old = videoInput { session.removeInput(old) }
            guard session.canAddInput(input) else {
                session.commitConfiguration()
                return false
            }
            session.addInput(input)
            videoInput = input
            if audio,
                !session.inputs.contains(where: {
                    ($0 as? AVCaptureDeviceInput)?.device.hasMediaType(.audio) == true
                }),
                let microphone = AVCaptureDevice.default(for: .audio),
                let audioInput = try? AVCaptureDeviceInput(device: microphone),
                session.canAddInput(audioInput)
            {
                session.addInput(audioInput)
            }
            if !session.outputs.contains(output), session.canAddOutput(output) {
                session.addOutput(output)
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
            return true
        }

        /// The turn the saved movie gets so it plays upright however the device is held (N19: an
        /// iPad is often filmed in landscape). Applied on the camera's queue, so a recording started
        /// after it is level.
        func setCaptureAngle(_ angle: CGFloat) {
            queue.async {
                // A movie being made keeps the turn it started with.
                guard !self.output.isRecording,
                    let connection = self.output.connection(with: .video),
                    connection.isVideoRotationAngleSupported(angle)
                else { return }
                connection.videoRotationAngle = angle
            }
        }

        func record(to url: URL, finished: @escaping @Sendable (URL?) -> Void) {
            queue.async {
                self.finished = finished
                self.output.startRecording(to: url, recordingDelegate: self)
            }
        }

        func stopFilming() {
            queue.async { if self.output.isRecording { self.output.stopRecording() } }
        }

        func shutDown() {
            queue.async {
                if self.output.isRecording { self.output.stopRecording() }
                if self.session.isRunning { self.session.stopRunning() }
            }
        }

        func fileOutput(
            _ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL,
            from connections: [AVCaptureConnection], error: (any Error)?
        ) {
            // An error with a usable file (stopped by a call, the disk filling) still gives a video.
            let usable =
                error == nil
                || ((error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool
                    == true)
            let done = finished
            queue.async { self.finished = nil }
            done?(usable ? outputFileURL : nil)
        }
    }

    /// The camera's live picture. A rotation coordinator keeps the picture and the saved movie
    /// level with the horizon in every orientation, on iPhone and iPad (N19).
    private struct AuraCameraPreview: UIViewRepresentable {
        let capture: AuraCapture
        let position: AVCaptureDevice.Position
        /// Whether the camera is set up; the picture's turn is applied again once it is.
        let ready: Bool

        final class PreviewView: UIView {
            override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
            var previewLayer: AVCaptureVideoPreviewLayer? { layer as? AVCaptureVideoPreviewLayer }
            var capture: AuraCapture?
            var position: AVCaptureDevice.Position = .unspecified
            private var coordinator: AVCaptureDevice.RotationCoordinator?
            private var observations: [NSKeyValueObservation] = []

            override func didMoveToWindow() {
                super.didMoveToWindow()
                // The coordinator measures the layer where it sits, so only once it is on screen.
                if window != nil { observe() }
            }

            /// A new coordinator for the camera in use; one is bound to one camera.
            func observe() {
                observations.forEach { $0.invalidate() }
                observations.removeAll()
                guard window != nil, let previewLayer,
                    let device = AVCaptureDevice.default(
                        .builtInWideAngleCamera, for: .video, position: position)
                else { return }
                let coordinator = AVCaptureDevice.RotationCoordinator(
                    device: device, previewLayer: previewLayer)
                self.coordinator = coordinator
                apply()
                observations.append(
                    coordinator.observe(\.videoRotationAngleForHorizonLevelPreview) {
                        [weak self] _, _ in
                        MainActor.assumeIsolated { self?.apply() }
                    })
                observations.append(
                    coordinator.observe(\.videoRotationAngleForHorizonLevelCapture) {
                        [weak self] _, _ in
                        MainActor.assumeIsolated { self?.apply() }
                    })
            }

            /// Both angles as they are now (the observers report only later changes).
            func apply() {
                guard let coordinator else { return }
                let preview = coordinator.videoRotationAngleForHorizonLevelPreview
                if let connection = previewLayer?.connection,
                    connection.isVideoRotationAngleSupported(preview)
                {
                    connection.videoRotationAngle = preview
                }
                capture?.setCaptureAngle(coordinator.videoRotationAngleForHorizonLevelCapture)
            }
        }

        func makeUIView(context: Context) -> PreviewView {
            let view = PreviewView()
            view.capture = capture
            view.position = position
            view.previewLayer?.session = capture.session
            view.previewLayer?.videoGravity = .resizeAspectFill
            view.backgroundColor = .black
            view.isAccessibilityElement = true
            view.accessibilityLabel = String(localized: "Camera View")
            return view
        }

        func updateUIView(_ view: PreviewView, context: Context) {
            if view.position != position {
                view.position = position
                view.observe()
            } else {
                view.apply()
            }
        }
    }

    /// Filming during a recording (N13, D-27): full screen, front or back camera, filming starts
    /// by itself once the camera is ready. The recording's timer, alerts and 12-minute stop run on
    /// underneath; its phase buttons stay at the bottom with the same actions, so filming never
    /// blocks a phase tap. Filming stops by itself when the recording ends. The Start time and the
    /// time since Start are burnt into the video afterwards.
    struct AuraCameraView: View {
        let controller: RecordingController
        let model: AuraAppModel?
        @Environment(\.dismiss) private var dismiss
        @State private var capture = AuraCapture()
        @State private var state: CameraState = .starting
        @State private var position: AVCaptureDevice.Position = .back
        @State private var filmingStartMs: Int64?
        @State private var audio = false

        /// Simple (one Stop) or Advanced (care-circle.md rule 21); without a model, as stored.
        private var simple: Bool {
            guard let session = controller.session else { return false }
            return model?.simpleRecording(for: session.patientId) ?? (session.recordedBy == .person)
        }

        enum CameraState: Equatable {
            case starting, ready, filming, saving, saved, unavailable, failed
        }

        var body: some View {
            ZStack {
                Color.black.ignoresSafeArea()
                if state == .unavailable {
                    ContentUnavailableView {
                        Label("No Camera", systemImage: "video.slash")
                    } description: {
                        Text(
                            "AuraTrack7 is not allowed to use the camera, or this device has no camera. The recording continues. You can allow the camera in Settings > Permissions."
                        )
                    }
                    .foregroundStyle(.white)
                } else {
                    AuraCameraPreview(
                        capture: capture, position: position, ready: state != .starting
                    )
                    .ignoresSafeArea()
                }
            }
            .safeAreaInset(edge: .top) { topBar }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .environment(\.colorScheme, .dark)
            // A container, so the buttons inside keep their own identifiers.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("aura.camera.screen")
            .task { await begin() }
            .onChange(of: controller.session?.status) { _, status in
                // The camera never outlives the recording it belongs to.
                if VideoRules.mustStop(status) { stopFilming() }
            }
            .onDisappear { if state != .filming { capture.shutDown() } }
            .interactiveDismissDisabled(state == .filming || state == .saving)
        }

        private var topBar: some View {
            HStack(spacing: 12) {
                Button("Close", systemImage: "xmark") { close() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .disabled(state == .saving)
                    .accessibilityIdentifier("aura.camera.close")
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    Text(verbatim: elapsedText)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .accessibilityLabel(Text("Time since Start: \(elapsedText)"))
                        .accessibilityIdentifier("aura.camera.timer")
                }
                Spacer(minLength: 8)
                Button("Switch Camera", systemImage: "arrow.triangle.2.circlepath.camera") {
                    Task { await switchCamera() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .disabled(state != .ready)
                .accessibilityIdentifier("aura.camera.switch")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.black.opacity(0.5))
        }

        private var elapsedText: String {
            guard let start = controller.session?.startMs else { return "0:00" }
            let zone = TimeZone(identifier: controller.session?.timeZone ?? "") ?? .current
            return VideoRules.overlay(
                recordingStartMs: start, atMs: Int64(Date().timeIntervalSince1970 * 1000),
                zone: zone
            ).elapsed
        }

        private var bottomBar: some View {
            VStack(spacing: 12) {
                statusLine
                if state == .filming {
                    Button("Stop Filming", systemImage: "stop.fill") { stopFilming() }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.camera.stop")
                } else if state == .ready {
                    Button("Start Filming", systemImage: "record.circle") { startFilming() }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.camera.record")
                }
                if controller.isRecording { phaseBar }
            }
            // On iPad the buttons stay together in the middle, not stretched across the screen.
            .frame(maxWidth: 640)
            .padding()
            .frame(maxWidth: .infinity)
            .background(.black.opacity(0.5))
        }

        @ViewBuilder private var statusLine: some View {
            switch state {
            case .filming:
                Label("Filming", systemImage: "record.circle.fill")
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("aura.camera.filming")
            case .saving:
                Label("Saving the Video", systemImage: "hourglass").foregroundStyle(.white)
            case .saved:
                Label("Video Saved", systemImage: "checkmark.circle").foregroundStyle(.white)
            case .failed:
                Label(
                    "The video could not be saved. The recording continues.",
                    systemImage: "exclamationmark.triangle"
                )
                .foregroundStyle(.white)
            case .starting, .ready, .unavailable:
                EmptyView()
            }
        }

        /// The recording screen's phase buttons, same actions, smaller.
        @ViewBuilder private var phaseBar: some View {
            HStack(spacing: 10) {
                if simple {
                    phase("Stop", id: "stop") {
                        controller.send(.endSeizure(late: false))
                        controller.send(.backToNormal(late: false))
                    }
                } else {
                    switch controller.view?.stage {
                    case .aura:
                        phase("End Aura", id: "endAura") { controller.send(.endAura(late: false)) }
                        phase("End Seizure", id: "endSeizure") {
                            controller.send(.endSeizure(late: false))
                        }
                    case .seizure:
                        phase("End Seizure", id: "endSeizure") {
                            controller.send(.endSeizure(late: false))
                        }
                    case .recovery:
                        phase("Back to Usual Self", id: "backToNormal") {
                            controller.send(.backToNormal(late: false))
                        }
                    default: EmptyView()
                    }
                }
            }
        }

        private func phase(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void)
            -> some View
        {
            Button(action: action) { Text(title).frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("aura.camera.\(id)")
        }

        // MARK: Filming

        private func begin() async {
            guard AuraCapture.hasCamera, await AuraCamera.request() else {
                state = .unavailable
                return
            }
            audio = await AuraMicrophone.request()
            guard await capture.configure(position: position, audio: audio) else {
                state = .unavailable
                return
            }
            state = .ready
            // Filming starts by itself: in a seizure there is no time for a second tap.
            if controller.isRecording { startFilming() }
        }

        private func switchCamera() async {
            let next: AVCaptureDevice.Position = position == .back ? .front : .back
            if await capture.configure(position: next, audio: audio) { position = next }
        }

        private func startFilming() {
            guard state == .ready else { return }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(
                "filming-\(UUID().uuidString).mov")
            filmingStartMs = Int64(Date().timeIntervalSince1970 * 1000)
            state = .filming
            capture.record(to: url) { file in
                Task { @MainActor in await saved(file) }
            }
        }

        private func stopFilming() {
            guard state == .filming else { return }
            state = .saving
            capture.stopFilming()
        }

        private func close() {
            if state == .filming {
                stopFilming()
            } else if state != .saving {
                capture.shutDown()
                dismiss()
            }
        }

        /// The overlay, then the video kept with its seizure. Without the overlay if that fails.
        private func saved(_ file: URL?) async {
            capture.shutDown()
            guard let file, let session = controller.session, let model else {
                state = .failed
                return
            }
            let filmedAt = filmingStartMs ?? session.startMs
            let zone = TimeZone(identifier: session.timeZone) ?? .current
            let length = Int((try? await AVURLAsset(url: file).load(.duration).seconds) ?? 0)
            var keep = file
            if let marked = try? await AuraVideoOverlay.burnIn(
                source: file, recordingStartMs: session.startMs, filmingStartMs: filmedAt,
                zone: zone, startLabel: String(localized: "Start"))
            {
                keep = marked
                try? FileManager.default.removeItem(at: file)
            }
            let ok = await model.attachVideo(
                seizureId: session.seizureId, file: keep, startMs: filmedAt, durationSec: length,
                copy: false)
            state = ok ? .saved : .failed
            if ok {
                AccessibilityNotification.Announcement(String(localized: "Video Saved")).post()
                try? await Task.sleep(for: .seconds(1))
                dismiss()
            }
        }
    }

    enum AuraMicrophone {
        /// Asks when not asked yet; true when sound may be recorded with the video. Without it
        /// the video has no sound.
        static func request() async -> Bool {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
            case .authorized: true
            default: false
            }
        }

        static var state: Bool? {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .notDetermined: nil
            case .authorized: true
            default: false
            }
        }
    }
#endif
