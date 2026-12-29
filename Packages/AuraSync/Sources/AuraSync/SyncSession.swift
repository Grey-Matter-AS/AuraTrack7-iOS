// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import CryptoKit
import Foundation

/// What a session did (docs/spec/sync.md rules 13 to 19).
public struct SyncResult: Sendable, Equatable {
    public enum Mode: String, Sendable { case full, limited }

    public var peerId: String
    public var peerName: String
    public var mode: Mode
    /// Records sent to the other device.
    public var sent: Int
    /// Records that changed here.
    public var changed: Int
    /// Records refused (`<type>/<id>: <reason>`), never written.
    public var refused: [String]
    public var conflicts: [ConflictNote]
    /// This device moved to a newer epoch or learnt that it was removed.
    public var keysChanged: Bool
    public var peerRemoved: Bool
}

/// The session protocol over any channel. Both sides run the same steps; the initiator speaks
/// first.
public enum SyncSession {
    public static let proto = 1
    public static let minProto = 1
    static let batch = 100

    struct Hello: Codable {
        var proto: Int
        var minProto: Int
        var deviceId: String
        var nonce: String
        var current: Int
        var device: [String: AuraJSON]
    }

    struct Wrapper: Codable {
        var epoch: Int?
        var unknownEpoch: Int?
        var iv: String?
        var ct: String?
    }

    struct Message: Codable {
        var t: String
        var sig: String?
        var buckets: [String]?
        var lines: [String]?
        var records: [VersionedRecord]?
        var count: Int?
        var reason: String?
    }

    /// Runs one session. Throws when the other side is not a member, fails to prove who it is, or
    /// breaks the protocol; nothing is taken in then.
    public static func run(
        household: Household, channel: any SyncChannel, initiator: Bool
    ) async throws -> SyncResult {
        do {
            let result = try await runInner(
                household: household, channel: channel, initiator: initiator)
            await channel.close()
            return result
        } catch {
            await channel.close()
            throw error
        }
    }

