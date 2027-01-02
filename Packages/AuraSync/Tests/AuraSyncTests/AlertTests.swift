// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import AuraVectors
import CryptoKit
import Foundation
import Testing

@testable import AuraSync

/// N17's alert format and the relay compromise cases: forged, unsigned, replayed, too old, from a
/// removed device, for another device (docs/spec/relay.md). Fake data only.
struct AlertTests {
    private func pair() async throws -> (sender: AlertKit, receiver: AlertKit) {
        let devices = try await CircleMembershipTests.careCircle(["Fake A", "Fake B"])
        try await CircleMembershipTests.meet(devices[0], devices[1])
        for device in devices {
            try await device.careCircle.updateDevice(device.careCircle.deviceId) {
                $0.pushAddress = "fake-address-\($0.name)"
                $0.pushSecret = Relay.makeSecret()
            }
        }
        try await CircleMembershipTests.meet(devices[0], devices[1])
        let sender = try #require(await AlertKit.make(careCircle: devices[0].careCircle))
        let receiver = try #require(await AlertKit.make(careCircle: devices[1].careCircle))
        return (sender, receiver)
    }

    private func content(
        _ kit: AlertKit, name: String? = "Fake Person", now: Int64 = 1_767_225_600_000
    )
        -> AlertContent
    {
        AlertContent(
            kind: .started, from: kit.deviceId, recordingId: "r1", personId: "p1", name: name,
            startMs: now, alertAtMs: now + 300_000, sentMs: now,
            place: .init(latitude: 59.91273, longitude: 10.74609, accuracy: 12.4))
    }

