// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import CryptoKit
import Foundation

/// The invite a member shows as a QR code (docs/spec/sync.md rule 5).
public struct JoinInvite: Sendable, Equatable, Codable {
    public static let prefix = "AT7J1:"
    public static let lifetimeMs: Int64 = 10 * 60_000

    public var v: Int
    public var joinId: String
    /// The member's one-time P-256 public key.
    public var key: String
    /// Names the invite on the local network.
    public var tag: String
    public var until: Int64

    public var text: String { Self.prefix + Base64URL.encode(JoinCodec.encode(self)) }

    public init(v: Int, joinId: String, key: String, tag: String, until: Int64) {
        self.v = v
        self.joinId = joinId
        self.key = key
        self.tag = tag
        self.until = until
    }

    public init?(text: String) {
        guard let value: JoinInvite = JoinCodec.decode(text, prefix: Self.prefix), value.v == 1
        else { return nil }
        self = value
    }
}

/// The new device's request (rule 6).
public struct JoinRequest: Sendable, Equatable, Codable {
    public static let prefix = "AT7R1:"

    public var v: Int
    public var joinId: String
    public var key: String
    public var iv: String
    public var ct: String

    public var text: String { Self.prefix + Base64URL.encode(JoinCodec.encode(self)) }

    public init(v: Int, joinId: String, key: String, iv: String, ct: String) {
        self.v = v
        self.joinId = joinId
        self.key = key
        self.iv = iv
        self.ct = ct
    }

    public init?(text: String) {
        guard let value: JoinRequest = JoinCodec.decode(text, prefix: Self.prefix), value.v == 1
        else { return nil }
        self = value
    }
}

/// The member's answer (rule 6).
public struct JoinAccept: Sendable, Equatable, Codable {
    public static let prefix = "AT7A1:"

    public var v: Int
    public var joinId: String
    public var iv: String
    public var ct: String

    public var text: String { Self.prefix + Base64URL.encode(JoinCodec.encode(self)) }

    public init(v: Int, joinId: String, iv: String, ct: String) {
        self.v = v
        self.joinId = joinId
        self.iv = iv
        self.ct = ct
    }

    public init?(text: String) {
        guard let value: JoinAccept = JoinCodec.decode(text, prefix: Self.prefix), value.v == 1
        else { return nil }
        self = value
    }
}

/// What the new device tells about itself, inside the request.
struct JoinDeviceDetails: Codable {
    var deviceId: String
    var name: String
    var platform: String
    var agreementKey: String
    var signingKey: String
}

/// What the member gives, inside the answer.
struct JoinGrant: Codable {
    var careCircleId: String
    var epoch: Int
    var key: String
    var member: String
}

enum JoinCodec {
    static func encode<T: Encodable>(_ value: T) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)) ?? Data()
    }

    static func decode<T: Decodable>(_ text: String, prefix: String) -> T? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix),
            let data = Base64URL.decode(String(trimmed.dropFirst(prefix.count)))
        else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    /// K = HKDF-SHA-256(ECDH x, salt = joinId, info = `auratrack join v1|<PIN>`).
    static func key(privateKey: Data, peerPublic: String, joinId: String, pin: String) throws
        -> SymmetricKey
    {
        guard let peer = Base64URL.decode(peerPublic), let salt = Base64URL.decode(joinId),
            let mine = try? P256.KeyAgreement.PrivateKey(rawRepresentation: privateKey),
            let theirs = try? P256.KeyAgreement.PublicKey(x963Representation: peer)
        else { throw SyncError.damaged }
        return try SyncCrypto.derive(mine, theirs, salt: salt, info: "auratrack join v1|\(pin)")
    }
}
