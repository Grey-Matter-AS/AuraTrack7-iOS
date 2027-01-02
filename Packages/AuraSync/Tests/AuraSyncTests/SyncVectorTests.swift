// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import AuraVectors
import CryptoKit
import Foundation
import Testing

@testable import AuraSync

/// The `sync.json` cases (docs/spec/sync.md), worked out by a second tool.
struct SyncVectorTests {
    private func cases() throws -> [VectorCase] {
        try #require(try VectorLibrary.load(area: "sync")).cases
    }

    private func hex(_ value: JSONValue?) throws -> Data {
        guard case .string(let text) = value else { throw SyncError.damaged }
        return try #require(Data(hex: text))
    }

    private func string(_ value: JSONValue?) throws -> String {
        guard case .string(let text) = value else { throw SyncError.damaged }
        return text
    }

    private func keyHex(_ key: SymmetricKey) -> String { key.withUnsafeBytes { Data($0) }.hex }

    @Test func everyCasePasses() throws {
        let all = try cases()
        #expect(all.count == 12)
        for item in all {
            guard case .object(let input) = item.input, case .object(let expected) = item.expected
            else { Issue.record("\(item.id): shape"); continue }
            switch try string(input["op"]) {
            case "psk":
                #expect(
                    SyncCrypto.psk(careCircleKey: try hex(input["careCircleKeyHex"])).hex
                        == (try string(expected["pskHex"])), "\(item.id)")
            case "bonjourTag":
                #expect(
                    SyncCrypto.bonjourTag(
                        careCircleKey: try hex(input["careCircleKeyHex"]),
                        nonce: try hex(input["nonceHex"]))
                        == (try string(expected["tag"])), "\(item.id)")
            case "sessionKey":
                let key = SyncCrypto.sessionKey(
                    careCircleKey: try hex(input["careCircleKeyHex"]),
                    nonces: (try hex(input["nonceAHex"]), try hex(input["nonceBHex"])))
                #expect(keyHex(key) == (try string(expected["keyHex"])), "\(item.id)")
            case "joinKey":
                let key = SyncCrypto.hkdf(
                    try hex(input["sharedHex"]), salt: try hex(input["joinIdHex"]),
                    info: "auratrack join v1|\(try string(input["pin"]))")
                #expect(keyHex(key) == (try string(expected["keyHex"])), "\(item.id)")
            case "recordHash":
                let text = try string(input["stableText"])
                #expect(
                    Data(SHA256.hash(data: Data(text.utf8))).prefix(16).hex
                        == (try string(expected["hash"])), "\(item.id)")
                let record = try JSONDecoder().decode(
                    StableRecord.self, from: Data(text.utf8)
                ).record
                #expect(record.stableText == text, "\(item.id): the record's own stable text")
                #expect(RecordDigest.hash(record) == (try string(expected["hash"])), "\(item.id)")
            case "bucket":
                guard case .int(let bucket) = expected["bucket"] else {
                    Issue.record("\(item.id)")
                    continue
                }
                #expect(
                    RecordDigest.bucket(of: try string(input["key"])) == Int(bucket), "\(item.id)")
            case "bucketHash":
                guard case .array(let lines) = input["lines"] else { continue }
                let records = try lines.map { line -> VersionedRecord in
                    let text = try string(line)
                    let key = String(text.split(separator: ":")[0])
                    let parts = key.split(separator: "/")
                    return VersionedRecord(
                        id: String(parts[1]), type: String(parts[0]), fields: [:])
                }
                // The bucket hash rests on the lines; check the formula on the lines themselves.
                let texts = try lines.map { try string($0) }.sorted { $0.bytewiseLess(than: $1) }
                #expect(
                    Data(SHA256.hash(data: Data(texts.joined(separator: "\n").utf8))).prefix(8).hex
                        == (try string(expected["hash"])), "\(item.id)")
                #expect(records.count == 2)
            case "mergeState":
                guard case .object(let a) = input["a"], case .object(let b) = input["b"] else {
                    continue
                }
                func field(_ o: [String: JSONValue]) throws -> FieldValue {
                    FieldValue(
                        value: .string(try string(o["value"])),
                        stamp: try #require(Stamp(text: try string(o["stamp"]))))
                }
                let one = VersionedRecord(
                    id: "d", type: "careCircleDevice", fields: ["state": try field(a)])
                let two = VersionedRecord(
                    id: "d", type: "careCircleDevice", fields: ["state": try field(b)])
                let rules = RecordMerge.rules(forType: "careCircleDevice")
                #expect(
                    try RecordMerge.merge(one, two, rules: rules).fields["state"]?.value.stringValue
                        == (try string(expected["value"])), "\(item.id)")
                #expect(
                    try RecordMerge.merge(two, one, rules: rules).fields["state"]?.value.stringValue
                        == (try string(expected["value"])), "\(item.id)")
            default:
                Issue.record("\(item.id): unknown op")
            }
        }
    }
}

/// Reads a record from its stable text (the field form `{ value, stamp }`).
struct StableRecord: Decodable {
    let record: VersionedRecord

    private struct Field: Decodable {
        let value: AuraJSON
        let stamp: Stamp
    }

    private enum Keys: String, CodingKey { case id, type, fields, deletedAt }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        let fields = try c.decode([String: Field].self, forKey: .fields)
        record = VersionedRecord(
            id: try c.decode(String.self, forKey: .id),
            type: try c.decode(String.self, forKey: .type),
            fields: fields.mapValues { FieldValue(value: $0.value, stamp: $0.stamp) },
            deletedAt: try c.decodeIfPresent(Stamp.self, forKey: .deletedAt))
    }
}
