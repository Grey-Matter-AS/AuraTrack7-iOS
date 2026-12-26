// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation

/// A sealed entry of the locked-start drop box (docs/spec/crypto.md#drop-box-locked-start).
public struct DropBoxRow: Sendable, Equatable, Codable {
    public let eid: String
    /// The one-time public key (uncompressed point, 65 bytes), base64url.
    public let epk: String
    public let iv: String
    public let ct: String
}

/// A locked app has no key to the records but can still seal an event to a public key; only the
/// unlocked app holds the private key.
public enum DropBox {
    static let info = Data("auratrack dropbox v1".utf8)
    public static let maxEntries = 5_000

    /// A new recipient key pair: the raw private key (kept sealed under the device key) and the
    /// public key (65 bytes, kept in the clear).
    public static func makeKeyPair() -> (privateKey: Data, publicKey: Data) {
        let key = P256.KeyAgreement.PrivateKey()
        return (key.rawRepresentation, key.publicKey.x963Representation)
    }

    /// The public key of a raw private key.
    public static func publicKey(of privateKey: Data) throws -> Data {
        try P256.KeyAgreement.PrivateKey(rawRepresentation: privateKey).publicKey.x963Representation
    }

    /// The shared secret (x coordinate) and the AES key made from it.
    static func derive(
        privateKey: P256.KeyAgreement.PrivateKey, peerPublic: P256.KeyAgreement.PublicKey,
        oneTimePublic: Data
    ) throws -> (shared: Data, aesKey: Data) {
        let secret = try privateKey.sharedSecretFromKeyAgreement(with: peerPublic)
        let shared = secret.withUnsafeBytes { Data($0) }
        let aes = KeyDerivation.hkdf(secret: shared, salt: oneTimePublic, info: info)
        return (shared, aes)
    }

    /// Seals the event text to the recipient's public key. The one-time key and iv are random
    /// unless given (tests).
    public static func seal(
        text: String, eid: String, recipientPublicKey: Data, oneTimePrivateKey: Data? = nil,
        iv: Data? = nil
    ) throws -> DropBoxRow {
        let recipient = try P256.KeyAgreement.PublicKey(x963Representation: recipientPublicKey)
        let oneTime =
            try oneTimePrivateKey.map { try P256.KeyAgreement.PrivateKey(rawRepresentation: $0) }
            ?? P256.KeyAgreement.PrivateKey()
        let epk = oneTime.publicKey.x963Representation
        let keys = try derive(privateKey: oneTime, peerPublic: recipient, oneTimePublic: epk)
        let sealed = try Sealing.seal(
            Data(text.utf8), key: SymmetricKey(data: keys.aesKey),
            aad: Data("dropbox:\(eid)".utf8), nonce: iv)
        return DropBoxRow(eid: eid, epk: Base64URL.encode(epk), iv: sealed.iv, ct: sealed.ct)
    }

    /// Opens an entry with the private key. An entry that does not open (wrong key, another id, a
    /// changed byte) throws `wrongKeyOrDamaged`; the caller keeps it apart and reports it, never
    /// drops it.
    public static func open(_ row: DropBoxRow, privateKey: Data) throws -> String {
        guard let epk = Base64URL.decode(row.epk),
            let oneTime = try? P256.KeyAgreement.PublicKey(x963Representation: epk),
            let priv = try? P256.KeyAgreement.PrivateKey(rawRepresentation: privateKey),
            let keys = try? derive(privateKey: priv, peerPublic: oneTime, oneTimePublic: epk)
        else { throw AuraCryptoError.wrongKeyOrDamaged }
        let plain = try Sealing.open(
            SealedValue(iv: row.iv, ct: row.ct), key: SymmetricKey(data: keys.aesKey),
            aad: Data("dropbox:\(row.eid)".utf8))
        guard let text = String(data: plain, encoding: .utf8) else {
            throw AuraCryptoError.wrongKeyOrDamaged
        }
        return text
    }
}
