// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Testing

@testable import AuraStore

/// Merging must be commutative, associative and idempotent for any records, so that devices that
/// meet in any order converge. Fixed-seed generator, so a failure can be repeated.
struct MergePropertyTests {
    private struct Generator: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    private func randomRecord(_ random: inout Generator) -> VersionedRecord {
        var fields: [String: FieldValue] = [:]
        for name in ["a", "b", "status", "c"] where Bool.random(using: &random) {
            let stamp = Stamp(
                wall: Int64.random(in: 0...5, using: &random),
                counter: Int.random(in: 0...2, using: &random),
                node: ["x", "y"].randomElement(using: &random)!)!
            let value: AuraJSON =
                name == "status"
                ? .string(
                    ["taken", "late", "assumed", "missed", "future"].randomElement(using: &random)!)
                : .int(Int.random(in: 0...3, using: &random))
            fields[name] = FieldValue(value: value, stamp: stamp)
        }
        let deleted =
            Bool.random(using: &random)
            ? Stamp(wall: Int64.random(in: 0...5, using: &random), counter: 0, node: "z") : nil
        return VersionedRecord(id: "r", type: "doseLog", fields: fields, deletedAt: deleted)
    }

    @Test func mergeIsCommutativeAssociativeAndIdempotent() throws {
        var random = Generator(state: 21)
        let rules = RecordMerge.doseLogRules
        for _ in 0..<500 {
            let a = randomRecord(&random), b = randomRecord(&random), c = randomRecord(&random)
            #expect(
                try RecordMerge.merge(a, b, rules: rules) == RecordMerge.merge(b, a, rules: rules))
            #expect(try RecordMerge.merge(a, a, rules: rules) == a)
            let left = try RecordMerge.merge(RecordMerge.merge(a, b, rules: rules), c, rules: rules)
            let right = try RecordMerge.merge(
                a, RecordMerge.merge(b, c, rules: rules), rules: rules)
            #expect(left == right)
        }
    }

    @Test func clockStampsOnlyEverMoveForward() throws {
        var random = Generator(state: 5)
        var local = try #require(Stamp(wall: 1000, counter: 0, node: "a"))
        for _ in 0..<500 {
            let now = Int64.random(in: 0...3000, using: &random)
            let next = try HybridClock.tick(local: local, nowMs: now)
            #expect(next > local)
            local = next
        }
    }
}
