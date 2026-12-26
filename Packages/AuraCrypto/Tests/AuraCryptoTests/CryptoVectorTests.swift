// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraVectors
import CryptoKit
import Foundation
import Testing

@testable import AuraCrypto

private func hex(_ text: String?) -> Data {
    let text = text ?? ""
    var data = Data()
    var index = text.startIndex
    while index < text.endIndex {
        let next = text.index(index, offsetBy: 2)
        data.append(UInt8(text[index..<next], radix: 16) ?? 0)
        index = next
    }
    return data
}

private func hexString(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }

private func cases(_ area: String) -> [VectorCase] {
    (try? VectorLibrary.load(area: area))?.cases ?? []
}

private func decode<T: Decodable>(_ type: T.Type, _ json: JSONValue?) throws -> T {
    try JSONDecoder().decode(type, from: JSONEncoder().encode(json))
}

/// crypto-primitives.json: the published test vectors (NIST, RFC) for each primitive.
struct CryptoPrimitiveVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("crypto-primitives").count == 8) }

    @Test(arguments: cases("crypto-primitives"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        switch i["op"]?.stringValue {
        case "gcmSeal":
            let result = try Sealing.sealRaw(
                hex(i["plaintextHex"]?.stringValue),
                key: SymmetricKey(data: hex(i["keyHex"]?.stringValue)),
                iv: hex(i["ivHex"]?.stringValue), aad: hex(i["aadHex"]?.stringValue))
            #expect(hexString(result.ciphertext) == e["ciphertextHex"]?.stringValue, "\(id)")
            #expect(hexString(result.tag) == e["tagHex"]?.stringValue, "\(id)")
        case "gcmOpen":
            let opened = try? Sealing.open(
                iv: hex(i["ivHex"]?.stringValue), ciphertext: hex(i["ciphertextHex"]?.stringValue),
                tag: hex(i["tagHex"]?.stringValue),
                key: SymmetricKey(data: hex(i["keyHex"]?.stringValue)),
                aad: hex(i["aadHex"]?.stringValue))
            #expect((opened != nil) == e["opens"]?.boolValue, "\(id)")
            if let opened { #expect(hexString(opened) == e["plaintextHex"]?.stringValue, "\(id)") }
        case "pbkdf2":
            let key = try KeyDerivation.pbkdf2(
                passphrase: i["passphrase"]?.stringValue ?? "",
                salt: hex(i["saltHex"]?.stringValue),
                iterations: i["iterations"]?.intValue ?? 0, length: i["lengthBytes"]?.intValue ?? 32
            )
            #expect(hexString(key) == e["keyHex"]?.stringValue, "\(id)")
        case "hkdf":
            let okm = KeyDerivation.hkdf(
                secret: hex(i["ikmHex"]?.stringValue), salt: hex(i["saltHex"]?.stringValue),
                info: hex(i["infoHex"]?.stringValue), length: i["lengthBytes"]?.intValue ?? 32)
            #expect(hexString(okm) == e["okmHex"]?.stringValue, "\(id)")
        default:
            let priv = try P256.KeyAgreement.PrivateKey(
                rawRepresentation: hex(i["privateKeyHex"]?.stringValue))
            let peer = try P256.KeyAgreement.PublicKey(
                x963Representation: hex(i["peerPublicKeyHex"]?.stringValue))
            let shared = try priv.sharedSecretFromKeyAgreement(with: peer).withUnsafeBytes {
                Data($0)
            }
            #expect(hexString(shared) == e["sharedSecretHex"]?.stringValue, "\(id)")
        }
    }
}

/// crypto-wrap.json: the recovery kit.
struct CryptoWrapVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("crypto-wrap").count == 3) }

    @Test(arguments: cases("crypto-wrap"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let secret = hex(i["secretHex"]?.stringValue)
        if i["op"]?.stringValue == "wrapWithSecret" {
            let salt = hex(i["saltHex"]?.stringValue)
            let wrapped = try RecoveryKit.wrap(
                deviceKey: hex(i["deviceKeyHex"]?.stringValue), secret: secret, salt: salt,
                iv: hex(i["ivHex"]?.stringValue))
            #expect(
                hexString(RecoveryKit.wrappingKey(secret: secret, salt: salt))
                    == e["wrappingKeyHex"]?.stringValue)
            #expect(wrapped == (try decode(WrappedKey.self, e["wrapped"])), "\(item.id)")
        } else {
            let kit = try decode(WrappedKey.self, i["wrapped"])
            let key = try? RecoveryKit.unwrap(kit, secret: secret)
            #expect((key != nil) == e["opens"]?.boolValue, "\(item.id)")
            if let key { #expect(hexString(key) == e["deviceKeyHex"]?.stringValue) }
        }
    }
}

