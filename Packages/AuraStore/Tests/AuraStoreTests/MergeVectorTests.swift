// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraVectors
import Foundation
import Testing

@testable import AuraStore

private func cases(_ area: String) -> [VectorCase] {
    (try? VectorLibrary.load(area: area))?.cases ?? []
}

/// A vector value read as the store's own JSON type.
private func convert<T: Decodable>(_ type: T.Type, _ json: JSONValue?) throws -> T {
    try JSONDecoder().decode(type, from: JSONEncoder().encode(json))
}

private func stamp(_ json: JSONValue?) -> Stamp? {
    json?["wall"]?.intValue.flatMap {
        Stamp(
            wall: Int64($0), counter: json?["counter"]?.intValue ?? 0,
            node: json?["node"]?.stringValue ?? "")
    }
}

/// merge-hlc.json: the clock.
struct MergeClockVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("merge-hlc").count == 16) }

    @Test(arguments: cases("merge-hlc"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        func fields(_ s: Stamp?) -> [JSONValue] {
            guard let s else { return [] }
            return [.int(Int(s.wall)), .int(s.counter), .string(s.node)]
        }
        func expectedFields() -> [JSONValue] {
            [e["wall"] ?? .null, e["counter"] ?? .null, e["node"] ?? .null]
        }
        switch i["op"]?.stringValue {
        case "encode":
            let s = Stamp(
                wall: Int64(i["wall"]?.intValue ?? 0), counter: i["counter"]?.intValue ?? 0,
                node: i["node"]?.stringValue ?? "")
            #expect(s?.text == e["text"]?.stringValue, "\(id)")
        case "decode":
            let s = Stamp(text: i["text"]?.stringValue ?? "")
            if e["error"] != nil {
                #expect(s == nil, "\(id)")
            } else {
                #expect(fields(s) == expectedFields(), "\(id)")
            }
        case "compare":
            let a = try #require(Stamp(text: i["a"]?.stringValue ?? ""))
            let b = try #require(Stamp(text: i["b"]?.stringValue ?? ""))
            #expect((a < b ? -1 : (a == b ? 0 : 1)) == e["sign"]?.intValue, "\(id)")
        case "tick":
            let local = try #require(stamp(i["local"]))
            let next = try HybridClock.tick(local: local, nowMs: Int64(i["now"]?.intValue ?? 0))
            #expect(fields(next) == expectedFields(), "\(id)")
        default:
            let local = try #require(stamp(i["local"]))
            let remote = try #require(stamp(i["remote"]))
            let now = Int64(i["now"]?.intValue ?? 0)
            if e["error"]?.stringValue == "clockDrift" {
                #expect(throws: ClockError.clockDrift) {
                    try HybridClock.receive(local: local, remote: remote, nowMs: now)
                }
            } else {
                let next = try HybridClock.receive(local: local, remote: remote, nowMs: now)
                #expect(fields(next) == expectedFields(), "\(id)")
            }
        }
    }
}

/// merge-records.json: field-level merge, deletions, append-only records, stable text.
struct MergeRecordVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("merge-records").count == 18) }

    @Test(arguments: cases("merge-records"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        switch i["op"]?.stringValue {
        case "stableStringify":
            let value = try convert(AuraJSON.self, i["value"])
            #expect(value.stableText == e["text"]?.stringValue, "\(id)")
        case "appendOnly":
            let a = try convert([AuraJSON].self, i["a"])
            let b = try convert([AuraJSON].self, i["b"])
            let result = RecordMerge.unionAppendOnly(a, b)
            #expect(result.merged == (try convert([AuraJSON].self, e["merged"])), "\(id)")
            #expect(
                result.conflicts == (e["conflicts"]?.arrayValue ?? []).compactMap(\.stringValue),
                "\(id)")
        default:
            let a = try convert(VersionedRecord.self, i["a"])
            let b = try convert(VersionedRecord.self, i["b"])
            let rules = (i["rules"]?.objectValue ?? [:]).mapValues {
                ($0.arrayValue ?? []).compactMap(\.stringValue)
            }
            if e["error"]?.stringValue == "differentRecords" {
                #expect(throws: MergeError.differentRecords) {
                    try RecordMerge.merge(a, b, rules: rules)
                }
                return
            }
            let merged = try RecordMerge.merge(a, b, rules: rules)
            #expect(merged == (try convert(VersionedRecord.self, e["record"])), "\(id)")
            if i["op"]?.stringValue == "allOrders" {
                #expect(try RecordMerge.merge(b, a, rules: rules) == merged, "\(id)")
                #expect(try RecordMerge.merge(merged, merged, rules: rules) == merged, "\(id)")
                #expect(try RecordMerge.merge(merged, a, rules: rules) == merged, "\(id)")
            }
        }
    }
}
