// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// N16d (D-35): every device belongs to someone (care-circle.md rules 15, 19, 19a). Own devices
/// are derived from the signed device lists; a Caregiver device never sets heart rate. Fake data.
struct BelongsToTests {
    typealias Fake = SharingFake
    typealias Sync = CareSyncTests

    let made = CareCircleTests()

    /// Sam (has seizures, can't consent) with his own iPhone; Dad cares for Sam and Mia from his
    /// iPhone; a kitchen iPad shared by Mum and Dad; Lena has seizures and cares for Noah.
    func family() throws -> SharingPolicy {
        let sam = Fake(id: "samPhone"), dad = Fake(id: "dadPhone"), ipad = Fake(id: "ipad")
        let lena = Fake(id: "lenaPhone")
        let records = [
            try made.uses("dadP", [dad, ipad], by: dad),
            try made.uses("mumP", [ipad], by: dad),
            try made.uses("sam", [sam], by: dad),
            try made.uses("lena", [lena], by: lena),
            try made.care(
                CareState(
                    patientId: "sam", seq: 1, canConsent: false, caregivers: ["dadP", "mumP"]),
                by: dad),
            try made.care(
                CareState(patientId: "mia", seq: 1, canConsent: false, caregivers: ["dadP"]),
                by: dad),
            try made.care(
                CareState(patientId: "lena", seq: 1, canConsent: true, caregivers: []), by: lena),
            try made.care(
                CareState(patientId: "noah", seq: 1, canConsent: false, caregivers: ["lena"]),
                by: lena),
        ]
        return made.policy([sam, dad, ipad, lena], records)
    }

    @Test func aPatientsOwnDeviceIsDerivedFromTheSignedLists() throws {
        let policy = try family()
        #expect(policy.ownPatient(of: "samPhone") == "sam")
        #expect(policy.ownPatient(of: "lenaPhone") == "lena")
        #expect(policy.ownPatient(of: "dadPhone") == nil)
        // A shared iPad is always a Caregiver device (story 8).
        #expect(policy.isCaregiverDevice("ipad"))
        #expect(policy.isCaregiverDevice("dadPhone"))
        #expect(!policy.isCaregiverDevice("samPhone"))
    }

    @Test func aDeviceRecordsForItsOwnerFirstThenThoseItsPeopleCareFor() throws {
        let policy = try family()
        // Story 3: Dad's devices, two children.
        #expect(policy.recordsFor("dadPhone") == ["mia", "sam"])
        #expect(policy.recordsFor("ipad") == ["mia", "sam"])
        // Story 7: a parent with epilepsy, her own first.
        #expect(policy.recordsFor("lenaPhone") == ["lena", "noah"])
        #expect(policy.recordsFor("samPhone") == ["sam"])
    }

    @Test func heartRateIsTakenOnlyFromThePatientsOwnDevice() throws {
        let policy = try family()
        func seizure(by node: String, patient: String = "sam", heartRate: Bool = true)
            -> VersionedRecord
        {
            let stamp = Stamp(wall: CareCircleTests.now, counter: 0, node: node)!
            var fields: [String: FieldValue] = [
                "dataVersion": FieldValue(value: .int(2), stamp: stamp),
                "patientId": FieldValue(value: .string(patient), stamp: stamp),
            ]
            fields["heartRate"] = FieldValue(
                value: heartRate ? .object(["source": .string("watch")]) : .null, stamp: stamp)
            return VersionedRecord(id: "s1", type: "seizure", fields: fields)
        }
        #expect(policy.refusal(of: seizure(by: "samPhone")) == nil)
        #expect(policy.refusal(of: seizure(by: "dadPhone")) != nil)
        #expect(policy.refusal(of: seizure(by: "ipad")) != nil)
        // Lena's own iPhone may not set heart rate on Noah's recording (story 7).
        #expect(policy.refusal(of: seizure(by: "lenaPhone", patient: "noah")) != nil)
        // No heart rate: always taken.
        #expect(policy.refusal(of: seizure(by: "dadPhone", heartRate: false)) == nil)
    }

    @Test func heartRateFromACaregiverDeviceIsRefusedAndListed() async throws {
        let devices = try await Sync.circle(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        let refused = try await Sync.addSeizure(mum, heartRate: true)
        let kept = try await Sync.addSeizure(mum)
        let (_, atDad) = try await CircleMembershipTests.meet(mum, dad)
        #expect(await !Sync.holds(dad, "seizure", refused))
        #expect(await Sync.holds(dad, "seizure", kept))
        #expect(atDad.refused.contains { $0.contains("heart rate") })
        // Still on the device that made it: nothing is lost.
        #expect(await Sync.holds(mum, "seizure", refused))
    }

    @Test func heartRateFromThePatientsOwnDeviceReachesALinkedCaregiver() async throws {
        let devices = try await Sync.circle(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        // The child's own iPhone joins and is put in the child's list only.
        let kid = try await CircleMembershipTests.device("kid")
        try await CircleMembershipTests.join(kid, sponsor: mum)
        try await mum.careCircle.addDevice(kid.careCircle.deviceId, to: "p1")
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, kid)
        try await CircleMembershipTests.meetFully(mum, dad)
        let seizure = try await Sync.addSeizure(kid, heartRate: true)
        try await CircleMembershipTests.meetFully(kid, mum)
        try await CircleMembershipTests.meetFully(mum, dad)
        // D-33: a link gives everything, heart rate included (story 2).
        #expect(await dad.store.record(type: "seizure", id: seizure)?.fields["heartRate"] != nil)
    }

    // MARK: Always a circle (rule 19b)

    @Test func aCircleOfOneJoinsAnotherKeepingItsPeopleAndRecords() async throws {
        let mum = try await CircleMembershipTests.device("mum")
        try await mum.careCircle.startOwnCircle(name: "mum", platform: "iphone")
        let ana = try await CircleMembershipTests.device("ana")
        try await ana.careCircle.startOwnCircle(name: "ana", platform: "iphone")
        try await CareSyncTests.addPatient(ana, "ana")
        try await ana.careCircle.addDevice(ana.careCircle.deviceId, to: "ana")
        try await ana.careCircle.changeCare(of: "ana") { $0.canConsent = true }
        let seizure = try await CareSyncTests.addSeizure(ana, person: "ana")
        #expect(await ana.careCircle.isAlone())

        try await ana.careCircle.prepareToJoin()
        try await CircleMembershipTests.join(ana, sponsor: mum)
        try await CircleMembershipTests.meetFully(mum, ana)
        // The old circle's running records are gone here; the person and the seizure stay.
        let devices = await ana.careCircle.devices().map(\.id).sorted()
        #expect(devices == [ana.careCircle.deviceId, mum.careCircle.deviceId].sorted())
        #expect(await CareSyncTests.holds(ana, "patient", "ana"))
        #expect(await CareSyncTests.holds(ana, "seizure", seizure))
        #expect(await ana.careCircle.sharingPolicy().care["ana"] == nil)
    }

    @Test func aDeviceWithOthersInItsCircleCannotStartAnother() async throws {
        let devices = try await CircleMembershipTests.careCircle(["mum", "dad"])
        await #expect(throws: SyncError.self) {
            try await devices[1].careCircle.startOwnCircle(name: "dad", platform: "iphone")
        }
        await #expect(throws: SyncError.self) { try await devices[1].careCircle.prepareToJoin() }
        // After leaving, it starts its own.
        try await devices[1].careCircle.leave()
        try await devices[1].careCircle.startOwnCircle(name: "dad", platform: "iphone")
        #expect(await devices[1].careCircle.devices().count == 1)
    }
}
