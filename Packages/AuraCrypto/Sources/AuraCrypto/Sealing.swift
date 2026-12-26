// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation

/// A sealed value in its stored form: `iv` (12 bytes) and `ct`, the encrypted bytes followed by the
/// 16-byte tag, both as base64url text (docs/spec/crypto.md#primitives).
public struct SealedValue: Sendable, Equatable, Codable {
    public let iv: String
    public let ct: String

    public init(iv: String, ct: String) {
        self.iv = iv
        self.ct = ct
    }
}

/// AES-256-GCM sealing with additional authenticated data (AAD) that ties a ciphertext to its place.
public enum Sealing {
    public static let tagLength = 16

    /// The AAD of a stored record: `<type>:<recordId>`.
    public static func aad(type: String, id: String) -> Data { Data("\(type):\(id)".utf8) }

    /// Seals bytes. A random nonce is made unless `nonce` is given; passing one is for the test
    /// vectors only (a nonce must never be reused with a key).
    public static func seal(
        _ plaintext: Data, key: SymmetricKey, aad: Data, nonce: Data? = nil
    ) throws -> SealedValue {
        let box = try AES.GCM.seal(
            plaintext, using: key,
            nonce: nonce.map { try AES.GCM.Nonce(data: $0) } ?? AES.GCM.Nonce(),
            authenticating: aad)
        return SealedValue(
            iv: Base64URL.encode(Data(box.nonce)),
            ct: Base64URL.encode(box.ciphertext + box.tag))
    }

    /// Opens a sealed value. A wrong key, wrong AAD or any changed byte throws
    /// `wrongKeyOrDamaged`; the caller never gets partial data.
    public static func open(_ sealed: SealedValue, key: SymmetricKey, aad: Data) throws -> Data {
        guard let iv = Base64URL.decode(sealed.iv), let joined = Base64URL.decode(sealed.ct),
            joined.count >= tagLength
        else { throw AuraCryptoError.wrongKeyOrDamaged }
        return try open(
            iv: iv, ciphertext: joined.dropLast(tagLength), tag: joined.suffix(tagLength), key: key,
            aad: aad)
    }

    /// The raw form, ciphertext and tag apart (the NIST vectors).
    public static func open(
        iv: Data, ciphertext: Data, tag: Data, key: SymmetricKey, aad: Data
    ) throws -> Data {
        do {
            let box = try AES.GCM.SealedBox(
                nonce: AES.GCM.Nonce(data: iv), ciphertext: ciphertext, tag: tag)
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw AuraCryptoError.wrongKeyOrDamaged
        }
    }

    /// The raw sealing, ciphertext and tag apart.
    public static func sealRaw(
        _ plaintext: Data, key: SymmetricKey, iv: Data, aad: Data
    ) throws -> (ciphertext: Data, tag: Data) {
        let box = try AES.GCM.seal(
            plaintext, using: key, nonce: AES.GCM.Nonce(data: iv), authenticating: aad)
        return (box.ciphertext, box.tag)
    }
}
