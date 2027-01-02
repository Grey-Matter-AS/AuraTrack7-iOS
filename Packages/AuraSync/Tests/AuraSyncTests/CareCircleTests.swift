// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import AuraVectors
import Foundation
import Testing

@testable import AuraSync

/// N16c S2: the Care Circle's rules (care-circle.md rules 3, 6–16): the `care-circle.json` cases
/// (`proposed`), signatures, the numbered chains and the pins. Fake people and devices only.
struct CareCircleTests {
    static let now: Int64 = 1_780_000_000_000

    // MARK: The vector cases

    private func string(_ value: JSONValue?) -> String? {
        if case .string(let text) = value { return text }
        return nil
    }

    private func strings(_ value: JSONValue?) -> [String] {
        guard case .array(let items) = value else { return [] }
        return items.compactMap(string)
    }

    private func bool(_ value: JSONValue?) -> Bool {
        if case .bool(let flag) = value { return flag }
        return false
    }

    private func int(_ value: JSONValue?) -> Int {
        if case .int(let number) = value { return Int(number) }
        return 0
    }

    private func state(_ value: JSONValue?, patient: String = "kim") -> CareState? {
        guard case .object(let o) = value else { return nil }
        return CareState(
            patientId: patient, seq: int(o["seq"]), canConsent: bool(o["canConsent"]),
            caregivers: strings(o["caregivers"]), undoable: bool(o["undoable"]),
            sharesReports: bool(o["sharesReports"]), confirmed: bool(o["confirmed"]),
            inPerson: bool(o["inPerson"]), signedBy: string(o["signedBy"]) ?? "",
            signedAtMs: Int64(int(o["signedAt"])))
    }