    private static func runInner(
        household: Household, channel: any SyncChannel, initiator: Bool
    ) async throws -> SyncResult {
        guard let membership = await household.membership else { throw SyncError.notInHousehold }
        let store = household.store
        let myId = household.deviceId
        let identity = await household.identity
        guard let myRecord = await store.record(type: HouseholdTypes.device, id: myId) else {
            throw SyncError.unknownDevice
        }
        let myNonce = SyncCrypto.random(16)
        func hello(_ epoch: Int) throws -> Data {
            guard let key = membership.key(epoch: epoch) else { throw SyncError.damaged }
            let body = Hello(
                proto: proto, minProto: minProto, deviceId: myId,
                nonce: Base64URL.encode(myNonce), current: membership.epoch,
                device: myRecord.fields.mapValues(\.value).filter {
                    ["name", "platform", "agreementKey", "signingKey", "state"].contains($0.key)
                })
            let sealed = try Sealing.seal(
                try JSONEncoder().encode(body), key: SymmetricKey(data: key),
                aad: Data("sync:hello:\(epoch)".utf8))
            return try JSONEncoder().encode(
                Wrapper(epoch: epoch, unknownEpoch: nil, iv: sealed.iv, ct: sealed.ct))
        }
        func openHello(_ frame: Data, epoch: Int) throws -> Hello {
            guard let wrapper = try? JSONDecoder().decode(Wrapper.self, from: frame),
                wrapper.epoch == epoch, let iv = wrapper.iv, let ct = wrapper.ct,
                let key = membership.key(epoch: epoch),
                let plain = try? Sealing.open(
                    SealedValue(iv: iv, ct: ct), key: SymmetricKey(data: key),
                    aad: Data("sync:hello:\(epoch)".utf8)),
                let body = try? JSONDecoder().decode(Hello.self, from: plain)
            else { throw SyncError.damaged }
            return body
        }

        // Hellos (rules 13, 14).
        var epoch = membership.epoch
        let peer: Hello
        if initiator {
            try await channel.send(try hello(epoch))
            var frame = try await channel.receive()
            if let wrapper = try? JSONDecoder().decode(Wrapper.self, from: frame),
                let older = wrapper.unknownEpoch
            {
                guard older < epoch, membership.key(epoch: older) != nil else {
                    throw SyncError.damaged
                }
                epoch = older
                try await channel.send(try hello(epoch))
                frame = try await channel.receive()
            }
            peer = try openHello(frame, epoch: epoch)
        } else {
            let frame = try await channel.receive()
            guard let wrapper = try? JSONDecoder().decode(Wrapper.self, from: frame),
                let asked = wrapper.epoch
            else { throw SyncError.damaged }
            if membership.key(epoch: asked) == nil {
                try await channel.send(
                    try JSONEncoder().encode(
                        Wrapper(epoch: nil, unknownEpoch: membership.epoch, iv: nil, ct: nil)))
                let retry = try await channel.receive()
                guard let again = try? JSONDecoder().decode(Wrapper.self, from: retry),
                    let retried = again.epoch, membership.key(epoch: retried) != nil
                else { throw SyncError.damaged }
                epoch = retried
                peer = try openHello(retry, epoch: epoch)
            } else {
                epoch = asked
                peer = try openHello(frame, epoch: epoch)
            }
            try await channel.send(try hello(epoch))
        }
        guard peer.deviceId != myId, let peerNonce = Base64URL.decode(peer.nonce),
            peerNonce.count == 16
        else { throw SyncError.damaged }
        guard peer.proto >= minProto, proto >= peer.minProto else { throw SyncError.updateNeeded }

        // The session key and sealed messages (rule 13).
        guard let householdKey = membership.key(epoch: epoch) else { throw SyncError.damaged }
        let sessionKey = SyncCrypto.sessionKey(
            householdKey: householdKey, nonces: (myNonce, peerNonce))
        let counters = Counters()
        func send(_ message: Message) async throws {
            let seq = await counters.nextSend()
            let sealed = try Sealing.seal(
                try JSONEncoder().encode(message), key: sessionKey,
                aad: Data("sync:\(myId):\(seq)".utf8))
            try await channel.send(try JSONEncoder().encode(sealed))
        }
        func receive() async throws -> Message {
            let frame = try await channel.receive()
            let seq = await counters.nextReceive()
            guard let sealed = try? JSONDecoder().decode(SealedValue.self, from: frame),
                let plain = try? Sealing.open(
                    sealed, key: sessionKey, aad: Data("sync:\(peer.deviceId):\(seq)".utf8)),
                let message = try? JSONDecoder().decode(Message.self, from: plain)
            else { throw SyncError.damaged }
            if message.t == "error" { throw SyncError.protocolError(message.reason ?? "") }
            return message
        }

        // Who it is (rule 15).
        let authText = { (epoch: Int, own: Data, other: Data, id: String) in
            Data(
                "auratrack sync auth v1|\(epoch)|\(Base64URL.encode(own))|\(Base64URL.encode(other))|\(id)"
                    .utf8)
        }
        let signature = try SyncCrypto.sign(
            authText(epoch, myNonce, peerNonce, myId), privateKey: identity.signingPrivate)
        try await send(Message(t: "auth", sig: Base64URL.encode(signature)))
        let auth = try await receive()
        let known = await household.device(peer.deviceId)
        let claimed = HouseholdDevice(id: peer.deviceId, fields: peer.device)
        guard auth.t == "auth", let sig = auth.sig.flatMap(Base64URL.decode),
            let signingKey = known?.signingKey ?? claimed?.signingKey,
            SyncCrypto.verify(
                sig, message: authText(epoch, peerNonce, myNonce, peer.deviceId),
                publicKey: signingKey)
        else { throw SyncError.damaged }

        // Full or limited (rule 17).
        let peerRemoved = (known?.removed ?? false) || (claimed?.removed ?? false)
        let selfRemoved =
            await household.removedAtMs != nil
            || HouseholdDevice(record: myRecord)?.removed == true
        let full =
            epoch == membership.epoch && peer.current == epoch && !peerRemoved && !selfRemoved
        let behind = selfRemoved || membership.epoch < peer.current
        let householdTypes: Set<String> = [HouseholdTypes.device, HouseholdTypes.key]

        let all = await store.allRecords()
        let sendSet: [VersionedRecord]
        if full {
            sendSet = all
        } else if behind {
            sendSet = all.filter { $0.type == HouseholdTypes.device && $0.id == myId }
        } else if peerRemoved {
            // A removed device learns only that it was removed (rule 11).
            sendSet = all.filter { $0.type == HouseholdTypes.device && $0.id == peer.deviceId }
        } else {
            sendSet = all.filter { householdTypes.contains($0.type) }
        }
        let accepts: @Sendable (VersionedRecord) -> Bool = { record in
            if full { return true }
            if behind { return householdTypes.contains(record.type) }
            return record.type == HouseholdTypes.device && record.id == peer.deviceId
        }

        // What differs (rule 18).
        var toSend = sendSet
        if full {
            let digest = RecordDigest(records: sendSet)
            try await send(Message(t: "summary", buckets: digest.buckets))
            let theirs = try await receive()
            guard theirs.t == "summary", let buckets = theirs.buckets, buckets.count == 256 else {
                throw SyncError.protocolError("summary")
            }
            let differing = Set((0..<256).filter { digest.buckets[$0] != buckets[$0] })
            try await send(Message(t: "lines", lines: digest.lines(in: differing)))
            let lines = try await receive()
            guard lines.t == "lines" else { throw SyncError.protocolError("lines") }
            let peerHashes = RecordDigest.parse(lines.lines ?? [])
            toSend = sendSet.filter { record in
                let key = RecordDigest.key(record)
                guard differing.contains(RecordDigest.bucket(of: key)) else { return false }
                return peerHashes[key] != RecordDigest.hash(record)
            }
        }

        // Records both ways at once, so neither side waits on a full buffer.
        let outgoing = toSend
        async let sending: Void = {
            for start in stride(from: 0, to: outgoing.count, by: batch) {
                let slice = Array(outgoing[start..<min(start + batch, outgoing.count)])
                try await send(Message(t: "records", records: slice))
            }
            try await send(Message(t: "done", count: outgoing.count))
        }()
        var received: [VersionedRecord] = []
        while true {
            let message = try await receive()
            if message.t == "records" {
                received += message.records ?? []
            } else if message.t == "done" {
                guard message.count == received.count else {
                    throw SyncError.protocolError("count")
                }
                break
            } else {
                throw SyncError.protocolError(message.t)
            }
        }
        try await sending

        // Take in (rules 18, 19).
        let previous = await household.peer(peer.deviceId)
        let applied = await apply(
            received.filter(accepts), refusedByMode: received.filter { !accepts($0) }.count,
            to: store, myId: myId, since: previous?.syncedThrough)
        let through = await store.allRecords().compactMap(\.latestStamp).max()?.text
        try await household.notePeer(
            PeerState(
                deviceId: peer.deviceId, lastMetMs: await household.nowMilliseconds,
                syncedThrough: through, conflicts: applied.conflicts, refused: applied.refused.count
            ))
        let keysChanged = try await household.adoptKeys()
        return SyncResult(
            peerId: peer.deviceId,
            peerName: (known ?? claimed)?.name ?? "",
            mode: full ? .full : .limited, sent: toSend.count, changed: applied.changed,
            refused: applied.refused, conflicts: applied.conflicts, keysChanged: keysChanged,
            peerRemoved: peerRemoved)
    }

