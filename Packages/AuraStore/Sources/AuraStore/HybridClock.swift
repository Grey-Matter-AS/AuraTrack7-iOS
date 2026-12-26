// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// A stamp from the hybrid logical clock: `<time, 15 digits>-<counter, 5 lower-case hex>-<device>`
/// (docs/spec/merge.md#the-clock-hlc). Plain text comparison orders stamps correctly.
public struct Stamp: Sendable, Hashable, Codable, Comparable {
    public static let maxWall: Int64 = 999_999_999_999_999
    public static let maxCounter = 0xfffff

    public let wall: Int64
    public let counter: Int
    public let node: String

    public init?(wall: Int64, counter: Int, node: String) {
        guard (0...Self.maxWall).contains(wall), (0...Self.maxCounter).contains(counter),
            !node.isEmpty
        else { return nil }
        self.wall = wall
        self.counter = counter
        self.node = node
    }

    /// Reads the written form; `nil` for any text that is not a stamp.
    public init?(text: String) {
        let parts = text.split(separator: "-", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 15, parts[1].count == 5,
            parts[0].allSatisfy({ $0.isASCII && $0.isNumber }),
            parts[1].allSatisfy({ $0.isASCII && ($0.isNumber || ("a"..."f").contains($0)) }),
            let wall = Int64(parts[0]), let counter = Int(parts[1], radix: 16)
        else { return nil }
        self.init(wall: wall, counter: counter, node: String(parts[2]))
    }

    public var text: String {
        String(format: "%015lld", wall) + "-" + String(format: "%05x", counter) + "-" + node
    }

    public init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let stamp = Stamp(text: text) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "not a stamp"))
        }
        self = stamp
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    public static func < (a: Stamp, b: Stamp) -> Bool { a.text.bytewiseLess(than: b.text) }
}

public enum ClockError: Error, Sendable, Equatable {
    /// A remote stamp more than 24 hours ahead of this device's clock.
    case clockDrift
    /// The counter or the time ran past what the written form holds.
    case overflow
}

/// The clock's pure steps. A device with a wrong clock cannot overwrite newer data.
public enum HybridClock {
    public static let maxDriftMs: Int64 = 24 * 3_600_000

    /// A local edit: the time is the larger of the last stamp's and the device clock; the counter
    /// counts up when the time did not move. A clock that runs backwards never makes a stamp go back.
    public static func tick(local: Stamp, nowMs: Int64) throws -> Stamp {
        let wall = max(local.wall, nowMs)
        let counter = wall == local.wall ? local.counter + 1 : 0
        guard let next = Stamp(wall: wall, counter: counter, node: local.node) else {
            throw ClockError.overflow
        }
        return next
    }

    /// Receiving a stamp: refused if more than 24 hours ahead of the device clock (exactly 24 hours
    /// is accepted); otherwise the time is the largest of both stamps and the clock.
    public static func receive(local: Stamp, remote: Stamp, nowMs: Int64) throws -> Stamp {
        guard remote.wall - nowMs <= maxDriftMs else { throw ClockError.clockDrift }
        let wall = max(local.wall, remote.wall, nowMs)
        let counter: Int
        if local.wall == wall && remote.wall == wall {
            counter = max(local.counter, remote.counter) + 1
        } else if local.wall == wall {
            counter = local.counter + 1
        } else if remote.wall == wall {
            counter = remote.counter + 1
        } else {
            counter = 0
        }
        guard let next = Stamp(wall: wall, counter: counter, node: local.node) else {
            throw ClockError.overflow
        }
        return next
    }
}