    @Test func anAlertOpensOnlyForItsRecipientAndIsAlwaysTheSameSize() async throws {
        let (sender, receiver) = try await pair()
        let alert = content(sender)
        let requests = try Relay.requests(for: alert, kit: sender)
        #expect(requests.count == 1)
        let item = try #require(requests.first?.items.first)
        #expect(Base64URL.decode(item.p)?.count == Alerts.payloadBytes)
        let opened = Alerts.open(payload: item.p, kit: receiver, seen: [], nowMs: alert.sent)
        let (got, from) = try opened.get()
        #expect(got.k == .started && got.n == "Fake Person" && from.deviceId == sender.deviceId)
        #expect(got.loc?.la == 5_991_273)
        // The sender cannot open what it sealed to someone else.
        #expect(
            (try? Alerts.open(payload: item.p, kit: sender, seen: [], nowMs: alert.sent).get())
                == nil)
        // A long name and a short name give payloads of the same length.
        let short = try Alerts.seal(
            content(sender, name: nil), signingKey: sender.signingPrivate,
            recipientId: receiver.deviceId, recipientKey: receiver.agreementPrivatePublic)
        #expect(short.count == item.p.count)
    }

    @Test func forgedUnsignedReplayedAndOldAlertsAreRefused() async throws {
        let (sender, receiver) = try await pair()
        let alert = content(sender)
        let good = try Alerts.seal(
            alert, signingKey: sender.signingPrivate, recipientId: receiver.deviceId,
            recipientKey: receiver.agreementPrivatePublic)
        func reason(_ payload: String, seen: Set<String> = [], now: Int64 = alert.sent) -> Alerts
            .Refusal?
        {
            if case .failure(let error) = Alerts.open(
                payload: payload, kit: receiver, seen: seen, nowMs: now)
            {
                return error.reason
            }
            return nil
        }
        #expect(reason(good) == nil)
        // Forged: signed with a key that is not the sender's.
        let forged = try Alerts.seal(
            alert, signingKey: P256.Signing.PrivateKey().rawRepresentation,
            recipientId: receiver.deviceId, recipientKey: receiver.agreementPrivatePublic)
        #expect(reason(forged) == .badSignature)
        // Unsigned: no `sig` at all.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let body = try encoder.encode(alert)
        var padded = Data([UInt8(body.count >> 8), UInt8(body.count & 0xff)]) + body
        padded += Data(repeating: 0, count: Alerts.paddedSize - padded.count)
        let unsigned = try #require(
            try SyncCrypto.seal(
                padded, to: receiver.agreementPrivatePublic, info: Alerts.info,
                aad: "alert:\(receiver.deviceId)"
            ).compact)
        #expect(reason(Base64URL.encode(unsigned)) == .badSignature)
        // Replayed and too old or too far ahead.
        #expect(reason(good, seen: [alert.id]) == .replayed)
        #expect(reason(good, now: alert.sent + Alerts.maxAgeMs + 1) == .tooOld)
        #expect(reason(good, now: alert.sent - Alerts.maxAheadMs - 1) == .tooOld)
        // A changed byte.
        var bytes = try #require(Base64URL.decode(good))
        bytes[bytes.count - 1] ^= 1
        #expect(reason(Base64URL.encode(bytes)) == .damaged)
        // An unknown sender.
        var stranger = receiver
        stranger.members.removeAll { $0.deviceId == sender.deviceId }
        if case .failure(let error) = Alerts.open(
            payload: good, kit: stranger, seen: [], nowMs: alert.sent)
        {
            #expect(error.reason == .unknownSender)
        } else {
            Issue.record("an unknown sender was accepted")
        }
        // A removed sender.
        var removed = receiver
        if let index = removed.members.firstIndex(where: { $0.deviceId == sender.deviceId }) {
            removed.members[index].removed = true
        }
        if case .failure(let error) = Alerts.open(
            payload: good, kit: removed, seen: [], nowMs: alert.sent)
        {
            #expect(error.reason == .removedSender)
        } else {
            Issue.record("a removed sender was accepted")
        }
    }

    @Test func recipientsFollowThePersonAndNeverIncludeTheSender() async throws {
        let (sender, _) = try await pair()
        #expect(sender.recipients(person: "p1").count == 1)
        var kit = sender
        kit.members = kit.members.map {
            var member = $0
            if member.deviceId != kit.deviceId { member.follows = ["p2"] }
            return member
        }
        #expect(kit.recipients(person: "p1").isEmpty)
        #expect(kit.recipients(person: "p2").count == 1)
        #expect(!kit.recipients(person: "p2").contains { $0.deviceId == kit.deviceId })
    }

    @Test func theRelayOpensTheAddressAndChecksTheProof() async throws {
        let relay = P256.KeyAgreement.PrivateKey()
        let secret = Relay.makeSecret()
        let sealed = try Relay.sealAddress(
            token: Data([1, 2, 3, 4]), production: false, bundleId: "eu.greymatter.auratrack7",
            secret: secret, critical: true, relayPublicKey: relay.publicKey.x963Representation)
        let address = try Relay.openAddress(sealed, relayPrivateKey: relay.rawRepresentation)
        #expect(address.t == "01020304" && address.e == "development" && address.c)
        #expect(address.s == secret)
        #expect(
            (try? Relay.openAddress(
                sealed, relayPrivateKey: P256.KeyAgreement.PrivateKey().rawRepresentation))
                == nil)
    }

    @Test func theRelayCases() throws {
        let file = try #require(try VectorLibrary.load(area: "relay"))
        #expect(file.cases.count == 7)
        for item in file.cases {
            guard case .object(let input) = item.input, case .object(let expected) = item.expected,
                case .string(let op) = input["op"]
            else { continue }
            switch op {
            case "proof":
                guard case .string(let secret) = input["secret"],
                    case .int(let sent) = input["sent"],
                    case .string(let p) = input["p"], case .string(let m) = expected["m"]
                else { continue }
                #expect(
                    Relay.proof(secret: secret, sent: Int64(sent), payload: p) == m, "\(item.id)")
            case "signText":
                guard case .string(let text) = expected["text"] else { continue }
                let alert = AlertContent(
                    id: "a1", kind: .started, from: "dev-a", recordingId: "r1", personId: "p1",
                    name: nil, startMs: 1_767_225_600_000, alertAtMs: 1_767_225_900_000,
                    sentMs: 1_767_225_600_500)
                #expect(alert.signedText == text, "\(item.id)")
            case "padSize":
                guard case .int(let padded) = expected["padded"] else { continue }
                #expect(Alerts.paddedSize == padded, "\(item.id)")
            case "payloadSize":
                guard case .int(let bytes) = expected["bytes"] else { continue }
                #expect(Alerts.payloadBytes == bytes, "\(item.id)")
            case "fits":
                guard case .int(let size) = input["jsonBytes"],
                    case .bool(let fits) = expected["fits"]
                else { continue }
                #expect((size + 2 <= Alerts.paddedSize) == fits, "\(item.id)")
            default:
                Issue.record("\(item.id): unknown op")
            }
        }
    }
}

extension AlertKit {
    /// This device's agreement public key, from its private key.
    var agreementPrivatePublic: Data {
        (try? P256.KeyAgreement.PrivateKey(rawRepresentation: agreementPrivate))?.publicKey
            .x963Representation ?? Data()
    }
}
