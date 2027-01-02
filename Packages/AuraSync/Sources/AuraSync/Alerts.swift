// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation

/// What an alert says (docs/spec/relay.md rule 4).
public struct AlertContent: Sendable, Equatable, Codable {
    public enum Kind: String, Sendable, Codable {
        /// `seizureEnded`: End Seizure was tapped and recovery is still timed; the caregivers'
        /// own long-seizure reminder is withdrawn (C2). `ended`: the whole recording ended.
        case started, long, seizureEnded, ended
    }

    public struct Place: Sendable, Equatable, Codable {
        /// Latitude and longitude in 1/100,000 degree; accuracy in metres.
        public var la: Int
        public var lo: Int
        public var ac: Int

        public init(latitude: Double, longitude: Double, accuracy: Double) {
            la = Int((latitude * 100_000).rounded())
            lo = Int((longitude * 100_000).rounded())
            ac = max(0, Int(accuracy.rounded()))
        }

        public var latitude: Double { Double(la) / 100_000 }
        public var longitude: Double { Double(lo) / 100_000 }
    }

    public var v: Int
    public var id: String
    public var k: Kind
    public var from: String
    public var rid: String
    public var pid: String
    public var n: String?
    public var st: Int64
    public var al: Int64
    public var en: Int64?
    public var sent: Int64
    public var loc: Place?
    public var sig: String?

    public init(
        id: String = UUID().uuidString.lowercased(), kind: Kind, from: String, recordingId: String,
        personId: String, name: String?, startMs: Int64, alertAtMs: Int64, endMs: Int64? = nil,
        sentMs: Int64, place: Place? = nil
    ) {
        v = 1
        self.id = id
        k = kind
        self.from = from
        rid = recordingId
        pid = personId
        n = name.map { String($0.prefix(Alerts.maxNameLength)) }
        st = startMs
        al = alertAtMs
        en = endMs
        sent = sentMs
        loc = place
    }

    /// The stable text the signature covers: every key but `sig`, sorted.
    public var signedText: String {
        var copy = self
        copy.sig = nil
        guard let data = try? JSONEncoder().encode(copy),
            let json = try? JSONDecoder().decode(AuraJSON.self, from: data)
        else { return "" }
        return json.stableText
    }
}

/// Sealing, opening and checking alerts (relay.md rules 5 to 7, 11).
public enum Alerts {
    public static let paddedSize = 640
    public static let maxNameLength = 40
    public static let payloadBytes = 65 + 12 + paddedSize + 16
    public static let info = "auratrack alert v1"
    public static let maxAgeMs: Int64 = 15 * 60_000
    public static let maxAheadMs: Int64 = 5 * 60_000

    public enum Refusal: String, Sendable, Equatable {
        case damaged, unknownSender, removedSender, badSignature, replayed, tooOld
    }

    /// Signs, pads to 640 bytes (dropping the name, then the place, when it would not fit) and
    /// seals to one recipient. The payload is base64url.
    public static func seal(
        _ content: AlertContent, signingKey: Data, recipientId: String, recipientKey: Data
    ) throws -> String {
        var alert = content
        var body = try signedBody(&alert, signingKey: signingKey)
        if body.count + 2 > paddedSize, alert.n != nil {
            alert.n = nil
            body = try signedBody(&alert, signingKey: signingKey)
        }
        if body.count + 2 > paddedSize, alert.loc != nil {
            alert.loc = nil
            body = try signedBody(&alert, signingKey: signingKey)
        }
        guard body.count + 2 <= paddedSize else { throw SyncError.protocolError("alert too long") }
        var padded = Data([UInt8(body.count >> 8), UInt8(body.count & 0xff)]) + body
        padded += SyncCrypto.random(paddedSize - padded.count)
        let box = try SyncCrypto.seal(
            padded, to: recipientKey, info: info, aad: "alert:\(recipientId)")
        guard let compact = box.compact, compact.count == payloadBytes else {
            throw SyncError.damaged
        }
        return Base64URL.encode(compact)
    }

