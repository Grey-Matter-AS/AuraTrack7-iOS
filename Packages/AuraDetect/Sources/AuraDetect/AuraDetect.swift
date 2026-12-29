// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The rule-based detector, version 1 (docs/spec/detection.md rules 3 to 8). It sees movement (the
/// magnitude of user acceleration, in g, 50 times a second) and heart rate, and says when a pattern
/// that may be a generalised tonic-clonic seizure is seen. Synthetic traces show that it follows its
/// rules; they are not clinical validation. Hidden in released apps until regulatory approval.
public struct Detector: Sendable {
    public static let version = "rule-1"

    /// The settled numbers of version 1.
    public struct Rules: Sendable, Equatable {
        public var sampleRate = 50
        public var windowMs: Int64 = 2_000
        public var hopMs: Int64 = 1_000
        public var clonicRms = 0.25
        public var clonicRhythm = 0.5
        public var minLagSec = 1.0 / 8
        public var maxLagSec = 1.0 / 2
        public var onsetRms = 0.08
        public var onsetBackMs: Int64 = 60_000
        public var baselineMs: Int64 = 120_000
        public var riseBpm = 20.0
        public var withHeartRateMs: Int64 = 15_000
        public var withHeartRateCount = 10
        public var withoutHeartRateMs: Int64 = 25_000
        public var withoutHeartRateCount = 20
        /// Clonic-like windows further apart than this start a new run.
        public var runGapMs: Int64 = 5_000
        public var cooldownMs: Int64 = 300_000
        public init() {}
    }

    /// One 2-second window.
    public struct Window: Sendable, Equatable {
        public var startMs: Int64
        public var endMs: Int64
        public var rms: Double
        public var rhythm: Double
        public var clonic: Bool
    }

    public struct Detection: Sendable, Equatable {
        public var atMs: Int64
        /// Approximate (rule 7).
        public var onsetMs: Int64
        public var clonicWindows: Int
        public var heartRateRise: Bool
        public var detector: String
    }

    public let rules: Rules
    private var samples: [Double] = []
    private var sampleTimes: [Int64] = []
    private var sinceHop = 0
    public private(set) var windows: [Window] = []
    private var heartRates: [(atMs: Int64, bpm: Double)] = []
    private var runStartMs: Int64?
    private var lastClonicEndMs: Int64?
    private var lastDetectionMs: Int64?

    public init(rules: Rules = Rules()) {
        self.rules = rules
    }

    private var windowSamples: Int { Int(rules.windowMs) * rules.sampleRate / 1000 }
    private var hopSamples: Int { Int(rules.hopMs) * rules.sampleRate / 1000 }

    /// A heart-rate sample (beats per minute).
    public mutating func addHeartRate(atMs: Int64, bpm: Double) {
        heartRates.append((atMs, bpm))
        let keep = atMs - rules.baselineMs - rules.onsetBackMs - rules.withoutHeartRateMs
        heartRates.removeAll { $0.atMs < keep }
    }

    /// One movement sample; returns a detection when one is made now.
    public mutating func addMotion(atMs: Int64, magnitude: Double) -> Detection? {
        samples.append(magnitude)
        sampleTimes.append(atMs)
        if samples.count > windowSamples {
            samples.removeFirst(samples.count - windowSamples)
            sampleTimes.removeFirst(sampleTimes.count - windowSamples)
        }
        sinceHop += 1
        guard samples.count == windowSamples, sinceHop >= hopSamples else { return nil }
        sinceHop = 0
        let window = Self.measure(samples, startMs: sampleTimes[0], endMs: atMs, rules: rules)
        return add(window)
    }