    @Test func everyCasePasses() throws {
        let all = try #require(try VectorLibrary.load(area: "care-circle")).cases
        #expect(all.count == 29)
        for item in all {
            guard case .object(let input) = item.input, case .object(let expected) = item.expected
            else {
                Issue.record("\(item.id): shape")
                continue
            }
            switch string(input["op"]) {
            case "allows":
                let new = try #require(state(input["new"]), "\(item.id)")
                let allowed = CareRules.allows(
                    new, after: state(input["old"]), signer: Set(strings(input["signer"])),
                    cosigner: Set(strings(input["cosigner"])),
                    patientHasDevice: bool(input["patientHasDevice"]))
                #expect(allowed == bool(expected["allowed"]), "\(item.id) \(item.title)")
            case "careMessage":
                let made = try #require(
                    state(input["state"], patient: string(input["patientId"]) ?? ""))
                #expect(
                    String(decoding: made.message, as: UTF8.self) == string(expected["text"]),
                    "\(item.id)")
            case "devicesMessage":
                let made = PersonDevices(
                    personId: string(input["personId"]) ?? "", seq: int(input["seq"]),
                    devices: strings(input["devices"]), emergency: strings(input["emergency"]),
                    signedBy: string(input["signedBy"]) ?? "",
                    signedAtMs: Int64(int(input["signedAt"])))
                #expect(
                    String(decoding: made.message, as: UTF8.self) == string(expected["text"]),
                    "\(item.id)")
            default:
                Issue.record("\(item.id): unknown op")
            }
        }
    }

    // MARK: Signatures, chains, pins

    typealias Fake = SharingFake

    func policy(_ devices: [Fake], _ records: [VersionedRecord], pins: CarePins = CarePins())
        -> SharingPolicy
    {
        SharingPolicy(records: devices.map(\.record) + records, pins: pins, nowMs: Self.now)
    }

    func uses(_ person: String, _ devices: [Fake], seq: Int = 1, by signer: Fake) throws
        -> VersionedRecord
    {
        let state = try PersonDevices(personId: person, seq: seq, devices: devices.map(\.id))
            .signed(by: signer.id, signingPrivate: signer.identity.signingPrivate, nowMs: Self.now)
        return Fake.record(CareTypes.personDevices, state.recordId, state.fields)
    }

    func care(_ state: CareState, by signer: Fake, at: Int64 = now) throws -> VersionedRecord {
        let signed = try state.signed(
            by: signer.id, signingPrivate: signer.identity.signingPrivate, nowMs: at)
        return Fake.record(CareTypes.careState, signed.recordId, signed.fields)
    }

    @Test func aChainIsFollowedInOrderEvenWhenSeenAllAtOnce() throws {
        let mum = Fake(id: "mum"), dad = Fake(id: "dad")
        let records = [
            try uses("mumP", [mum], by: mum), try uses("dadP", [dad], by: mum),
            try care(
                CareState(patientId: "c", seq: 1, canConsent: false, caregivers: ["mumP"]), by: mum),
            try care(
                CareState(patientId: "c", seq: 2, canConsent: false, caregivers: ["mumP", "dadP"]),
                by: mum, at: Self.now + 1),
            // Dad, linked at 2, steps down at 3: valid only after 2 counted.
            try care(
                CareState(patientId: "c", seq: 3, canConsent: false, caregivers: ["mumP"]), by: dad,
                at: Self.now + 2),
        ]
        let made = policy([mum, dad], records)
        #expect(made.care["c"]?.seq == 3)
        #expect(made.pins.care["c"]?.seq == 3)
        #expect(made.notices.isEmpty)
    }

    @Test func aWrongSignatureIsIgnoredWithANotice() throws {
        let mum = Fake(id: "mum"), gran = Fake(id: "gran")
        var forged = try CareState(patientId: "c", seq: 1, canConsent: false, caregivers: ["mumP"])
            .signed(by: "mum", signingPrivate: gran.identity.signingPrivate, nowMs: Self.now)
        forged.signedBy = "mum"
        let records = [
            try uses("mumP", [mum], by: mum),
            Fake.record(CareTypes.careState, forged.recordId, forged.fields),
        ]
        let made = policy([mum, gran], records)
        #expect(made.care["c"] == nil)
        #expect(made.notices == ["careState:c"])
    }

    @Test func aPinnedStateKeepsCountingWhenItsRecordIsGone() throws {
        let mum = Fake(id: "mum")
        let first = [
            try uses("mumP", [mum], by: mum),
            try care(
                CareState(patientId: "c", seq: 1, canConsent: false, caregivers: ["mumP"]), by: mum),
        ]
        let pins = policy([mum], first).pins
        let later = policy([mum], [], pins: pins)
        #expect(later.care["c"]?.caregivers == ["mumP"])
        #expect(later.people(of: "mum") == ["mumP"])
    }

    @Test func pinsWrittenBeforeN16cReadAsNone() throws {
        let old = Data(#"{"states":{"p1":{"keeper":"parent"}}}"#.utf8)
        let pins = try JSONDecoder().decode(CarePins.self, from: old)
        #expect(pins == CarePins())
    }

    @Test func aChainIdReadsBack() {
        #expect(CareTypes.parse("a:b:12")?.owner == "a:b")
        #expect(CareTypes.parse("a:b:12")?.seq == 12)
        #expect(CareTypes.parse("abc") == nil)
        #expect(CareTypes.parse("x:0") == nil)
    }

    @Test func whoHoldsAndWhoDecides() throws {
        let mum = Fake(id: "mum"), kim = Fake(id: "kim"), gran = Fake(id: "gran")
        let records = [
            try uses("mumP", [mum], by: mum), try uses("kim", [kim], by: mum),
            try uses("granP", [gran], by: mum),
            try care(
                CareState(patientId: "kim", seq: 1, canConsent: true, caregivers: ["mumP"]), by: kim
            ),
        ]
        let made = policy([mum, kim, gran], records)
        #expect(made.holds("mum", "kim") && made.holds("kim", "kim"))
        #expect(!made.holds("gran", "kim"))
        #expect(made.decides("kim", for: "kim"))
        #expect(!made.decides("mum", for: "kim"))
        #expect(!made.mayExport("mum", "kim"))
        #expect(
            made.receivesAlerts("mum", about: "kim") && !made.receivesAlerts("gran", about: "kim"))
        // A patient no one has set up yet is shared as before (rule 24).
        #expect(made.holds("gran", "p9"))
    }
}

/// A device with its own signing key and its `careCircleDevice` record, for tests.
struct SharingFake {
    let id: String
    let identity = DeviceIdentity.make()
    var removed = false
    /// When it was removed: the stamp of its device record.
    var removedAtMs = CareCircleTests.now

    var record: VersionedRecord {
        Self.record(
            CareCircleTypes.device, id,
            CareCircleDevice(
                id: id, name: id, platform: "iphone", agreementKey: identity.agreementPublic,
                signingKey: identity.signingPublic, removed: removed, addedBy: id
            ).fields, wall: removed ? removedAtMs : CareCircleTests.now)
    }

    static func record(
        _ type: String, _ id: String, _ values: [String: AuraJSON],
        wall: Int64 = CareCircleTests.now
    ) -> VersionedRecord {
        let stamp = Stamp(wall: wall, counter: 0, node: "maker")!
        var fields = values.mapValues { FieldValue(value: $0, stamp: stamp) }
        fields["dataVersion"] = FieldValue(value: .int(2), stamp: stamp)
        return VersionedRecord(id: id, type: type, fields: fields)
    }
}