/// crypto-backup.json: the encrypted backup file.
struct CryptoBackupVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("crypto-backup").count == 6) }

    @Test(arguments: cases("crypto-backup"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        switch i["op"]?.stringValue {
        case "backupSeal":
            let passphrase = i["passphrase"]?.stringValue ?? ""
            let salt = hex(i["saltHex"]?.stringValue)
            do {
                let file = try BackupCrypto.seal(
                    payload: i["payloadText"]?.stringValue ?? "", passphrase: passphrase,
                    iterations: i["iterations"]?.intValue ?? 0, salt: salt,
                    iv: hex(i["ivHex"]?.stringValue))
                #expect(e["error"] == nil, "\(id)")
                #expect(file == (try decode(BackupFile.self, e["file"])), "\(id)")
                let key = try BackupCrypto.key(
                    passphrase: passphrase, salt: salt, iterations: i["iterations"]?.intValue ?? 0)
                #expect(hexString(key) == e["derivedKeyHex"]?.stringValue, "\(id)")
            } catch AuraCryptoError.passphraseTooShort {
                #expect(e["error"]?.stringValue == "passphraseTooShort", "\(id)")
            }
        case "backupSealTwice":
            func sealed(_ key: String) throws -> String {
                try BackupCrypto.seal(
                    payload: i["payloadText"]?.stringValue ?? "",
                    passphrase: i[key]?.stringValue ?? "",
                    iterations: i["iterations"]?.intValue ?? 0,
                    salt: hex(i["saltHex"]?.stringValue),
                    iv: hex(i["ivHex"]?.stringValue)
                ).ciphertext
            }
            let a = try sealed("passphraseA")
            #expect(a == e["ciphertextBase64Url"]?.stringValue, "\(id)")
            #expect((a == (try sealed("passphraseB"))) == e["same"]?.boolValue, "\(id)")
        default:
            let file = try decode(BackupFile.self, i["file"])
            let text = try? BackupCrypto.open(file, passphrase: i["passphrase"]?.stringValue ?? "")
            #expect((text != nil) == e["opens"]?.boolValue, "\(id)")
            #expect(text == e["payloadText"]?.stringValue, "\(id)")
        }
    }
}

/// crypto-dropbox.json: the locked-start drop box.
struct CryptoDropBoxVectorTests {
    @Test func theFileHasItsCases() { #expect(cases("crypto-dropbox").count == 3) }

    @Test(arguments: cases("crypto-dropbox"))
    func vector(_ item: VectorCase) throws {
        let i = item.input
        let e = item.expected
        let id = item.id
        if i["op"]?.stringValue == "dropboxSeal" {
            let recipient = hex(i["recipientPublicKeyHex"]?.stringValue)
            let sender = hex(i["senderPrivateKeyHex"]?.stringValue)
            let row = try DropBox.seal(
                text: i["postedText"]?.stringValue ?? "", eid: i["eid"]?.stringValue ?? "",
                recipientPublicKey: recipient, oneTimePrivateKey: sender,
                iv: hex(i["ivHex"]?.stringValue))
            #expect(row == (try decode(DropBoxRow.self, e["row"])), "\(id)")
            let priv = try P256.KeyAgreement.PrivateKey(rawRepresentation: sender)
            let keys = try DropBox.derive(
                privateKey: priv,
                peerPublic: P256.KeyAgreement.PublicKey(x963Representation: recipient),
                oneTimePublic: priv.publicKey.x963Representation)
            #expect(hexString(keys.shared) == e["sharedSecretHex"]?.stringValue, "\(id)")
            #expect(hexString(keys.aesKey) == e["aesKeyHex"]?.stringValue, "\(id)")
        } else {
            let row = try decode(DropBoxRow.self, i["row"])
            let text = try? DropBox.open(
                row, privateKey: hex(i["recipientPrivateKeyHex"]?.stringValue))
            #expect((text != nil) == e["opens"]?.boolValue, "\(id)")
            #expect(text == e["postedText"]?.stringValue, "\(id)")
        }
    }
}

/// Behaviour the vectors do not fix: random sealing round-trips and never repeats a nonce.
struct CryptoRoundTripTests {
    @Test func sealedRecordsOpenOnlyInTheirOwnPlace() throws {
        let key = SymmetricKey(size: .bits256)
        let aad = Sealing.aad(type: "seizure", id: "a")
        let sealed = try Sealing.seal(Data("fake data".utf8), key: key, aad: aad)
        #expect(try Sealing.open(sealed, key: key, aad: aad) == Data("fake data".utf8))
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try Sealing.open(sealed, key: key, aad: Sealing.aad(type: "seizure", id: "b"))
        }
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try Sealing.open(sealed, key: SymmetricKey(size: .bits256), aad: aad)
        }
        let again = try Sealing.seal(Data("fake data".utf8), key: key, aad: aad)
        #expect(again.iv != sealed.iv)
    }

    @Test func aRecoveryKitRestoresTheKey() throws {
        let deviceKey = randomBytes(32)
        let secret = RecoveryKit.makeSecret()
        let kit = try RecoveryKit.wrap(deviceKey: deviceKey, secret: secret)
        #expect(try RecoveryKit.unwrap(kit, secret: secret) == deviceKey)
    }

    @Test func aDropBoxEntryRoundTripsAndStaysSealedToItsId() throws {
        let pair = DropBox.makeKeyPair()
        let row = try DropBox.seal(
            text: "fake event", eid: "e1", recipientPublicKey: pair.publicKey)
        #expect(try DropBox.open(row, privateKey: pair.privateKey) == "fake event")
        let moved = DropBoxRow(eid: "e2", epk: row.epk, iv: row.iv, ct: row.ct)
        #expect(throws: AuraCryptoError.wrongKeyOrDamaged) {
            try DropBox.open(moved, privateKey: pair.privateKey)
        }
    }

    @Test func base64URLRefusesOtherAlphabets() {
        #expect(Base64URL.decode("a+b/") == nil)
        #expect(Base64URL.decode(Base64URL.encode(Data([251, 255]))) == Data([251, 255]))
    }
}
