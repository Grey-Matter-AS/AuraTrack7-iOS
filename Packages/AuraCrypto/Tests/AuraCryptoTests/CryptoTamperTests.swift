// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CryptoKit
import Foundation
import Testing

@testable import AuraCrypto

/// Failure paths of the sealed formats (the 2027-01-01 test round): every change to a sealed
/// value or a backup gives the one error and never partial data; unreasonable files are refused
/// before a key is derived. Fake data only.
struct CryptoTamperTests {
    private let passphrase = "fake correct horse"

    private func backup() throws -> BackupFile {
        try BackupCrypto.seal(
            payload: "{\"fake\":true}", passphrase: passphrase,
            iterations: BackupCrypto.minIterations)
    }

    @Test func aBackupOpensWithItsPassphrase() throws {
        #expect(try BackupCrypto.open(backup(), passphrase: passphrase) == "{\"fake\":true}")
    }

    @Test(arguments: [
        0, -1, 1, 1000, BackupCrypto.minIterations - 1, BackupCrypto.maxIterations + 1, Int.max,
    ])
    func unreasonableRoundsAreRefusedBeforeAnyKeyIsDerived(iterations: Int) throws {
        let good = try backup()
        let bad = BackupFile(
            schema: good.schema, version: good.version,
            kdf: .init(
                name: good.kdf.name, hash: good.kdf.hash, iterations: iterations,
                salt: good.kdf.salt),
            cipher: good.cipher, ciphertext: good.ciphertext)
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try BackupCrypto.open(bad, passphrase: passphrase)
        }
    }

    @Test func everyFieldOfABackupIsChecked() throws {
        let good = try backup()
        let changed: [BackupFile] = [
            BackupFile(
                schema: "other", version: 1, kdf: good.kdf, cipher: good.cipher,
                ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 2, kdf: good.kdf, cipher: good.cipher,
                ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 1,
                kdf: .init(
                    name: "scrypt", hash: "SHA-256", iterations: BackupCrypto.minIterations,
                    salt: good.kdf.salt),
                cipher: good.cipher, ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 1,
                kdf: .init(
                    name: "PBKDF2", hash: "SHA-1", iterations: BackupCrypto.minIterations,
                    salt: good.kdf.salt),
                cipher: good.cipher, ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 1, kdf: good.kdf,
                cipher: .init(name: "AES-CBC", iv: good.cipher.iv), ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 1,
                kdf: .init(
                    name: "PBKDF2", hash: "SHA-256", iterations: BackupCrypto.minIterations,
                    salt: "+/=="),
                cipher: good.cipher, ciphertext: good.ciphertext),
        ]
        for file in changed {
            #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
                try BackupCrypto.open(file, passphrase: passphrase)
            }
        }
    }

    @Test func aChangedSaltIvOrByteGivesTheSameError() throws {
        let good = try backup()
        var ct = try #require(Base64URL.decode(good.ciphertext))
        ct[0] ^= 1
        var iv = try #require(Base64URL.decode(good.cipher.iv))
        iv[0] ^= 1
        let files = [
            BackupFile(
                schema: good.schema, version: 1, kdf: good.kdf, cipher: good.cipher,
                ciphertext: Base64URL.encode(ct)),
            BackupFile(
                schema: good.schema, version: 1, kdf: good.kdf,
                cipher: .init(name: "AES-GCM", iv: Base64URL.encode(iv)),
                ciphertext: good.ciphertext),
            BackupFile(
                schema: good.schema, version: 1,
                kdf: .init(
                    name: "PBKDF2", hash: "SHA-256", iterations: BackupCrypto.minIterations,
                    salt: Base64URL.encode(Data(repeating: 7, count: 16))),
                cipher: good.cipher, ciphertext: good.ciphertext),
        ]
        for file in files {
            #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
                try BackupCrypto.open(file, passphrase: passphrase)
            }
        }
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try BackupCrypto.open(good, passphrase: "fake wrong horse")
        }
    }

    @Test func aPassphraseTypedOnAnotherKeyboardGivesTheSameKey() throws {
        // "é" precomposed and as e + combining accent are the same after NFKC.
        let file = try BackupCrypto.seal(
            payload: "x", passphrase: "caf\u{E9} fake pass",
            iterations: BackupCrypto.minIterations)
        #expect(try BackupCrypto.open(file, passphrase: "cafe\u{301} fake pass") == "x")
    }

    @Test func aShortPassphraseIsRefusedAfterNormalising() {
        #expect(throws: AuraCryptoError.passphraseTooShort) {
            try BackupCrypto.seal(payload: "x", passphrase: "1234567")
        }
        #expect(throws: AuraCryptoError.passphraseTooShort) {
            try BackupCrypto.seal(payload: "x", passphrase: "")
        }
    }

    @Test func twoSealsOfTheSameTextNeverShareANonce() throws {
        let key = SymmetricKey(size: .bits256)
        var nonces = Set<String>()
        for _ in 0..<200 {
            nonces.insert(try Sealing.seal(Data("x".utf8), key: key, aad: Data()).iv)
        }
        #expect(nonces.count == 200)
    }

    @Test func aSealedRecordMovedToAnotherIdDoesNotOpen() throws {
        let key = SymmetricKey(size: .bits256)
        let sealed = try Sealing.seal(
            Data("fake".utf8), key: key, aad: Sealing.aad(type: "seizure", id: "a"))
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try Sealing.open(sealed, key: key, aad: Sealing.aad(type: "seizure", id: "b"))
        }
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try Sealing.open(sealed, key: key, aad: Sealing.aad(type: "patient", id: "a"))
        }
    }

    @Test func aTooShortSealedValueIsRefusedNotCrashed() {
        let key = SymmetricKey(size: .bits256)
        for ct in ["", "AA", Base64URL.encode(Data(count: 15))] {
            #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
                try Sealing.open(
                    SealedValue(iv: Base64URL.encode(Data(count: 12)), ct: ct), key: key,
                    aad: Data())
            }
        }
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try Sealing.open(SealedValue(iv: "", ct: "AAAA"), key: key, aad: Data())
        }
    }

    @Test func base64URLRefusesStandardBase64AndRoundTrips() {
        #expect(Base64URL.decode("ab+c") == nil)
        #expect(Base64URL.decode("ab/c") == nil)
        #expect(Base64URL.decode("abc=") == nil)
        #expect(Base64URL.decode("!!!!") == nil)
        for count in 0..<40 {
            let data = Data((0..<count).map { UInt8(($0 * 37 + 11) % 256) })
            #expect(Base64URL.decode(Base64URL.encode(data)) == data)
        }
    }

    @Test func aDropBoxEntryMovedToAnotherIdDoesNotOpen() throws {
        let pair = DropBox.makeKeyPair()
        let row = try DropBox.seal(text: "fake", eid: "e1", recipientPublicKey: pair.publicKey)
        let moved = DropBoxRow(eid: "e2", epk: row.epk, iv: row.iv, ct: row.ct)
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try DropBox.open(moved, privateKey: pair.privateKey)
        }
        let other = DropBox.makeKeyPair()
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try DropBox.open(row, privateKey: other.privateKey)
        }
        #expect(try DropBox.open(row, privateKey: pair.privateKey) == "fake")
    }

    @Test func aRecoveryKitOpensOnlyWithItsSecret() throws {
        let deviceKey = Data((0..<32).map { UInt8($0) })
        let secret = RecoveryKit.makeSecret()
        let wrapped = try RecoveryKit.wrap(deviceKey: deviceKey, secret: secret)
        #expect(try RecoveryKit.unwrap(wrapped, secret: secret) == deviceKey)
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try RecoveryKit.unwrap(wrapped, secret: RecoveryKit.makeSecret())
        }
    }

    @Test func aBackupIsNeverSealedWithTooFewRounds() {
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try BackupCrypto.seal(payload: "x", passphrase: passphrase, iterations: 1000)
        }
    }

    @Test(arguments: [
        "aaaaaaaa", "abababab", "12121212", "12345678", "87654321", "abcdefgh", "ABCDEFGH",
        "qwertyui", "asdfghjk", "password", "PASSWORD", "auratrack7", "epilepsy", "iloveyou",
    ])
    func aPassphraseAnyoneWouldTryFirstIsRefused(text: String) {
        #expect(BackupCrypto.passphraseProblem(text) == .passphraseTooWeak)
        #expect(throws: AuraCryptoError.passphraseTooWeak) {
            try BackupCrypto.seal(payload: "x", passphrase: text)
        }
    }

    @Test(arguments: ["fake correct horse", "Tromsø i mørketida", "blue-kettle-42", "7 mai 2019!"])
    func anOrdinaryPassphraseIsTaken(text: String) {
        #expect(BackupCrypto.passphraseProblem(text) == nil)
    }
}
