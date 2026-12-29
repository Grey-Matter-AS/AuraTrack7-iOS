// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AVFoundation
import AuraModel
import AuraRules
import AuraStore
import CoreVideo
import Foundation
import Testing

@testable import AuraKit

/// N13 on the app model and AVFoundation: the overlay pass keeps the video's length, a video is
/// linked once and goes with its seizure. A made-up grey video only, never a real one.
@MainActor
struct AuraVideoTests {
    private func model() async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: false)
        for _ in 0..<500 where app.patientId.isEmpty || app.revision == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    /// Two seconds of grey frames, 64 × 64, as a .mov file.
    private nonisolated static func fakeVideo(seconds: Int = 2) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "fake-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64,
            ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: 64, kCVPixelBufferHeightKey as String: 64,
            ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        let fps: Int32 = 10
        for frame in 0..<(Int(fps) * seconds) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                memset(base, 0x80, CVPixelBufferGetDataSize(buffer))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(
                buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }

    @Test func theOverlayKeepsTheVideosLength() async throws {
        let source = try await Self.fakeVideo()
        let start = Int64(Date().timeIntervalSince1970 * 1000)
        let marked = try await AuraVideoOverlay.burnIn(
            source: source, recordingStartMs: start - 30_000, filmingStartMs: start,
            zone: .current, startLabel: "Start")
        let before = try await AVURLAsset(url: source).load(.duration).seconds
        let after = try await AVURLAsset(url: marked).load(.duration).seconds
        #expect(abs(before - after) < 0.5)
        #expect(try await !AVURLAsset(url: marked).loadTracks(withMediaType: .video).isEmpty)
    }

    @Test func aVideoIsLinkedOnceAndGoesWithItsSeizure() async throws {
        let app = try await model()
        let start = Int64(Date().timeIntervalSince1970 * 1000) - 600_000
        let id = try #require(
            await app.saveManual(
                startMs: start, prodromeSec: 0, auraSec: 0, seizureSec: 60, recoverySec: 0))
        let first = try await Self.fakeVideo(seconds: 1)
        #expect(
            await app.attachVideo(
                seizureId: id, file: first, startMs: start, durationSec: 1, copy: false))
        let seizure = try #require(await app.seizure(id: id))
        let video = try #require(seizure.video)
        #expect(await app.videoPlace(seizure) == .here)
        #expect(app.videoURL(video) != nil)

        // A second video does not replace the first.
        let second = try await Self.fakeVideo(seconds: 1)
        #expect(
            !(await app.attachVideo(
                seizureId: id, file: second, startMs: start + 1, durationSec: 1, copy: true)))
        #expect(await app.seizure(id: id)?.video == video)

        #expect(await app.deleteSeizure(id))
        #expect(app.videoFiles?.exists(video.fileName) == false)
    }

    @Test func theFileNameGivesBackTheSeizure() {
        let name = VideoRules.fileName(seizureId: "0a1b-22", startMs: 99)
        #expect(AuraVideoStore.seizureId(inFileName: name) == "0a1b-22")
        #expect(AuraVideoStore.seizureId(inFileName: "holiday.mov") == nil)
    }
}
