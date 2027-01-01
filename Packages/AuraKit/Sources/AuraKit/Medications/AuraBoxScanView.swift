// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AVFoundation
    import AuraRules
    import SwiftUI
    import VisionKit

    /// Scanning a medication box or a pharmacy label (N11b, X-114): the camera reads the text on the
    /// device (VisionKit); the app suggests the name, strength and count, and the person checks
    /// them in the form before anything is saved. Without the camera, everything is typed as before.
    struct AuraBoxScanView: View {
        let onRead: (BoxScan.Result) -> Void
        @Environment(\.dismiss) private var dismiss
        @State private var lines: [String] = []
        @State private var ready: Bool?

        var body: some View {
            Group {
                switch ready {
                case .some(true):
                    AuraDataScanner(lines: $lines)
                        .ignoresSafeArea(edges: .bottom)
                        .safeAreaInset(edge: .bottom) { controls }
                case .some(false):
                    ContentUnavailableView {
                        Label("The Camera Cannot Read the Box", systemImage: "camera")
                    } description: {
                        Text(
                            "AuraTrack7 is not allowed to use the camera, or this device cannot read text with it. Type the details in instead. You can allow the camera in Settings > Permissions."
                        )
                        .foregroundStyle(Color.primary)
                    }
                case .none:
                    ProgressView()
                }
            }
            .navigationTitle("Scan the Box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
            .task { ready = await AuraCamera.request() && Self.canScan }
        }

        private static var canScan: Bool {
            DataScannerViewController.isSupported && DataScannerViewController.isAvailable
        }

        private var controls: some View {
            VStack(spacing: 10) {
                Text("Hold the box or label so the name, strength and count are in view.")
                    .multilineTextAlignment(.center)
                Button("Use What Was Read") {
                    onRead(BoxScan.read(lines: lines, ingredients: AuraMedText.ingredients))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(lines.isEmpty)
                .accessibilityIdentifier("aura.scan.use")
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
        }
    }

    /// The camera permission (asked when the scan first opens, or from Permissions).
    enum AuraCamera {
        /// true allowed, false refused or restricted, nil not asked yet.
        static var state: Bool? {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .notDetermined: nil
            case .authorized: true
            default: false
            }
        }

        /// Asks when not asked yet; true when the camera may be used.
        static func request() async -> Bool {
            if state == nil { return await AVCaptureDevice.requestAccess(for: .video) }
            return state == true
        }
    }

    /// VisionKit's live text scanner; the lines seen now, in reading order.
    private struct AuraDataScanner: UIViewControllerRepresentable {
        @Binding var lines: [String]

        func makeUIViewController(context: Context) -> DataScannerViewController {
            let scanner = DataScannerViewController(
                recognizedDataTypes: [.text()], qualityLevel: .accurate,
                recognizesMultipleItems: true, isHighFrameRateTrackingEnabled: false,
                isPinchToZoomEnabled: true, isGuidanceEnabled: true, isHighlightingEnabled: true)
            context.coordinator.watch(scanner)
            return scanner
        }

        func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

        static func dismantleUIViewController(
            _ scanner: DataScannerViewController, coordinator: Coordinator
        ) {
            coordinator.task?.cancel()
            scanner.stopScanning()
        }

        func makeCoordinator() -> Coordinator { Coordinator(lines: $lines) }

        @MainActor
        final class Coordinator {
            let lines: Binding<[String]>
            var task: Task<Void, Never>?

            init(lines: Binding<[String]>) { self.lines = lines }

            func watch(_ scanner: DataScannerViewController) {
                try? scanner.startScanning()
                task = Task { [lines] in
                    for await items in scanner.recognizedItems {
                        lines.wrappedValue = items.compactMap { item in
                            if case .text(let text) = item { return text.transcript }
                            return nil
                        }
                    }
                }
            }
        }
    }
#endif
