// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// N16c S6: the 35 edge cases of `docs/spec/care-circle.md`, one test each, on the policy every
/// device computes from the signed chains. Fake people and devices only. What lives in the app
/// (Simple or Advanced, the Home notices) is tested in `AuraTrack7Tests`; what lives outside the
/// circle (an SMS, a report) is checked here as "no access".
struct CareScenarioTests {
    typealias Fake = SharingFake

    /// A circle being written: devices, the records they signed, and the next number of each chain.
    struct Circle {
        var devices: [String: Fake] = [:]
        var records: [VersionedRecord] = []
        var careSeq: [String: Int] = [:]
        var devicesSeq: [String: Int] = [:]
        var clock = CareCircleTests.now

        mutating func device(_ id: String) -> Fake {
            if let made = devices[id] { return made }
            let made = Fake(id: id)
            devices[id] = made
            return made
        }

        mutating func remove(_ id: String) {
            clock += 1
            devices[id]?.removed = true
            devices[id]?.removedAtMs = clock
        }

        /// The next device list of a person, signed by `signer`.
        mutating func uses(
            _ person: String, _ ids: [String], emergency: [String] = [], by signer: String
        ) throws {
            for id in ids { _ = device(id) }
            let seq = (devicesSeq[person] ?? 0) + 1
            devicesSeq[person] = seq
            clock += 1
            let signing = device(signer)
            let state = try PersonDevices(
                personId: person, seq: seq, devices: ids, emergency: emergency
            ).signed(by: signer, signingPrivate: signing.identity.signingPrivate, nowMs: clock)
            records.append(Fake.record(CareTypes.personDevices, state.recordId, state.fields))
        }

        /// The next care state of a patient, signed by `signer` (and cosigned, when given).
        mutating func care(
            _ patient: String, canConsent: Bool, caregivers: [String] = [],
            undoable: Bool = false, sharesReports: Bool = false, confirmed: Bool = false,
            inPerson: Bool = false, by signer: String, cosign: String? = nil
        ) throws {
            let seq = (careSeq[patient] ?? 0) + 1
            careSeq[patient] = seq
            clock += 1
            let signing = device(signer)
            var state = try CareState(
                patientId: patient, seq: seq, canConsent: canConsent, caregivers: caregivers,
                undoable: undoable, sharesReports: sharesReports, confirmed: confirmed,
                inPerson: inPerson
            ).signed(by: signer, signingPrivate: signing.identity.signingPrivate, nowMs: clock)
            if let cosign {
                state = try state.cosigned(
                    by: cosign, signingPrivate: device(cosign).identity.signingPrivate)
            }
            records.append(Fake.record(CareTypes.careState, state.recordId, state.fields))
        }

        var policy: SharingPolicy {
            SharingPolicy(
                records: devices.values.map(\.record) + records, pins: CarePins(),
                nowMs: clock + 1)
        }

        /// The number of the care state that counts for a patient now.
        func counted(_ patient: String) -> Int? { policy.care[patient]?.seq }
    }

    /// A child (no consent) with Mum linked, on Mum's phone; Dad (and others) as people.
    static func family(caregivers: [String] = ["mum"], extra: [String] = []) throws -> Circle {
        var c = Circle()
        try c.uses("mum", ["mumPhone"], by: "mumPhone")
        try c.care("child", canConsent: false, caregivers: ["mum"], by: "mumPhone")
        for person in Set(caregivers + extra).subtracting(["mum"]).sorted() {
            try c.uses(person, ["\(person)Phone"], by: "mumPhone")
        }
        if caregivers != ["mum"] {
            try c.care("child", canConsent: false, caregivers: caregivers, by: "mumPhone")
        }
        return c
    }

