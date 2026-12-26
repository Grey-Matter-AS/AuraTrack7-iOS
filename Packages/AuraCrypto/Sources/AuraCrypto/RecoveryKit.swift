// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation

/// The device key wrapped under a recovery secret of 32 random bytes, shown once for the person to
/// keep (docs/spec/crypto.md#device-key-and-recovery-kit).
public struct WrappedKey: Sendable, Equatable, Codable {
    public struct KDF: Sendable, Equatable, Codable {
        public let name: String
        public let salt: String
    }

    public let version: Int
    public let kdf: KDF
    public let iv: String
    public let wrapped: String
}

public enum RecoveryKit {
    static let info = Data("auratrack device key".utf8)

    /// A new random recovery secret.
    public static func makeSecret() -> Data { randomBytes(32) }

    /// Wraps the device key: the wrapping key is HKDF-SHA-256(secret, salt, `auratrack device key`);
    /// the key is sealed with AES-256-GCM and no AAD. Salt and iv are random unless given (tests).
    public static func wrap(
        deviceKey: Data, secret: Data, salt: Data? = nil, iv: Data? = nil
    ) throws -> WrappedKey {
        let salt = salt ?? randomBytes(16)
        let wrappingKey = SymmetricKey(
            data: KeyDerivation.hkdf(secret: secret, salt: salt, info: info))
        let sealed = try Sealing.seal(deviceKey, key: wrappingKey, aad: Data(), nonce: iv)
        return WrappedKey(
            version: 1, kdf: .init(name: "HKDF", salt: Base64URL.encode(salt)), iv: sealed.iv,
            wrapped: sealed.ct)
    }

    /// The wrapping key, for the test vectors.
    static func wrappingKey(secret: Data, salt: Data) -> Data {
        KeyDerivation.hkdf(secret: secret, salt: salt, info: info)
    }

    /// Opens a wrapped key; a wrong secret or a damaged kit throws `wrongKeyOrDamaged`.
    public static func unwrap(_ wrapped: WrappedKey, secret: Data) throws -> Data {
        guard wrapped.version == 1, wrapped.kdf.name == "HKDF",
            let salt = Base64URL.decode(wrapped.kdf.salt)
        else { throw AuraCryptoError.wrongKeyOrDamaged }
        let key = SymmetricKey(data: wrappingKey(secret: secret, salt: salt))
        return try Sealing.open(
            SealedValue(iv: wrapped.iv, ct: wrapped.wrapped), key: key, aad: Data())
    }
}

/// Random bytes from the system's secure generator.
func randomBytes(_ count: Int) -> Data {
    Data((0..<count).map { _ in UInt8.random(in: .min ... .max) })
}