    struct Applied {
        var changed = 0
        var refused: [String] = []
        var conflicts: [ConflictNote] = []
    }

    /// Merges records from another device; refusals are listed, never written (rule 18).
    static func apply(
        _ records: [VersionedRecord], refusedByMode: Int, to store: RecordStore, myId: String,
        since: String?
    ) async -> Applied {
        var result = Applied()
        if refusedByMode > 0 {
            result.refused.append("not allowed in this session: \(refusedByMode)")
        }
        let sinceStamp = since.flatMap(Stamp.init(text:))
        for record in records {
            let local = await store.record(type: record.type, id: record.id)
            do {
                let merged = try await store.merge(record)
                if merged != local { result.changed += 1 }
                if let local, let sinceStamp {
                    for (name, ours) in local.fields {
                        guard let theirs = record.fields[name], theirs.value != ours.value,
                            ours.stamp.node == myId, theirs.stamp.node != myId,
                            ours.stamp > sinceStamp, theirs.stamp > sinceStamp
                        else { continue }
                        result.conflicts.append(
                            ConflictNote(
                                recordType: record.type, recordId: record.id, field: name,
                                keptOurs: merged.fields[name] == ours))
                    }
                }
            } catch StoreError.missingDataVersion {
                result.refused.append("\(record.type)/\(record.id): no dataVersion")
            } catch ClockError.clockDrift {
                result.refused.append("\(record.type)/\(record.id): clock more than 24 hours ahead")
            } catch {
                result.refused.append("\(record.type)/\(record.id): \(error)")
            }
        }
        return result
    }
}

/// The sequence numbers of sealed frames, per direction.
actor Counters {
    private var sent = 0
    private var received = 0

    func nextSend() -> Int {
        defer { sent += 1 }
        return sent
    }

    func nextReceive() -> Int {
        defer { received += 1 }
        return received
    }
}

/// Per-record hashes in 256 buckets (rule 18).
struct RecordDigest {
    let hashes: [String: String]
    let buckets: [String]

    static func key(_ record: VersionedRecord) -> String { "\(record.type)/\(record.id)" }

    static func hash(_ record: VersionedRecord) -> String {
        Data(SHA256.hash(data: Data(record.stableText.utf8))).prefix(16).hex
    }

    static func bucket(of key: String) -> Int {
        Int(Data(SHA256.hash(data: Data(key.utf8)))[0])
    }

    init(records: [VersionedRecord]) {
        var hashes: [String: String] = [:]
        var grouped: [Int: [String]] = [:]
        for record in records {
            let key = Self.key(record)
            let hash = Self.hash(record)
            hashes[key] = hash
            grouped[Self.bucket(of: key), default: []].append("\(key):\(hash)")
        }
        self.hashes = hashes
        buckets = (0..<256).map { index in
            guard let lines = grouped[index] else { return "" }
            let text = lines.sorted { $0.bytewiseLess(than: $1) }.joined(separator: "\n")
            return Data(SHA256.hash(data: Data(text.utf8))).prefix(8).hex
        }
    }

    func lines(in buckets: Set<Int>) -> [String] {
        hashes.filter { buckets.contains(Self.bucket(of: $0.key)) }.map { "\($0.key):\($0.value)" }
            .sorted()
    }

    static func parse(_ lines: [String]) -> [String: String] {
        var result: [String: String] = [:]
        for line in lines {
            guard let colon = line.lastIndex(of: ":") else { continue }
            result[String(line[..<colon])] = String(line[line.index(after: colon)...])
        }
        return result
    }
}