    /// Kim, an adult who consents, on her own phone, with the given caregivers linked by her.
    static func adult(caregivers: [String] = []) throws -> Circle {
        var c = Circle()
        try c.uses("kim", ["kimPhone"], by: "kimPhone")
        try c.care("kim", canConsent: true, caregivers: [], confirmed: true, by: "kimPhone")
        for person in caregivers { try c.uses(person, ["\(person)Phone"], by: "kimPhone") }
        if !caregivers.isEmpty {
            try c.care(
                "kim", canConsent: true, caregivers: caregivers, confirmed: true, by: "kimPhone")
        }
        return c
    }

    // MARK: 1–6 Adults

    @Test func case01AdultAloneWithIPhoneAndWatch() throws {
        var c = Circle()
        try c.uses("kim", ["kimPhone", "kimWatch"], by: "kimPhone")
        try c.care("kim", canConsent: true, confirmed: true, by: "kimPhone")
        let p = c.policy
        #expect(p.holds("kimPhone", "kim") && p.holds("kimWatch", "kim"))
        #expect(p.decides("kimPhone", for: "kim") && p.mayExport("kimPhone", "kim"))
    }

    @Test func case02AdultLinksAndUnlinksHerPartner() throws {
        var c = try Self.adult(caregivers: ["ola"])
        #expect(c.policy.holds("olaPhone", "kim"))
        #expect(!c.policy.decides("olaPhone", for: "kim"))
        try c.care("kim", canConsent: true, confirmed: true, by: "kimPhone")
        #expect(c.counted("kim") == 3)
        #expect(!c.policy.holds("olaPhone", "kim"))
    }