    /// Per window: rms of the magnitude, and the highest normalised autocorrelation of the
    /// mean-removed signal for lags of 1/8 to 1/2 second (rule 3).
    public static func measure(_ x: [Double], startMs: Int64, endMs: Int64, rules: Rules) -> Window
    {
        let n = x.count
        let rms = n == 0 ? 0 : (x.reduce(0) { $0 + $1 * $1 } / Double(n)).squareRoot()
        let mean = n == 0 ? 0 : x.reduce(0, +) / Double(n)
        let centred = x.map { $0 - mean }
        let minLag = max(1, Int((rules.minLagSec * Double(rules.sampleRate)).rounded()))
        let maxLag = min(n - 2, Int((rules.maxLagSec * Double(rules.sampleRate)).rounded()))
        var best = 0.0
        if minLag <= maxLag {
            for lag in minLag...maxLag {
                var cross = 0.0
                var a = 0.0
                var b = 0.0
                for i in 0..<(n - lag) {
                    cross += centred[i] * centred[i + lag]
                    a += centred[i] * centred[i]
                    b += centred[i + lag] * centred[i + lag]
                }
                let denominator = (a * b).squareRoot()
                if denominator > 1e-12 { best = max(best, cross / denominator) }
            }
        }
        return Window(
            startMs: startMs, endMs: endMs, rms: rms, rhythm: best,
            clonic: rms >= rules.clonicRms && best >= rules.clonicRhythm)
    }

    /// Adds a measured window (also used by the replay bench) and applies rules 5 to 8.
    public mutating func add(_ window: Window) -> Detection? {
        windows.append(window)
        let keepFrom =
            window.endMs - rules.onsetBackMs - rules.withoutHeartRateMs - rules.windowMs * 2
        windows.removeAll { $0.endMs < keepFrom }
        if window.clonic {
            if let last = lastClonicEndMs, window.endMs - last <= rules.runGapMs, runStartMs != nil
            {
                // The run goes on.
            } else {
                runStartMs = window.endMs
            }
            lastClonicEndMs = window.endMs
        } else if let last = lastClonicEndMs, window.endMs - last > rules.runGapMs {
            runStartMs = nil
        }
        guard let runStart = runStartMs else { return nil }
        if let last = lastDetectionMs, window.endMs - last < rules.cooldownMs { return nil }

        let now = window.endMs
        let anyHeartRate = heartRates.contains {
            $0.atMs > now - rules.baselineMs && $0.atMs <= now
        }
        let found: (count: Int, rise: Bool)?
        if anyHeartRate {
            let count = clonicCount(since: now - rules.withHeartRateMs)
            let rise = heartRateRise(runStartMs: runStart, now: now)
            found = count >= rules.withHeartRateCount && rise ? (count, true) : nil
        } else {
            let count = clonicCount(since: now - rules.withoutHeartRateMs)
            found = count >= rules.withoutHeartRateCount ? (count, false) : nil
        }
        guard let found else { return nil }
        lastDetectionMs = now
        return Detection(
            atMs: now, onsetMs: onset(runStartMs: runStart), clonicWindows: found.count,
            heartRateRise: found.rise, detector: Self.version)
    }

    private func clonicCount(since: Int64) -> Int {
        windows.filter { $0.endMs > since && $0.clonic }.count
    }

    /// Rule 5: the median of the 2 minutes before the run, and a sample 20 above it during the run.
    private func heartRateRise(runStartMs: Int64, now: Int64) -> Bool {
        let before = heartRates.filter {
            $0.atMs < runStartMs && $0.atMs >= runStartMs - rules.baselineMs
        }
        .map(\.bpm).sorted()
        guard !before.isEmpty else { return false }
        let middle = before.count / 2
        let baseline =
            before.count % 2 == 1 ? before[middle] : (before[middle - 1] + before[middle]) / 2
        return heartRates.contains {
            $0.atMs >= runStartMs - rules.windowMs && $0.atMs <= now
                && $0.bpm >= baseline + rules.riseBpm
        }
    }

    /// Rule 7: the earliest window, at most 60 seconds before the run's first clonic-like window,
    /// from which `rms` stays at least 0.08 g up to the run. Approximate.
    private func onset(runStartMs: Int64) -> Int64 {
        guard let firstIndex = windows.firstIndex(where: { $0.endMs == runStartMs }) else {
            return runStartMs - rules.windowMs
        }
        var onset = windows[firstIndex].startMs
        var index = firstIndex - 1
        while index >= 0 {
            let window = windows[index]
            guard window.rms >= rules.onsetRms,
                window.startMs >= runStartMs - rules.windowMs - rules.onsetBackMs
            else { break }
            onset = window.startMs
            index -= 1
        }
        return onset
    }
}
