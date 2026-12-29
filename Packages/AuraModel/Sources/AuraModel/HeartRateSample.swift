// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// One heart-rate reading during a Watch recording (N9, D-28; data-model.md `seizure.heartRate`):
/// seconds from Start and beats per minute. Read from the Watch's workout session, never written
/// to Health.
public struct HeartRateSample: Sendable, Equatable, Codable {
    public var second: Int
    public var bpm: Int

    public init(second: Int, bpm: Int) {
        self.second = second
        self.bpm = bpm
    }

    /// `{ source: "watch", samples: [[second, bpm], …] }`, or null for none.
    public static func json(_ samples: [HeartRateSample]) -> AuraJSON {
        guard !samples.isEmpty else { return .null }
        return .object([
            "source": .string("watch"),
            "samples": .array(samples.map { .array([.int($0.second), .int($0.bpm)]) }),
        ])
    }

    /// The samples in a stored `heartRate` value; a value this version cannot read gives none
    /// (and is left as it is in the record).
    public static func samples(in value: AuraJSON?) -> [HeartRateSample] {
        guard case .object(let object)? = value, case .array(let items)? = object["samples"] else {
            return []
        }
        return items.compactMap { item in
            guard case .array(let pair) = item, pair.count == 2, case .int(let second) = pair[0],
                case .int(let bpm) = pair[1]
            else { return nil }
            return HeartRateSample(second: second, bpm: bpm)
        }
    }
}
