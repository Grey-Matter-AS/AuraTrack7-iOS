// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import Testing

@testable import AuraDetect

/// The replay bench (docs/spec/detection.md): synthetic traces, made here from fixed seeds, played
/// through the detector. They show that the rules behave as written; they are not clinical validation.
struct ReplayBenchTests {
    /// A small fixed-seed generator, so every run is the same.
    struct Noise {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(1 << 53) * 2 - 1
        }
    }

    /// One part of a trace: seconds long, its movement and its heart rate.
    struct Part {
        var seconds: Int
        var motion: @Sendable (Double, inout Noise) -> Double
        var bpm: Double?
    }

    static let rest: @Sendable (Double, inout Noise) -> Double = {
        (_: Double, noise: inout Noise) in 0.02 + 0.01 * abs(noise.next())
    }
    static let stiff: @Sendable (Double, inout Noise) -> Double = {
        (_: Double, noise: inout Noise) in 0.12 + 0.02 * noise.next()
    }
    static func clonic(_ hz: Double, _ amplitude: Double)
        -> @Sendable (Double, inout Noise) -> Double
    {
        { t, noise in max(0, 0.35 + amplitude * sin(2 * .pi * hz * t) + 0.03 * noise.next()) }
    }
    static let shaking: @Sendable (Double, inout Noise) -> Double = {
        (_: Double, noise: inout Noise) in 0.4 + 0.3 * noise.next()
    }

    struct Played {
        var detections: [Detector.Detection]
        var partStartsMs: [Int64]
    }

    static func play(_ parts: [Part], seed: UInt64 = 7) -> Played {
        var detector = Detector()
        var noise = Noise(state: seed)
        var detections: [Detector.Detection] = []
        var starts: [Int64] = []
        var ms: Int64 = 0
        for part in parts {
            starts.append(ms)
            for second in 0..<part.seconds {
                if let bpm = part.bpm {
                    detector.addHeartRate(atMs: ms, bpm: bpm + 2 * noise.next())
                }
                for sample in 0..<50 {
                    let t = Double(second) + Double(sample) / 50
                    if let found = detector.addMotion(atMs: ms, magnitude: part.motion(t, &noise)) {
                        detections.append(found)
                    }
                    ms += 20
                }
            }
        }
        return Played(detections: detections, partStartsMs: starts)
    }

    @Test func restingIsNotADetection() {
        let played = Self.play([Part(seconds: 600, motion: Self.rest, bpm: 65)])
        #expect(played.detections.isEmpty)
    }

    @Test func clonicWithHeartRateRiseIsDetected() throws {
        let played = Self.play([
            Part(seconds: 150, motion: Self.rest, bpm: 70),
            Part(seconds: 20, motion: Self.stiff, bpm: 85),
            Part(seconds: 60, motion: Self.clonic(3, 0.3), bpm: 115),
        ])
        let found = try #require(played.detections.first)
        #expect(played.detections.count == 1)
        #expect(found.heartRateRise)
        #expect(found.detector == Detector.version)
        // Within 20 seconds of the jerking.
        #expect(found.atMs - played.partStartsMs[2] <= 20_000)
        // The onset reaches back into the stiffening, a window's length either side.
        #expect(abs(found.onsetMs - played.partStartsMs[1]) <= 2_000)
    }

    @Test func clonicWithoutHeartRateRiseIsNotDetected() {
        let played = Self.play([
            Part(seconds: 150, motion: Self.rest, bpm: 70),
            Part(seconds: 60, motion: Self.clonic(3, 0.3), bpm: 72),
        ])
        #expect(played.detections.isEmpty)
    }

    @Test func withNoHeartRateTwentyWindowsAreNeeded() throws {
        let played = Self.play([
            Part(seconds: 60, motion: Self.rest, bpm: nil),
            Part(seconds: 60, motion: Self.clonic(4, 0.3), bpm: nil),
        ])
        let found = try #require(played.detections.first)
        #expect(!found.heartRateRise)
        #expect(found.clonicWindows >= 20)
        #expect(found.atMs - played.partStartsMs[1] >= 19_000)
    }

    @Test func shortRhythmicBurstsAreNotDetected() {
        // Brushing teeth, clapping: 6 seconds of rhythm, 10 seconds of rest, again and again.
        var parts: [Part] = [Part(seconds: 150, motion: Self.rest, bpm: 70)]
        for _ in 0..<10 {
            parts.append(Part(seconds: 6, motion: Self.clonic(4, 0.3), bpm: 100))
            parts.append(Part(seconds: 10, motion: Self.rest, bpm: 95))
        }
        #expect(Self.play(parts).detections.isEmpty)
    }

    @Test func irregularShakingIsNotClonic() {
        let played = Self.play([
            Part(seconds: 60, motion: Self.rest, bpm: nil),
            Part(seconds: 60, motion: Self.shaking, bpm: nil),
        ])
        #expect(played.detections.isEmpty)
    }

    @Test func nothingMoreForFiveMinutes() {
        let played = Self.play([
            Part(seconds: 60, motion: Self.rest, bpm: nil),
            Part(seconds: 40, motion: Self.clonic(3, 0.3), bpm: nil),
            Part(seconds: 60, motion: Self.rest, bpm: nil),
            Part(seconds: 40, motion: Self.clonic(3, 0.3), bpm: nil),
            Part(seconds: 200, motion: Self.rest, bpm: nil),
            Part(seconds: 40, motion: Self.clonic(3, 0.3), bpm: nil),
        ])
        #expect(played.detections.count == 2)
        if played.detections.count == 2 {
            #expect(played.detections[1].atMs - played.detections[0].atMs >= 300_000)
        }
    }

    @Test func windowMeasures() {
        let rules = Detector.Rules()
        let rhythmic = (0..<100).map { 0.35 + 0.3 * sin(2 * .pi * 4 * Double($0) / 50) }
        let window = Detector.measure(rhythmic, startMs: 0, endMs: 2_000, rules: rules)
        #expect(window.clonic)
        #expect(window.rhythm > 0.9)
        let still = Detector.measure(
            Array(repeating: 0.01, count: 100), startMs: 0, endMs: 2_000, rules: rules)
        #expect(!still.clonic)
        #expect(still.rhythm == 0)
    }
}
