// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CommonCrypto
import CryptoKit
import Foundation

/// Passphrase and secret to key (docs/spec/crypto.md#primitives).
public enum KeyDerivation {
    /// PBKDF2-HMAC-SHA-256 over the passphrase's UTF-8 bytes.
    public static func pbkdf2(
        passphrase: String, salt: Data, iterations: Int, length: Int = 32
    ) throws -> Data {
        guard iterations > 0, length > 0 else { throw AuraCryptoError.wrongKeyOrDamaged }
        let password = Array(passphrase.utf8)
        var derived = Data(count: length)
        let status = derived.withUnsafeMutableBytes { out in
            salt.withUnsafeBytes { saltBytes in
                password.withUnsafeBufferPointer { pw in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        UnsafeRawPointer(pw.baseAddress)?.assumingMemoryBound(to: Int8.self),
                        password.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations),
                        out.bindMemory(to: UInt8.self).baseAddress, length)
                }
            }
        }
        guard status == kCCSuccess else { throw AuraCryptoError.wrongKeyOrDamaged }
        return derived
    }

    /// HKDF-SHA-256.
    public static func hkdf(secret: Data, salt: Data, info: Data, length: Int = 32) -> Data {
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: secret), salt: salt, info: info,
            outputByteCount: length)
        return key.withUnsafeBytes { Data($0) }
    }
}