    private static func signedBody(_ alert: inout AlertContent, signingKey: Data) throws -> Data {
        alert.sig = nil
        let signature = try SyncCrypto.sign(Data(alert.signedText.utf8), privateKey: signingKey)
        alert.sig = Base64URL.encode(signature)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(alert)
    }

    /// Opens a payload with this device's key and checks the sender against this device's own
    /// copy of the Care Circle; never trusts what the alert says about itself.
    public static func open(
        payload: String, kit: AlertKit, seen: Set<String>, nowMs: Int64
    ) -> Result<(AlertContent, AlertKit.Member), RefusalError> {
        guard let compact = Base64URL.decode(payload), compact.count == payloadBytes,
            let box = SealedToDevice(compact: compact),
            let padded = try? SyncCrypto.open(
                box, privateKey: kit.agreementPrivate, info: info, aad: "alert:\(kit.deviceId)"),
            padded.count == paddedSize
        else { return .failure(RefusalError(.damaged)) }
        let length = Int(padded[0]) << 8 | Int(padded[1])
        guard length + 2 <= paddedSize,
            let alert = try? JSONDecoder().decode(
                AlertContent.self, from: padded.subdata(in: 2..<(2 + length))), alert.v == 1
        else { return .failure(RefusalError(.damaged)) }
        guard let sender = kit.members.first(where: { $0.deviceId == alert.from }) else {
            return .failure(RefusalError(.unknownSender))
        }
        guard !sender.removed else { return .failure(RefusalError(.removedSender)) }
        guard let sig = alert.sig.flatMap(Base64URL.decode),
            SyncCrypto.verify(
                sig, message: Data(alert.signedText.utf8), publicKey: sender.signingKey)
        else { return .failure(RefusalError(.badSignature)) }
        guard !seen.contains(alert.id) else { return .failure(RefusalError(.replayed)) }
        guard alert.sent >= nowMs - maxAgeMs, alert.sent <= nowMs + maxAheadMs else {
            return .failure(RefusalError(.tooOld))
        }
        return .success((alert, sender))
    }

    public struct RefusalError: Error, Sendable, Equatable {
        public let reason: Refusal
        init(_ reason: Refusal) { self.reason = reason }
    }
}

/// What this device keeps to send and to check alerts (relay.md rule 14).
public struct AlertKit: Sendable, Equatable, Codable {
    public struct Member: Sendable, Equatable, Codable {
        public var deviceId: String
        public var name: String
        public var platform: String
        public var agreementKey: Data
        public var signingKey: Data
        public var pushAddress: String?
        public var pushSecret: String?
        public var follows: [String]
        public var alerts: Bool
        public var removed: Bool
        /// Patients this device is not linked to (D-33, care-circle.md rule 23); nil before
        /// N16b, when nobody was withheld.
        public var withheld: [String]?

        public func follows(person: String) -> Bool {
            alerts && !removed && (follows.contains("*") || follows.contains(person))
                && !(withheld ?? []).contains(person)
        }
    }

    public var careCircleId: String
    public var deviceId: String
    public var agreementPrivate: Data
    public var signingPrivate: Data
    public var members: [Member]
    public var relayOn: Bool
    public var alertLocation: Bool
    public var namesInAlerts: Bool
    /// Devices met with a different data version (D-34): no relay alert goes to them.
    public var paused: [String]? = nil
    /// This device is older than one of its Care Circle (D-34): it sends no relay alert until
    /// it is updated. Its own alarms still ring.
    public var needsUpdate: Bool? = nil

    /// Who gets an alert about a person: active members with alerts on that follow them and have
    /// an address, except this device (rule 8).
    public func recipients(person: String) -> [Member] {
        guard needsUpdate != true else { return [] }
        let paused = Set(paused ?? [])
        return members.filter {
            $0.deviceId != deviceId && $0.follows(person: person) && $0.pushAddress != nil
                && $0.pushSecret != nil && !paused.contains($0.deviceId)
        }
    }