    @Test func case03AdultWhoConsentsButCantUseTheApp() throws {
        // Mum sets Kim up on Kim's phone; it waits for Kim's confirmation (rule 13).
        var c = Circle()
        try c.uses("mum", ["mumPhone"], by: "mumPhone")
        try c.care("kim", canConsent: true, caregivers: ["mum"], by: "mumPhone")
        try c.uses("kim", ["kimPhone"], by: "mumPhone")
        #expect(c.counted("kim") == 1)
        #expect(c.policy.care["kim"]?.confirmed == false)
        try c.care("kim", canConsent: true, caregivers: ["mum"], confirmed: true, by: "kimPhone")
        #expect(c.policy.care["kim"]?.confirmed == true)
        // Without a device of her own, Mum's changes count only when marked "agreed in person".
        let yes = try #require(c.policy.care["kim"])
        var next = yes
        next.seq += 1
        next.caregivers.append("dad")
        #expect(
            !CareRules.allows(
                next, after: yes, signer: ["mum"], cosigner: [], patientHasDevice: false))
        next.inPerson = true
        #expect(
            CareRules.allows(
                next, after: yes, signer: ["mum"], cosigner: [], patientHasDevice: false))
        #expect(
            !CareRules.allows(
                next, after: yes, signer: ["mum"], cosigner: [], patientHasDevice: true))
    }

    @Test func case04AdultWhoCantConsentEveryCaregiverDecides() throws {
        var c = Circle()
        try c.uses("mum", ["mumPhone"], by: "mumPhone")
        try c.uses("dad", ["dadPhone"], by: "mumPhone")
        try c.care("kim", canConsent: false, caregivers: ["mum", "dad"], by: "mumPhone")
        try c.uses("kim", ["kimPhone"], by: "mumPhone")
        let p = c.policy
        #expect(p.decides("mumPhone", for: "kim") && p.decides("dadPhone", for: "kim"))
        #expect(!p.decides("kimPhone", for: "kim") && p.holds("kimPhone", "kim"))
    }

    @Test func case05CapacityFadingCountsAtOnceAndCanBeUndone() throws {
        var c = try Self.adult(caregivers: ["mum"])
        try c.care("kim", canConsent: false, caregivers: ["mum"], undoable: true, by: "mumPhone")
        #expect(c.counted("kim") == 3)
        #expect(c.policy.decides("mumPhone", for: "kim"))
        try c.care("kim", canConsent: true, caregivers: ["mum"], confirmed: true, by: "kimPhone")
        #expect(c.counted("kim") == 4)
        #expect(c.policy.decides("kimPhone", for: "kim"))
    }

    @Test func case06CapacityReturningIsAHandover() throws {
        var c = Circle()
        try c.uses("mum", ["mumPhone"], by: "mumPhone")
        try c.care("kim", canConsent: false, caregivers: ["mum"], by: "mumPhone")
        try c.uses("kim", ["kimPhone"], by: "mumPhone")
        // Without Undo, Kim can't take it back herself.
        var refused = c
        try refused.care("kim", canConsent: true, caregivers: ["mum"], by: "kimPhone")
        #expect(refused.counted("kim") == 1)
        try c.care("kim", canConsent: true, caregivers: ["mum"], by: "mumPhone")
        #expect(c.counted("kim") == 2)
        #expect(
            c.policy.decides("kimPhone", for: "kim") && !c.policy.decides("mumPhone", for: "kim"))
    }

    // MARK: 7–12 Children and parents

    @Test func case07TwoParentsDecideEquallyAndCantRemoveEachOther() throws {
        var c = try Self.family(caregivers: ["mum", "dad"])
        #expect(c.policy.decides("dadPhone", for: "child"))
        try c.care("child", canConsent: false, caregivers: ["mum"], by: "mumPhone")
        #expect(c.counted("child") == 2)
        #expect(c.policy.caregivers(of: "child").sorted() == ["dad", "mum"])
    }

    @Test func case08ChildWithOwnIPhoneHasNoUndo() throws {
        var c = try Self.family()
        try c.uses("child", ["childPhone"], by: "mumPhone")
        #expect(c.policy.holds("childPhone", "child"))
        #expect(!c.policy.decides("childPhone", for: "child"))
        try c.care("child", canConsent: true, caregivers: ["mum"], by: "childPhone")
        #expect(c.counted("child") == 1)
    }

    @Test func case09FamilySetupWatchIsTheChildsOwn() throws {
        var c = try Self.family()
        try c.uses("child", ["childWatch"], by: "mumPhone")
        #expect(c.policy.people(of: "childWatch") == ["child"])
        #expect(c.policy.holds("childWatch", "child"))
    }

    @Test func case10TeenHandover() throws {
        var c = try Self.family()
        try c.uses("child", ["teenPhone"], by: "mumPhone")
        try c.care("child", canConsent: true, caregivers: ["mum"], by: "mumPhone")
        #expect(c.policy.decides("teenPhone", for: "child"))
        #expect(!c.policy.decides("mumPhone", for: "child"))
        // The teen may now unlink Mum.
        try c.care("child", canConsent: true, confirmed: true, by: "teenPhone")
        #expect(c.policy.caregivers(of: "child").isEmpty)
    }

    @Test func case11SeparatedParentsAndAStepparent() throws {
        var c = try Self.family(caregivers: ["mum", "dad", "step"])
        var alone = c
        try alone.care("child", canConsent: false, caregivers: ["mum", "dad"], by: "mumPhone")
        #expect(alone.counted("child") == 2)
        // The one removed can't be the one agreeing.
        var byTarget = c
        try byTarget.care(
            "child", canConsent: false, caregivers: ["mum", "dad"], by: "mumPhone",
            cosign: "stepPhone")
        #expect(byTarget.counted("child") == 2)
        try c.care(
            "child", canConsent: false, caregivers: ["mum", "dad"], by: "mumPhone",
            cosign: "dadPhone")
        #expect(c.counted("child") == 3)
        #expect(!c.policy.holds("stepPhone", "child"))
    }

    @Test func case12TwoChildrenTwoParentsLinkedOneByOne() throws {
        var c = try Self.family(extra: ["dad"])
        try c.care("second", canConsent: false, caregivers: ["mum", "dad"], by: "mumPhone")
        #expect(c.policy.holds("dadPhone", "second") && !c.policy.holds("dadPhone", "child"))
        #expect(c.policy.holds("mumPhone", "second") && c.policy.holds("mumPhone", "child"))
    }

    // MARK: 13–20 Who holds what

    @Test func case13MotherWithEpilepsyCaringForHerSon() throws {
        var c = try Self.family()
        try c.care("mum", canConsent: true, confirmed: true, by: "mumPhone")
        let p = c.policy
        #expect(p.holds("mumPhone", "mum") && p.holds("mumPhone", "child"))
        #expect(p.decides("mumPhone", for: "mum") && p.decides("mumPhone", for: "child"))
    }

    @Test func case14CoupleBothWithEpilepsyLinkEachOther() throws {
        var c = Circle()
        try c.uses("a", ["aPhone"], by: "aPhone")
        try c.uses("b", ["bPhone"], by: "aPhone")
        try c.care("a", canConsent: true, caregivers: ["b"], confirmed: true, by: "aPhone")
        try c.care("b", canConsent: true, caregivers: ["a"], confirmed: true, by: "bPhone")
        let p = c.policy
        #expect(p.holds("aPhone", "b") && p.holds("bPhone", "a"))
        #expect(!p.decides("aPhone", for: "b") && !p.decides("bPhone", for: "a"))
    }

    @Test func case15AdultSiblingsSeeOnlyTheirOwn() throws {
        var c = Circle()
        try c.uses("a", ["aPhone"], by: "aPhone")
        try c.uses("b", ["bPhone"], by: "aPhone")
        try c.care("a", canConsent: true, confirmed: true, by: "aPhone")
        try c.care("b", canConsent: true, confirmed: true, by: "bPhone")
        #expect(!c.policy.holds("aPhone", "b") && !c.policy.holds("bPhone", "a"))
        #expect(!c.policy.receivesAlerts("aPhone", about: "b"))
    }

    @Test func case16BabysitterUsesTheChildsEmergencyPhone() throws {
        var c = try Self.family()
        try c.uses("child", ["spare"], emergency: ["spare"], by: "mumPhone")
        let p = c.policy
        #expect(p.isEmergencyPhone("spare", of: "child"))
        #expect(p.holds("spare", "child") && !p.decides("spare", for: "child"))
        #expect(!p.mayExport("spare", "child"))
    }

    @Test func case17GrandmotherWithoutASmartphoneHasNoAccess() throws {
        let c = try Self.family()
        // She is an emergency contact on the plan, not a person of the circle.
        #expect(c.policy.activeDevices(of: "gran").isEmpty)
        #expect(!c.policy.caregiverPeople.contains("gran"))
    }

    @Test func case18GrandmotherCaringForTwoFamilies() throws {
        var c = Circle()
        try c.uses("mumA", ["aPhone"], by: "aPhone")
        try c.uses("mumB", ["bPhone"], by: "aPhone")
        try c.uses("gran", ["granPhone"], by: "aPhone")
        try c.care("childA", canConsent: false, caregivers: ["mumA", "gran"], by: "aPhone")
        try c.care("childB", canConsent: false, caregivers: ["mumB", "gran"], by: "bPhone")
        let p = c.policy
        #expect(p.holds("granPhone", "childA") && p.holds("granPhone", "childB"))
        #expect(!p.holds("aPhone", "childB") && !p.holds("bPhone", "childA"))
    }

    @Test func case19KimsCaregiverCantRecordForSam() throws {
        var c = try Self.adult(caregivers: ["ola"])
        try c.uses("sam", ["samPhone"], by: "kimPhone")
        try c.care("sam", canConsent: true, confirmed: true, by: "samPhone")
        // Recording needs the patient to be held (rule 20).
        #expect(c.policy.holds("olaPhone", "kim") && !c.policy.holds("olaPhone", "sam"))
    }

    @Test func case20SharedFamilyIPadHoldsWhatItsPeopleSee() throws {
        var c = try Self.family(extra: ["dad"])
        try c.uses("mum", ["mumPhone", "iPad"], by: "mumPhone")
        try c.uses("dad", ["dadPhone", "iPad"], by: "dadPhone")
        try c.care("second", canConsent: false, caregivers: ["dad"], by: "dadPhone")
        let p = c.policy
        #expect(p.people(of: "iPad") == ["mum", "dad"])
        #expect(p.holds("iPad", "child") && p.holds("iPad", "second"))
        #expect(!p.holds("mumPhone", "second"))
    }

    // MARK: 21–27 Lost devices, leaving

    @Test func case21ChildLosesPhoneParentsAddTheNewOne() throws {
        var c = try Self.family()
        try c.uses("child", ["oldPhone"], by: "mumPhone")
        c.remove("oldPhone")
        try c.uses("child", ["oldPhone", "newPhone"], by: "mumPhone")
        #expect(c.policy.activeDevices(of: "child") == ["newPhone"])
        #expect(c.policy.holds("newPhone", "child") && !c.policy.holds("oldPhone", "child"))
    }

    @Test func case22AdultLosesHerOnlyPhoneUsesTheRecoveryKit() throws {
        var c = try Self.adult(caregivers: ["ola"])
        c.remove("kimPhone")
        // Ola can't add a device to Kim: Kim decides alone, and only her recovery kit brings her back.
        try c.uses("kim", ["kimPhone", "olaSpare"], by: "olaPhone")
        #expect(c.policy.activeDevices(of: "kim").isEmpty)
        #expect(c.policy.notices.contains { $0.hasPrefix("personDevices:kim") })
    }

    @Test func case23CaregiverLosesEveryDevice() throws {
        var c = try Self.family(caregivers: ["mum", "dad"])
        c.remove("mumPhone")
        try c.uses("mum", ["mumPhone", "mumNew"], by: "dadPhone")
        #expect(c.policy.activeDevices(of: "mum") == ["mumNew"])
        #expect(c.policy.holds("mumNew", "child"))
    }

    @Test func case24TheOnlyCaregiverIsGoneAndNoOneElseCanLinkThemselves() throws {
        var c = try Self.family(extra: ["uncle"])
        c.remove("mumPhone")
        try c.care("child", canConsent: false, caregivers: ["mum", "uncle"], by: "unclePhone")
        #expect(c.counted("child") == 1)
        #expect(!c.policy.holds("unclePhone", "child"))
        // Read from the start (a device that joined after the removal), the child is still set
        // up: Mum's phone signed before it was removed. Nothing falls back to "shared with all".
        #expect(c.policy.undecided.isEmpty)
        // Signed after its removal, it no longer counts.
        try c.care("child", canConsent: false, caregivers: ["mum", "uncle"], by: "mumPhone")
        #expect(c.counted("child") == 1)
    }

    @Test func case25ThePatientDiesNothingHappensOnItsOwn() throws {
        let c = try Self.family(caregivers: ["mum", "dad"])
        let p = c.policy
        #expect(p.mayExport("mumPhone", "child") && p.mayExport("dadPhone", "child"))
        #expect(p.removal(of: "child", by: "mumPhone") == .needsAgreement)
    }

    @Test func case26CaregiverStepsDown() throws {
        var c = try Self.family(caregivers: ["mum", "dad"])
        try c.care("child", canConsent: false, caregivers: ["mum"], by: "dadPhone")
        #expect(c.counted("child") == 3)
        #expect(!c.policy.holds("dadPhone", "child"))
    }

    @Test func case27AdultMovesOutUnlinksEveryone() throws {
        var c = try Self.adult(caregivers: ["mum", "dad"])
        try c.care("kim", canConsent: true, confirmed: true, by: "kimPhone")
        #expect(!c.policy.holds("mumPhone", "kim") && !c.policy.holds("dadPhone", "kim"))
        #expect(c.policy.removal(of: "kim", by: "kimPhone") == .allowed)
    }

    // MARK: 28–35 Misuse, limits, upgrade

    @Test func case28ControllingPartnerSwitchIsUndoneAndHeIsUnlinked() throws {
        var c = try Self.adult(caregivers: ["ola"])
        try c.care("kim", canConsent: false, caregivers: ["ola"], undoable: true, by: "olaPhone")
        // He can't make Undo impossible.
        var locked = c
        try locked.care("kim", canConsent: false, caregivers: ["ola"], by: "olaPhone")
        #expect(locked.counted("kim") == 3)
        try c.care("kim", canConsent: true, caregivers: ["ola"], confirmed: true, by: "kimPhone")
        try c.care("kim", canConsent: true, confirmed: true, by: "kimPhone")
        #expect(c.counted("kim") == 5)
        #expect(!c.policy.holds("olaPhone", "kim"))
    }

    @Test func case29ParentDeletesAChildAloneOnlyAsTheOnlyCaregiver() throws {
        #expect(try Self.family().policy.removal(of: "child", by: "mumPhone") == .allowed)
        let two = try Self.family(caregivers: ["mum", "dad"]).policy
        #expect(two.removal(of: "child", by: "mumPhone") == .needsAgreement)
        let adult = try Self.adult(caregivers: ["ola"]).policy
        #expect(adult.removal(of: "kim", by: "olaPhone") == .notAllowed)
    }

    @Test func case30LastCaregiverCantStepDown() throws {
        var c = try Self.family()
        try c.care("child", canConsent: false, caregivers: [], by: "mumPhone")
        #expect(c.counted("child") == 1)
    }

    @Test func case31CircleSetUpByACaregiverIsNotYetConfirmed() throws {
        var c = Circle()
        try c.uses("mum", ["mumPhone"], by: "mumPhone")
        try c.care("kim", canConsent: true, caregivers: ["mum"], by: "mumPhone")
        #expect(c.policy.care["kim"]?.confirmed == false)
        try c.care(
            "kim", canConsent: true, caregivers: ["mum"], confirmed: true, inPerson: true,
            by: "mumPhone")
        #expect(c.counted("kim") == 2)
        #expect(c.policy.care["kim"]?.inPerson == true)
    }

    @Test func case32AndroidCaregiverIsNotInTheCircle() throws {
        // No device of theirs is in the circle; the iPhone prepares an SMS instead (outside it).
        let p = try Self.family().policy
        #expect(p.devices.keys.sorted() == ["mumPhone"])
        #expect(p.care.values.flatMap(\.caregivers) == ["mum"])
    }

    @Test func case33DoctorGetsReportsOnly() throws {
        var c = try Self.family()
        let doctor = c.device("clinicMac")
        // A device that no person uses holds nothing and decides nothing.
        let p = c.policy
        #expect(!p.holds(doctor.id, "child") && !p.mayExport(doctor.id, "child"))
        #expect(!p.decidesForAny(doctor.id))
    }

    @Test func case34SomeoneDiagnosedLaterGetsTheRoleHasSeizures() throws {
        var c = try Self.family(caregivers: ["mum", "dad"])
        try c.care("dad", canConsent: true, confirmed: true, by: "dadPhone")
        let p = c.policy
        #expect(p.patients.contains("dad") && p.patients(caredForBy: "dad") == ["child"])
        #expect(p.holds("dadPhone", "dad") && !p.holds("mumPhone", "dad"))
        #expect(p.holds("dadPhone", "child"))
    }

    @Test func case35DataFromBeforeN16cIsSharedWithANotice() throws {
        var c = Circle()
        _ = c.device("a")
        _ = c.device("b")
        let p = c.policy
        #expect(p.holds("a", "old") && p.holds("b", "old"))
        #expect(p.decides("b", for: "old"))
        #expect(p.removal(of: "old", by: "a") == .allowed)
    }
}
