// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import CoreImage
    import CoreImage.CIFilterBuiltins
    import SwiftUI
    import VisionKit

    /// A QR code made on the device (Core Image); nothing leaves it.
    struct AuraQRCodeImage: View {
        let text: String
        let label: LocalizedStringKey

        var body: some View {
            if let image = Self.image(for: text) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 320)
                    .padding(12)
                    .background(.white, in: .rect(cornerRadius: 12))
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(.isImage)
            } else {
                Text("The code could not be made.")
            }
        }

        static func image(for text: String) -> CGImage? {
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(text.utf8)
            filter.correctionLevel = "M"
            guard let output = filter.outputImage else { return nil }
            let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
            return CIContext().createCGImage(scaled, from: scaled.extent)
        }
    }

    /// Scans QR codes with the camera (VisionKit, on the device). Where the camera cannot scan (the
    /// simulator, an older device), the code's text can be pasted instead.
    struct AuraQRScanner: View {
        /// Called for each code seen; return true to stop scanning.
        let onCode: (String) -> Bool
        @State private var pasted = ""

        static var canScan: Bool {
            DataScannerViewController.isSupported && DataScannerViewController.isAvailable
        }

        var body: some View {
            VStack(spacing: 12) {
                if Self.canScan {
                    AuraBarcodeScanner(onCode: onCode)
                        .frame(minHeight: 280)
                        .clipShape(.rect(cornerRadius: 12))
                        .accessibilityLabel("Camera, pointing at a QR code")
                }
                TextField("Or Paste the Code", text: $pasted, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("aura.qr.paste")
                Button("Use the Pasted Code") {
                    if onCode(pasted.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        pasted = ""
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(pasted.isEmpty)
                .accessibilityIdentifier("aura.qr.usePasted")
            }
        }
    }

    private struct AuraBarcodeScanner: UIViewControllerRepresentable {
        let onCode: (String) -> Bool

        func makeUIViewController(context: Context) -> DataScannerViewController {
            let scanner = DataScannerViewController(
                recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced,
                recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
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

        func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

        @MainActor
        final class Coordinator {
            let onCode: (String) -> Bool
            var task: Task<Void, Never>?
            private var seen: Set<String> = []

            init(onCode: @escaping (String) -> Bool) { self.onCode = onCode }

            func watch(_ scanner: DataScannerViewController) {
                try? scanner.startScanning()
                task = Task { [weak self] in
                    for await items in scanner.recognizedItems {
                        for item in items {
                            guard case .barcode(let code) = item,
                                let text = code.payloadStringValue,
                                let self, self.seen.insert(text).inserted
                            else { continue }
                            if self.onCode(text) { scanner.stopScanning() }
                        }
                    }
                }
            }
        }
    }
#endif
