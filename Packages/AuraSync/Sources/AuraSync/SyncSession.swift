// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraRules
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
    /// Copies this device let go of after the session (N16b, sharing.md rule 22).
    public var removedHere = 0
    /// Records this device may not hold that have not reached their person's home yet.
    public var waitingToGoHome = 0
}

/// The session protocol over any channel. Both sides run the same steps; the initiator speaks
/// first.
public enum SyncSession {
    /// 2: N16b, circle-wide records first, then each side's allowed subset (sharing.md 19).
    public static let proto = 2
    public static let minProto = 2
    static let batch = 100

    struct Hello: Codable {
        var proto: Int
        var minProto: Int
        var deviceId: String
        var nonce: String
        var current: Int
        var device: [String: AuraJSON]
        /// The data version this device holds (D-34); nil from a build before D-34.
        var dataVersion: Int?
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
        /// A video's bytes, base64 (N16b S6).
        var data: String?
    }

    /// Runs one session. Throws when the other side is not a member, fails to prove who it is, or
    /// breaks the protocol; nothing is taken in then.
    public static func run(
        careCircle: CareCircle, channel: any SyncChannel, initiator: Bool
    ) async throws -> SyncResult {
        do {
            let result = try await runInner(
                careCircle: careCircle, channel: channel, initiator: initiator)
            await channel.close()
            return result
        } catch {
            await channel.close()
            throw error
        }
    }

    private static func runInner(
        careCircle: CareCircle, channel: any SyncChannel, initiator: Bool
    ) async throws -> SyncResult {
        guard let membership = await careCircle.membership else { throw SyncError.notInCareCircle }
        let store = careCircle.store
        let myId = careCircle.deviceId
        let identity = await careCircle.identity
        guard let myRecord = await store.record(type: CareCircleTypes.device, id: myId) else {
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
                }, dataVersion: careCircle.dataVersion)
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
        // Both devices must hold the same data version (D-34): an older device could misread
        // what a newer one wrote, and a report from it would be wrong. Both sides note it, so
        // both stop the relay alerts between them and say which device needs the update.
        try await careCircle.noteDataVersion(
            peer: peer.deviceId, name: peer.device["name"]?.stringValue ?? "",
            version: peer.dataVersion)
        guard peer.dataVersion == careCircle.dataVersion else {
            throw SyncError.dataVersionDiffers(
                peerIsNewer: (peer.dataVersion ?? 0) > careCircle.dataVersion)
        }

        // The session key and sealed messages (rule 13).
        guard let careCircleKey = membership.key(epoch: epoch) else { throw SyncError.damaged }
        let sessionKey = SyncCrypto.sessionKey(
            careCircleKey: careCircleKey, nonces: (myNonce, peerNonce))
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
        let known = await careCircle.device(peer.deviceId)
        let claimed = CareCircleDevice(id: peer.deviceId, fields: peer.device)
        guard auth.t == "auth", let sig = auth.sig.flatMap(Base64URL.decode),
            let signingKey = known?.signingKey ?? claimed?.signingKey,
            SyncCrypto.verify(
                sig, message: authText(epoch, peerNonce, myNonce, peer.deviceId),
                publicKey: signingKey)
        else { throw SyncError.damaged }

        // Full or limited (rule 17).
        let peerRemoved = (known?.removed ?? false) || (claimed?.removed ?? false)
        let selfRemoved =
            await careCircle.removedAtMs != nil
            || CareCircleDevice(record: myRecord)?.removed == true
        let full =
            epoch == membership.epoch && peer.current == epoch && !peerRemoved && !selfRemoved
        let behind = selfRemoved || membership.epoch < peer.current
        let careCircleTypes: Set<String> = [CareCircleTypes.device, CareCircleTypes.key]

