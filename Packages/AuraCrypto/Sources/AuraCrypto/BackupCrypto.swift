// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation

/// The encrypted backup file (`.atbak`), the native app's own format (docs/spec/crypto.md#backup-file).
public struct BackupFile: Sendable, Equatable, Codable {
    public struct KDF: Sendable, Equatable, Codable {
        public let name: String
        public let hash: String
        public let iterations: Int
        public let salt: String
    }

    public struct Cipher: Sendable, Equatable, Codable {
        public let name: String
        public let iv: String
    }

    public let schema: String
    public let version: Int
    public let kdf: KDF
    public let cipher: Cipher
    public let ciphertext: String
}

public enum BackupCrypto {
    public static let schema = "auratrack.encrypted-backup"
    /// The additional data of the sealed payload.
    public static let aad = Data("auratrack.backup".utf8)
    public static let defaultIterations = 600_000
    /// A file asking for more rounds than this is refused as damaged before any key is derived.
    public static let maxIterations = 2_000_000
    /// Fewer rounds than this would make a passphrase quick to guess; a file asking for fewer is
    /// refused as damaged, and nothing is sealed with fewer (2027-01-01).
    public static let minIterations = 100_000
    public static let minPassphraseLength = 8

    /// The passphrase as used: normalised (NFKC), so the same text typed on two keyboards gives the
    /// same key.
    static func normalised(_ passphrase: String) -> String {
        passphrase.precomposedStringWithCompatibilityMapping
    }

    /// What is wrong with a passphrase for a new backup, if anything: under 8 characters, or one
    /// anyone would try first (fewer than 4 different characters, a run such as `12345678` or
    /// `abcdefgh`, a keyboard row, or a common password). Nil when it will do.
    public static func passphraseProblem(_ passphrase: String) -> AuraCryptoError? {
        let text = normalised(passphrase)
        guard text.count >= minPassphraseLength else { return .passphraseTooShort }
        let lower = text.lowercased()
        if Set(lower).count < 4 { return .passphraseTooWeak }
        let scalars = lower.unicodeScalars.map(\.value)
        let steps = Set(zip(scalars, scalars.dropFirst()).map { Int($1) - Int($0) })
        if steps.count == 1, let step = steps.first, abs(step) <= 1 { return .passphraseTooWeak }
        let runs = [
            "0123456789", "9876543210", "qwertyuiop", "asdfghjkl", "zxcvbnm", "azertyuiop",
            "qwertzuiop", "abcdefghijklmnopqrstuvwxyz",
        ]
        if runs.contains(where: { $0.contains(lower) }) { return .passphraseTooWeak }
        let common = [
            "password", "passw0rd", "password1", "iloveyou", "sunshine", "princess", "football",
            "baseball", "whatever", "trustno1", "superman", "letmein1", "welcome1", "passord1",
            "auratrack", "auratrack7", "epilepsy", "epilepsi", "passwort", "motdepasse",
            "contraseña", "salasana",
        ]
        if common.contains(lower) { return .passphraseTooWeak }
        return nil
    }

    /// The key for a passphrase, salt and rounds (32 bytes).
    static func key(passphrase: String, salt: Data, iterations: Int) throws -> Data {
        try KeyDerivation.pbkdf2(
            passphrase: normalised(passphrase), salt: salt, iterations: iterations)
    }

    /// Seals the payload text under a passphrase of at least 8 characters. Salt and iv are random
    /// unless given (tests).
    public static func seal(
        payload: String, passphrase: String, iterations: Int = defaultIterations,
        salt: Data? = nil, iv: Data? = nil
    ) throws -> BackupFile {
        if let problem = passphraseProblem(passphrase) { throw problem }
        guard (minIterations...maxIterations).contains(iterations) else {
            throw AuraCryptoError.wrongKeyOrDamaged
        }
        let salt = salt ?? randomBytes(16)
        let key = SymmetricKey(
            data: try Self.key(passphrase: passphrase, salt: salt, iterations: iterations))
        let sealed = try Sealing.seal(Data(payload.utf8), key: key, aad: aad, nonce: iv)
        return BackupFile(
            schema: schema, version: 1,
            kdf: .init(
                name: "PBKDF2", hash: "SHA-256", iterations: iterations,
                salt: Base64URL.encode(salt)),
            cipher: .init(name: "AES-GCM", iv: sealed.iv), ciphertext: sealed.ct)
    }

    /// Opens a backup. A wrong passphrase, a damaged file and a file asking for too many rounds all
    /// give the same `wrongKeyOrDamaged`.
    public static func open(_ file: BackupFile, passphrase: String) throws -> String {
        guard file.schema == schema, file.version == 1, file.kdf.name == "PBKDF2",
            file.kdf.hash == "SHA-256", file.cipher.name == "AES-GCM",
            (minIterations...maxIterations).contains(file.kdf.iterations),
            let salt = Base64URL.decode(file.kdf.salt)
        else { throw AuraCryptoError.wrongKeyOrDamaged }
        let key = SymmetricKey(
            data: try Self.key(passphrase: passphrase, salt: salt, iterations: file.kdf.iterations))
        let plain = try Sealing.open(
            SealedValue(iv: file.cipher.iv, ct: file.ciphertext), key: key, aad: aad)
        guard let text = String(data: plain, encoding: .utf8) else {
            throw AuraCryptoError.wrongKeyOrDamaged
        }
        return text
    }
}
