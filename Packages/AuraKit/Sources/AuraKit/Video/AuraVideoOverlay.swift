// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AVFoundation
    import AuraRules
    import CoreImage
    import UIKit

    /// Burns the seizure's Start time and the time since Start into a finished video, after
    /// filming (docs/spec/recording.md#video, point 6). Done as a second pass over the file, so the
    /// times come from the recording's own stamps and stay exact whatever the camera did. If the
    /// pass fails, the video is kept without the overlay: a video is never lost for its text.
    enum AuraVideoOverlay {
        enum OverlayError: Error { case noVideoTrack, exportFailed }

        /// A new file with the overlay. `filmingStartMs` is when the first frame was filmed;
        /// `recordingStartMs` is the seizure's Start. Runs off the main thread.
        nonisolated static func burnIn(
            source: URL, recordingStartMs: Int64, filmingStartMs: Int64, zone: TimeZone,
            startLabel: String
        ) async throws -> URL {
            let asset = AVURLAsset(url: source)
            guard try await !asset.loadTracks(withMediaType: .video).isEmpty else {
                throw OverlayError.noVideoTrack
            }
            let duration = try await asset.load(.duration)
            let size = try await AVVideoComposition.Configuration(
                for: asset, prototypeInstruction: nil
            ).renderSize
            guard size.width > 0, size.height > 0 else { throw OverlayError.noVideoTrack }

            // One label per second of video, drawn once; each frame takes its second's label.
            // Core Image only: the Core Animation tool crashed the process in the simulator, and
            // a crash here could end the app during a recording.
            let fontSize = max(18, size.height / 22)
            let steps = Int(max(1, duration.seconds).rounded(.up))
            let first = VideoRules.overlay(
                recordingStartMs: recordingStartMs, atMs: filmingStartMs, zone: zone)
            let labels: [CGImage] = (0...steps).compactMap { second in
                let text = VideoRules.overlay(
                    recordingStartMs: recordingStartMs,
                    atMs: filmingStartMs + Int64(second) * 1000, zone: zone)
                return label(
                    top: "\(startLabel) \(first.start)", bottom: text.elapsed, fontSize: fontSize)
            }
            guard !labels.isEmpty else { throw OverlayError.exportFailed }
            let margin = fontSize / 2

            let composition = try await AVVideoComposition(applyingFiltersTo: asset) { parameters in
                let index = min(
                    labels.count - 1, max(0, Int(parameters.compositionTime.seconds.rounded(.down)))
                )
                let band = CIImage(cgImage: labels[index])
                // Core Image counts y from the bottom: the band goes in the top-left corner.
                let placed = band.transformed(
                    by: CGAffineTransform(
                        translationX: margin,
                        y: parameters.renderSize.height - band.extent.height - margin))
                return AVCIImageFilteringResult(
                    resultImage: placed.composited(over: parameters.sourceImage), ciContext: nil)
            }

            guard
                let export = AVAssetExportSession(
                    asset: asset, presetName: AVAssetExportPresetHighestQuality)
            else { throw OverlayError.exportFailed }
            export.videoComposition = composition
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(
                "overlay-\(UUID().uuidString).mov")
            try await export.export(to: target, as: .mov)
            return target
        }

        /// The two lines on a dark band: the Start time, and the time since Start.
        private nonisolated static func label(top: String, bottom: String, fontSize: CGFloat)
            -> CGImage?
        {
            let width = fontSize * 9
            let height = fontSize * 2.8
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            let renderer = UIGraphicsImageRenderer(
                size: CGSize(width: width, height: height), format: format)
            let image = renderer.image { _ in
                UIColor.black.withAlphaComponent(0.6).setFill()
                UIBezierPath(
                    roundedRect: CGRect(x: 0, y: 0, width: width, height: height),
                    cornerRadius: fontSize / 3
                ).fill()
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold),
                    .foregroundColor: UIColor.white,
                ]
                for (row, text) in [top, bottom].enumerated() {
                    (text as NSString).draw(
                        at: CGPoint(
                            x: fontSize / 3, y: fontSize / 4 + CGFloat(row) * fontSize * 1.3),
                        withAttributes: attributes)
                }
            }
            return image.cgImage
        }
    }
#endif