        /// Sends `set` (only what differs when `digest`) and takes the other side's records.
        func exchange(_ set: [VersionedRecord], digest useDigest: Bool) async throws -> (
            sent: Int, received: [VersionedRecord]
        ) {
            var toSend = set
            if useDigest {
                let digest = RecordDigest(records: set)
                try await send(Message(t: "summary", buckets: digest.buckets))
                let theirs = try await receive()
                guard theirs.t == "summary", let buckets = theirs.buckets, buckets.count == 256
                else { throw SyncError.protocolError("summary") }
                let differing = Set((0..<256).filter { digest.buckets[$0] != buckets[$0] })
                try await send(Message(t: "lines", lines: digest.lines(in: differing)))
                let lines = try await receive()
                guard lines.t == "lines" else { throw SyncError.protocolError("lines") }
                let peerHashes = RecordDigest.parse(lines.lines ?? [])
                toSend = set.filter { record in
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
            return (outgoing.count, received)
        }

        /// The video part of a full session (sharing.md rule 21): each side offers the complete
        /// videos the other may hold, asks for what it lacks from where it stopped, and sends the
        /// bytes in chunks; a finished file is checked against its hash. Returns the videos the peer
        /// holds as a home device of their person (`video/<name>:<hash>`).
        func exchangeVideos(
            policy: SharingPolicy, peerId: String, videos: (any SyncVideoStore)?
        ) async throws -> Set<String> {
            let byVideo = SessionVideos.seizuresByVideo(await store.allRecords())
            var offers: [String: SessionVideos.Offer] = [:]
            for name in videos?.names() ?? [] {
                guard let seizure = byVideo[name],
                    policy.mayHoldVideo(of: seizure, device: peerId),
                    let print = videos?.fingerprint(name)
                else { continue }
                offers[name] = SessionVideos.Offer(name: name, hash: print.hash, size: print.size)
            }
            // As a home device, which videos it holds (name and hash only), so a caregiver's
            // device knows its copy reached home (rule 22); only for seizures the peer made or
            // may hold.
            var held: [String] = []
            for name in videos?.names() ?? [] {
                guard let seizure = byVideo[name], let person = SharingPolicy.person(of: seizure),
                    policy.isHome(myId, of: person),
                    policy.mayHold(seizure, device: peerId)
                        || SeizureVideo(json: seizure.fields["video"]?.value)?.deviceId == peerId,
                    let print = videos?.fingerprint(name)
                else { continue }
                held.append("\(name):\(print.hash):\(print.size)")
            }
            try await send(
                Message(
                    t: "videos",
                    lines: offers.values.map { "\($0.name):\($0.hash):\($0.size)" }.sorted(),
                    count: nil, data: held.sorted().joined(separator: "\n")))
            let theirs = try await receive()
            guard theirs.t == "videos" else { throw SyncError.protocolError("videos") }
            var confirmed: Set<String> = []
            for item in (theirs.data ?? "").split(separator: "\n").map(String.init)
                .compactMap(SessionVideos.parse)
            {
                guard let seizure = byVideo[item.name],
                    let person = SharingPolicy.person(of: seizure),
                    policy.isHome(peerId, of: person)
                else { continue }
                confirmed.insert("video/\(item.name):\(item.hash)")
            }
            var wanted: [String: SessionVideos.Offer] = [:]
            var wants: [String] = []
            for offer in (theirs.lines ?? []).compactMap(SessionVideos.parse) {
                guard VideoRules.isSafeFileName(offer.name), let seizure = byVideo[offer.name],
                    let person = SharingPolicy.person(of: seizure)
                else { continue }
                if policy.isHome(peerId, of: person) {
                    confirmed.insert("video/\(offer.name):\(offer.hash)")
                }
                guard let videos, policy.mayHoldVideo(of: seizure, device: myId),
                    videos.fingerprint(offer.name)?.hash != offer.hash
                else { continue }
                wanted[offer.name] = offer
                wants.append(
                    "\(offer.name):\(offer.hash):\(videos.received(offer.name, hash: offer.hash))")
            }
            try await send(Message(t: "want", lines: wants))
            let asked = try await receive()
            guard asked.t == "want" else { throw SyncError.protocolError("want") }
            // Their wants: name, hash, offset; only what was offered, at the offered hash.
            let toSend = (asked.lines ?? []).compactMap(SessionVideos.parse).filter {
                offers[$0.name]?.hash == $0.hash
            }
            async let sending: Void = {
                for item in toSend {
                    var offset = item.size
                    let total = offers[item.name]?.size ?? 0
                    while offset < total {
                        guard
                            let bytes = videos?.read(
                                item.name, offset: offset, count: SessionVideos.chunk),
                            !bytes.isEmpty
                        else { break }
                        try await send(
                            Message(
                                t: "chunk", lines: [item.name, item.hash, String(offset)],
                                data: bytes.base64EncodedString()))
                        offset += bytes.count
                    }
                }
                try await send(Message(t: "videosDone"))
            }()
            while true {
                let message = try await receive()
                if message.t == "videosDone" { break }
                guard message.t == "chunk", let lines = message.lines, lines.count == 3,
                    let offer = wanted[lines[0]], offer.hash == lines[1],
                    let offset = Int(lines[2]), let videos,
                    let bytes = message.data.flatMap({ Data(base64Encoded: $0) })
                else { throw SyncError.protocolError("chunk") }
                // Out of step (a resend after a break): ignored; the next meeting resumes.
                guard offset == videos.received(offer.name, hash: offer.hash) else { continue }
                try videos.append(offer.name, hash: offer.hash, bytes)
                if videos.received(offer.name, hash: offer.hash) >= offer.size {
                    _ = try videos.finish(offer.name, hash: offer.hash)
                }
            }
            try await sending
            return confirmed
        }

        let previous = await careCircle.peer(peer.deviceId)
        var applied = Applied()
        var sentCount = 0
        if full {
            // 1. Circle-wide records first: devices, keys, keepers, grants (sharing.md rule 19).
            let wide = await store.allRecords().filter(SharingPolicy.isCareCircleWide)
            let first = try await exchange(wide, digest: true)
            sentCount += first.sent
            let firstApplied = await apply(
                first.received.filter(SharingPolicy.isCareCircleWide),
                refusedByMode: first.received.filter { !SharingPolicy.isCareCircleWide($0) }.count,
                to: store, myId: myId, since: previous?.syncedThrough)
            applied.add(firstApplied)

            // 2. Each side sends what the other may hold, and takes what it may hold itself.
            let policy = await careCircle.sharingPolicy()
            let personal = await store.allRecords().filter { !SharingPolicy.isCareCircleWide($0) }
            let offered = policy.subset(personal, for: peer.deviceId)
            let second = try await exchange(offered, digest: true)
            sentCount += second.sent
            let mine = second.received.filter {
                !SharingPolicy.isCareCircleWide($0) && policy.mayHold($0, device: myId)
            }
            let secondApplied = await apply(
                mine.map { policy.projected($0, for: myId) }, refusedByMode: 0, to: store,
                myId: myId, since: previous?.syncedThrough, policy: policy)
            applied.add(secondApplied)
            applied.notForThisDevice = second.received.count - mine.count

            // 3. Videos (rule 21).
            let videoConfirmed = try await exchangeVideos(
                policy: policy, peerId: peer.deviceId, videos: await careCircle.videoStore)
            try await careCircle.noteConfirmedHome(videoConfirmed)

            // What the peer now holds as a home device of its person (rule 20).
            let held = await store.allRecords().filter { record in
                guard let person = SharingPolicy.person(of: record) else { return false }
                return policy.isHome(peer.deviceId, of: person)
                    && policy.mayHold(record, device: peer.deviceId)
            }
            try await careCircle.noteConfirmedHome(Set(held.map(RecordDigest.confirmedKey)))
        } else {
            let all = await store.allRecords()
            let sendSet: [VersionedRecord]
            if behind {
                sendSet = all.filter { $0.type == CareCircleTypes.device && $0.id == myId }
            } else if peerRemoved {
                // A removed device learns only that it was removed (rule 11).
                sendSet = all.filter {
                    $0.type == CareCircleTypes.device && $0.id == peer.deviceId
                }
            } else {
                sendSet = all.filter { careCircleTypes.contains($0.type) }
            }
            let accepts: @Sendable (VersionedRecord) -> Bool = { record in
                if behind { return careCircleTypes.contains(record.type) }
                return record.type == CareCircleTypes.device && record.id == peer.deviceId
            }
            let only = try await exchange(sendSet, digest: false)
            sentCount = only.sent
            applied = await apply(
                only.received.filter(accepts),
                refusedByMode: only.received.filter { !accepts($0) }.count, to: store,
                myId: myId, since: previous?.syncedThrough)
        }

        let through = await store.allRecords().compactMap(\.latestStamp).max()?.text
        try await careCircle.notePeer(
            PeerState(
                deviceId: peer.deviceId, lastMetMs: await careCircle.nowMilliseconds,
                syncedThrough: through, conflicts: applied.conflicts, refused: applied.refused.count
            ))
        let keysChanged = try await careCircle.adoptKeys()
        // Copies this device may no longer hold go once home has them (sharing.md rule 22).
        let tidied = full ? try await careCircle.tidy() : SharingTidy()
        return SyncResult(
            peerId: peer.deviceId,
            peerName: (known ?? claimed)?.name ?? "",
            mode: full ? .full : .limited, sent: sentCount, changed: applied.changed,
            refused: applied.refused, conflicts: applied.conflicts, keysChanged: keysChanged,
            peerRemoved: peerRemoved, removedHere: tidied.removed,
            waitingToGoHome: tidied.waiting.values.reduce(0, +))
    }

    struct Applied {
        var changed = 0
        var refused: [String] = []
        var conflicts: [ConflictNote] = []
        /// Records the other device offered that this one may not hold (N16b): not taken in.
        var notForThisDevice = 0

        mutating func add(_ other: Applied) {
            changed += other.changed
            refused += other.refused
            conflicts += other.conflicts
        }
    }

    /// Merges records from another device; refusals are listed, never written (rule 18).
    static func apply(
        _ records: [VersionedRecord], refusedByMode: Int, to store: RecordStore, myId: String,
        since: String?, policy: SharingPolicy? = nil
    ) async -> Applied {
        var result = Applied()
        if refusedByMode > 0 {
            result.refused.append("not allowed in this session: \(refusedByMode)")
        }
        let sinceStamp = since.flatMap(Stamp.init(text:))
        for record in records {
            if let reason = policy?.refusal(of: record) {
                result.refused.append(reason)
                continue
            }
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
            } catch StoreError.newerDataVersion {
                result.refused.append("\(record.type)/\(record.id): from a newer version")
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

    /// `<type>/<id>:<hash>`: a record as a home device was known to hold it (sharing.md rule 20).
    /// A later edit has another hash, so it is not confirmed until it has gone home too.
    static func confirmedKey(_ record: VersionedRecord) -> String {
        "\(key(record)):\(hash(record))"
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