    /// Made from the Care Circle as this device knows it.
    public static func make(careCircle: CareCircle) async -> AlertKit? {
        guard let membership = await careCircle.membership else { return nil }
        let identity = await careCircle.identity
        let choices = await careCircle.choices()
        let policy = await careCircle.sharingPolicy()
        let decided = policy.care.keys.sorted()
        let members = await careCircle.devices().map { device in
            Member(
                deviceId: device.id, name: device.name, platform: device.platform,
                agreementKey: device.agreementKey,
                signingKey: device.signingKey, pushAddress: device.pushAddress,
                pushSecret: device.pushSecret, follows: device.follows, alerts: device.alerts,
                removed: device.removed,
                withheld: decided.filter { !policy.receivesAlerts(device.id, about: $0) })
        }
        return AlertKit(
            careCircleId: membership.careCircleId, deviceId: careCircle.deviceId,
            agreementPrivate: identity.agreementPrivate, signingPrivate: identity.signingPrivate,
            members: members, relayOn: choices.relayOn, alertLocation: choices.alertLocation,
            namesInAlerts: choices.namesInAlerts,
            paused: await careCircle.versionPauses.map(\.deviceId),
            needsUpdate: await careCircle.needsUpdate)
    }
}

/// The relay's side of the format, which the app makes (relay.md rules 2, 8).
public enum Relay {
    public static let addressInfo = "auratrack relay address v1"
    public static let maxItems = 16

    struct Address: Codable {
        var v: Int
        var t: String
        var e: String
        var b: String
        var s: String
        var c: Bool
    }

    /// A new push secret (32 random bytes, base64url).
    public static func makeSecret() -> String { Base64URL.encode(SyncCrypto.random(32)) }

    /// The sealed address of a push token, for the relay only.
    public static func sealAddress(
        token: Data, production: Bool, bundleId: String, secret: String, critical: Bool,
        relayPublicKey: Data
    ) throws -> String {
        let address = Address(
            v: 1, t: token.hex, e: production ? "production" : "development", b: bundleId,
            s: secret,
            c: critical)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let box = try SyncCrypto.seal(
            try encoder.encode(address), to: relayPublicKey, info: addressInfo, aad: "relay:address"
        )
        guard let compact = box.compact else { throw SyncError.damaged }
        return Base64URL.encode(compact)
    }

    /// HMAC-SHA-256(push secret, `auratrack relay v1|<sent>|<p>`), base64url.
    public static func proof(secret: String, sent: Int64, payload: String) -> String? {
        guard let key = Base64URL.decode(secret) else { return nil }
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data("auratrack relay v1|\(sent)|\(payload)".utf8), using: SymmetricKey(data: key))
        return Base64URL.encode(Data(mac))
    }

    public struct Item: Sendable, Equatable, Codable {
        public var a: String
        public var p: String
        public var m: String
    }

    public struct Request: Sendable, Equatable, Codable {
        public var v: Int
        public var sent: Int64
        public var items: [Item]
    }

    /// The requests (16 items each) that send this alert to every recipient.
    public static func requests(for content: AlertContent, kit: AlertKit) throws -> [Request] {
        let items: [Item] = try kit.recipients(person: content.pid).compactMap { member in
            guard let address = member.pushAddress, let secret = member.pushSecret else {
                return nil
            }
            let payload = try Alerts.seal(
                content, signingKey: kit.signingPrivate, recipientId: member.deviceId,
                recipientKey: member.agreementKey)
            guard let proof = proof(secret: secret, sent: content.sent, payload: payload) else {
                return nil
            }
            return Item(a: address, p: payload, m: proof)
        }
        return stride(from: 0, to: items.count, by: maxItems).map {
            Request(
                v: 1, sent: content.sent, items: Array(items[$0..<min($0 + maxItems, items.count)]))
        }
    }

    /// For tests and a future check: opens a sealed address with the relay's private key.
    static func openAddress(_ text: String, relayPrivateKey: Data) throws -> Address {
        guard let compact = Base64URL.decode(text), let box = SealedToDevice(compact: compact)
        else {
            throw SyncError.damaged
        }
        let plain = try SyncCrypto.open(
            box, privateKey: relayPrivateKey, info: addressInfo, aad: "relay:address")
        return try JSONDecoder().decode(Address.self, from: plain)
    }
}
