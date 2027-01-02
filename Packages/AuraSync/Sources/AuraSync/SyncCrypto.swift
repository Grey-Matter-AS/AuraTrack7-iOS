// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import CryptoKit
import Foundation

public enum SyncError: Error, Sendable, Equatable {
    /// Something did not open, did not check, or is not what it says.
    case damaged
    case notInCareCircle
    case alreadyInCareCircle
    case inviteVoid
    case wrongPIN
    case removed
    case unknownDevice
    case updateNeeded
    /// The two devices hold data of different versions (D-34): nothing is exchanged, and relay
    /// alerts between them stop until the older one is updated.
    case dataVersionDiffers(peerIsNewer: Bool)
    case channelClosed
    case protocolError(String)
    /// The Care Circle's rules don't allow this change from this device (D-33, N16c).
    case notAllowed
}

/// One sealed box to one device's public key (docs/spec/sync.md rule 9, relay.md rule 7): a
/// one-time P-256 key, ECDH (x coordinate), HKDF-SHA-256 with the one-time public key as salt,
/// AES-256-GCM.
public struct SealedToDevice: Sendable, Equatable, Codable {
    public let epk: String
    public let iv: String
    public let ct: String

    public init(epk: String, iv: String, ct: String) {
        self.epk = epk
        self.iv = iv
        self.ct = ct
    }

    /// `epk | iv | ct+tag`, the compact form of the alerts and addresses.
    public var compact: Data? {
        guard let e = Base64URL.decode(epk), let i = Base64URL.decode(iv),
            let c = Base64URL.decode(ct)
        else { return nil }
        return e + i + c
    }

    public init?(compact: Data) {
        guard compact.count > 65 + 12 + 16 else { return nil }
        let bytes = Data(compact)
        self.init(
            epk: Base64URL.encode(bytes.prefix(65)),
            iv: Base64URL.encode(bytes.dropFirst(65).prefix(12)),
            ct: Base64URL.encode(bytes.dropFirst(77)))
    }
}

public enum SyncCrypto {
    /// Seals bytes to a P-256 key-agreement public key (raw x9.63, 65 bytes).
    public static func seal(
        _ plain: Data, to publicKey: Data, info: String, aad: String
    ) throws -> SealedToDevice {
        let recipient = try P256.KeyAgreement.PublicKey(x963Representation: publicKey)
        let oneTime = P256.KeyAgreement.PrivateKey()
        let epk = oneTime.publicKey.x963Representation
        let key = try derive(oneTime, recipient, salt: epk, info: info)
        let sealed = try Sealing.seal(plain, key: key, aad: Data(aad.utf8))
        return SealedToDevice(epk: Base64URL.encode(epk), iv: sealed.iv, ct: sealed.ct)
    }

    /// Opens a box sealed to this private key. Anything wrong throws `damaged`.
    public static func open(
        _ box: SealedToDevice, privateKey: Data, info: String, aad: String
    ) throws -> Data {
        guard let epk = Base64URL.decode(box.epk),
            let oneTime = try? P256.KeyAgreement.PublicKey(x963Representation: epk),
            let mine = try? P256.KeyAgreement.PrivateKey(rawRepresentation: privateKey),
            let key = try? derive(mine, oneTime, salt: epk, info: info),
            let plain = try? Sealing.open(
                SealedValue(iv: box.iv, ct: box.ct), key: key, aad: Data(aad.utf8))
        else { throw SyncError.damaged }
        return plain
    }

    static func derive(
        _ privateKey: P256.KeyAgreement.PrivateKey, _ publicKey: P256.KeyAgreement.PublicKey,
        salt: Data, info: String
    ) throws -> SymmetricKey {
        let shared = try privateKey.sharedSecretFromKeyAgreement(with: publicKey)
            .withUnsafeBytes { Data($0) }
        return SymmetricKey(
            data: KeyDerivation.hkdf(secret: shared, salt: salt, info: Data(info.utf8)))
    }

    /// HKDF-SHA-256 to a symmetric key.
    public static func hkdf(_ secret: Data, salt: Data = Data(), info: String) -> SymmetricKey {
        SymmetricKey(data: KeyDerivation.hkdf(secret: secret, salt: salt, info: Data(info.utf8)))
    }

    /// The Bonjour TXT value that lets a Care Circle's devices find each other without revealing
    /// or linking them (sync.md rule 12): a fresh 8-byte nonce for each search, then the first 8
    /// bytes of HMAC-SHA-256(Care Circle key, `auratrack bonjour v2` | nonce), both hex. A fixed
    /// value (v1) let anyone on the same Wi-Fi recognise the same family's devices over time.
    public static func bonjourTag(careCircleKey: Data, nonce: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data("auratrack bonjour v2".utf8) + nonce, using: SymmetricKey(data: careCircleKey)
        )
        return nonce.hex + Data(mac).prefix(8).hex
    }

    /// Whether a TXT value was made with this Care Circle key.
    public static func isBonjourTag(_ tag: String, careCircleKey: Data) -> Bool {
        guard tag.count == 32, let nonce = Data(hex: String(tag.prefix(16))) else { return false }
        return bonjourTag(careCircleKey: careCircleKey, nonce: nonce) == tag
    }

    /// The TLS pre-shared key of an epoch (sync.md rule 12).
    public static func psk(careCircleKey: Data) -> Data {
        hkdf(careCircleKey, info: "auratrack sync psk v1").withUnsafeBytes { Data($0) }
    }

    /// The session key from the Care Circle key and both nonces, in byte order (rule 13).
    public static func sessionKey(careCircleKey: Data, nonces: (Data, Data)) -> SymmetricKey {
        let (a, b) = nonces
        let salt = a.lexicographicallyPrecedes(b) ? a + b : b + a
        return hkdf(careCircleKey, salt: salt, info: "auratrack sync session v1")
    }

    public static func sign(_ message: Data, privateKey: Data) throws -> Data {
        let key = try P256.Signing.PrivateKey(rawRepresentation: privateKey)
        return try key.signature(for: SHA256.hash(data: message)).rawRepresentation
    }

    public static func verify(_ signature: Data, message: Data, publicKey: Data) -> Bool {
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey),
            let sig = try? P256.Signing.ECDSASignature(rawRepresentation: signature)
        else { return false }
        return key.isValidSignature(sig, for: SHA256.hash(data: message))
    }

    public static func random(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        var generator = SystemRandomNumberGenerator()
        for index in bytes.indices {
            bytes[index] = UInt8.random(in: .min ... .max, using: &generator)
        }
        return Data(bytes)
    }
}

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }

    init?(hex: String) {
        guard hex.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            bytes.append(byte)
            index = next
        }
        self.init(bytes)
    }
}
