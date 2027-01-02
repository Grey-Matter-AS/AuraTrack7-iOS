// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// N16c S3: the Care Circle between real devices in memory (care-circle.md rules 3, 11, 16, 23;
/// sharing.md rules 19, 20). Each device is used by its own caregiver person ("<name>P"); Mum's
/// device set up the child p1 ("can't consent") with Mum linked. Fake data only.
struct CareSyncTests {
    typealias Device = CircleMembershipTests.Device

    static let now: Int64 = 1_780_000_000_000

    static func person(_ device: Device) -> String { device.name + "P" }

    static func addPatient(_ device: Device, _ id: String) async throws {
        try await device.store.create(
            type: "patient", id: id, values: ["patientId": .string(id), "name": .string("Test")])
    }

    /// A circle where device 0 (Mum) cares for the child p1, and every device has its person.
    static func circle(_ names: [String]) async throws -> [Device] {
        let devices = try await CircleMembershipTests.careCircle(names)
        let mum = devices[0]
        try await addPatient(mum, "p1")
        _ = try await mum.careCircle.addCaregiver(name: mum.name, id: person(mum))
        try await mum.careCircle.addDevice(mum.careCircle.deviceId, to: person(mum))
        try await mum.careCircle.changeCare(of: "p1") { state in
            state.canConsent = false
            state.caregivers = [person(mum)]
        }
        for other in devices.dropFirst() {
            _ = try await mum.careCircle.addCaregiver(name: other.name, id: person(other))
            try await mum.careCircle.addDevice(other.careCircle.deviceId, to: person(other))
        }
        for other in devices.dropFirst() { try await CircleMembershipTests.meetFully(mum, other) }
        return devices
    }

    @discardableResult
    static func addSeizure(
        _ device: Device, person: String = "p1", at: Int64 = now, heartRate: Bool = false
    ) async throws -> String {
        let id = UUID().uuidString.lowercased()
        var values: [String: AuraJSON] = [
            "patientId": .string(person),
            "phases": .object(["start": .object(["at": .int(Int(at))])]),
        ]
        if heartRate {
            values["heartRate"] = .object([
                "source": .string("watch"), "samples": .array([.array([.int(1), .int(90)])]),
            ])
        }
        try await device.store.create(type: "seizure", id: id, values: values)
        return id
    }

    @discardableResult
    static func addDose(_ device: Device, person: String = "p1") async throws -> String {
        let id = UUID().uuidString.lowercased()
        try await device.store.create(
            type: "doseLog", id: id,
            values: ["patientId": .string(person), "takenAt": .int(Int(now))])
        return id
    }

    static func holds(_ device: Device, _ type: String, _ id: String) async -> Bool {
        await device.store.record(type: type, id: id) != nil
    }

    @Test func anUnlinkedPersonGetsNothingAboutThePatient() async throws {
        let devices = try await Self.circle(["mum", "sitter"])
        let (mum, sitter) = (devices[0], devices[1])
        let seizure = try await Self.addSeizure(mum)
        try await CircleMembershipTests.meetFully(mum, sitter)
        #expect(await !Self.holds(sitter, "seizure", seizure))
        #expect(await !Self.holds(sitter, "patient", "p1"))
        // Who cares for whom is known everywhere (ids only); the name is not.
        #expect(await Self.holds(sitter, CareTypes.careState, "p1:1"))
        let policy = await sitter.careCircle.sharingPolicy()
        #expect(policy.decides(mum.careCircle.deviceId, for: "p1"))
        #expect(!policy.holds(sitter.careCircle.deviceId, "p1"))
    }

    @Test func aLinkSendsEverythingAndTheHistory() async throws {
        let devices = try await Self.circle(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        let seizure = try await Self.addSeizure(mum)
        let dose = try await Self.addDose(mum)
        try await CircleMembershipTests.meetFully(mum, dad)
        #expect(await !Self.holds(dad, "seizure", seizure))
        try await mum.careCircle.link([Self.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        #expect(await Self.holds(dad, "patient", "p1"))
        #expect(await Self.holds(dad, "doseLog", dose))
        #expect(await Self.holds(dad, "seizure", seizure))
        // Linked to a child who can't consent, Dad decides too (rule 6).
        #expect(await dad.careCircle.sharingPolicy().decides(dad.careCircle.deviceId, for: "p1"))
    }

    @Test func aCaregiversRecordingGoesToLinkedDevicesOnly() async throws {
        let devices = try await Self.circle(["mum", "dad", "gran"])
        let (mum, dad, gran) = (devices[0], devices[1], devices[2])
        try await mum.careCircle.link([Self.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        let seizure = try await Self.addSeizure(dad)
        try await CircleMembershipTests.meetFully(dad, mum)
        try await CircleMembershipTests.meetFully(mum, gran)
        #expect(await Self.holds(mum, "seizure", seizure))
        #expect(await !Self.holds(gran, "seizure", seizure))
    }

    @Test func anUnlinkedDeviceCannotLinkItself() async throws {
        let devices = try await Self.circle(["mum", "sitter"])
        let (mum, sitter) = (devices[0], devices[1])
        await #expect(throws: SyncError.self) {
            try await sitter.careCircle.link([Self.person(sitter)], to: "p1")
        }
        // Forged by hand and written anyway: every device ignores it, with a notice.
        let policy = await sitter.careCircle.sharingPolicy()
        var forged = try #require(policy.care["p1"])
        forged.seq += 1
        forged.caregivers.append(Self.person(sitter))
        forged = try forged.signed(
            by: sitter.careCircle.deviceId,
            signingPrivate: await sitter.careCircle.identity.signingPrivate, nowMs: Self.now)
        try await sitter.store.create(
            type: CareTypes.careState, id: forged.recordId, values: forged.fields)
        try await CircleMembershipTests.meetFully(sitter, mum)
        let mine = await mum.careCircle.sharingPolicy()
        #expect(mine.care["p1"]?.seq == 1)
        #expect(mine.notices.contains("careState:p1"))
        #expect(await !Self.holds(sitter, "patient", "p1"))
    }

    @Test func twoParentsCannotRemoveEachOtherButTwoCanRemoveAThird() async throws {
        let devices = try await Self.circle(["mum", "dad", "step"])
        let (mum, dad, step) = (devices[0], devices[1], devices[2])
        try await mum.careCircle.link([Self.person(dad)], to: "p1")
        for other in [dad, step] { try await CircleMembershipTests.meetFully(mum, other) }
        // With two caregivers, Mum's request to remove Dad has no one to agree to it.
        let request = try #require(try await mum.careCircle.unlink(Self.person(dad), from: "p1"))
        try await CircleMembershipTests.meetFully(mum, dad)
        await #expect(throws: SyncError.self) { try await dad.careCircle.agree(toRequest: request) }
        // With a third linked, Mum asks to remove the stepparent and Dad agrees.
        try await mum.careCircle.link([Self.person(step)], to: "p1")
        let second = try #require(try await mum.careCircle.unlink(Self.person(step), from: "p1"))
        try await CircleMembershipTests.meetFully(mum, dad)
        try await dad.careCircle.agree(toRequest: second)
        try await CircleMembershipTests.meetFully(dad, mum)
        #expect(
            await mum.careCircle.sharingPolicy().caregivers(of: "p1").sorted()
                == [Self.person(dad), Self.person(mum)].sorted())
        // The last caregiver can't step down.
        let single = try await Self.circle(["solo"])
        await #expect(throws: SyncError.self) {
            try await single[0].careCircle.unlink(Self.person(single[0]), from: "p1")
        }
    }

    @Test func aSwitchToCantConsentCountsAtOnceAndThePatientCanUndoIt() async throws {
        let devices = try await Self.circle(["mum", "kim"])
        let (mum, kim) = (devices[0], devices[1])
        // Kim, an adult with her own iPhone (she is already a person here), links Mum.
        let kimId = Self.person(kim)
        try await Self.addPatient(kim, kimId)
        try await kim.careCircle.changeCare(of: kimId) { state in
            state.canConsent = true
            state.caregivers = [Self.person(mum)]
            state.confirmed = true
        }
        try await CircleMembershipTests.meetFully(kim, mum)
        try await mum.careCircle.setConsent(false, for: kimId)
        let switched = await mum.careCircle.sharingPolicy().care[kimId]
        #expect(switched?.canConsent == false)
        #expect(switched?.undoable == true)
        try await CircleMembershipTests.meetFully(mum, kim)
        try await kim.careCircle.setConsent(true, for: kimId)
        try await CircleMembershipTests.meetFully(kim, mum)
        let undone = await mum.careCircle.sharingPolicy().care[kimId]
        #expect(undone?.canConsent == true)
        #expect(undone?.undoable == false)
    }

    @Test func alertsGoOnlyToLinkedDevices() async throws {
        let devices = try await Self.circle(["mum", "dad", "gran"])
        let (mum, dad, gran) = (devices[0], devices[1], devices[2])
        try await mum.careCircle.link([Self.person(dad)], to: "p1")
        let kit = try #require(await AlertKit.make(careCircle: mum.careCircle))
        func member(_ id: String) -> AlertKit.Member? { kit.members.first { $0.deviceId == id } }
        #expect(member(dad.careCircle.deviceId)?.withheld?.contains("p1") == false)
        #expect(member(gran.careCircle.deviceId)?.withheld?.contains("p1") == true)
    }

    @Test func anUpdateFileHoldsOnlyWhatItsReadersMayHold() async throws {
        let devices = try await Self.circle(["mum", "dad", "gran"])
        let (mum, dad, gran) = (devices[0], devices[1], devices[2])
        try await mum.careCircle.link([Self.person(dad)], to: "p1")
        let seizure = try await Self.addSeizure(mum)
        // For anyone: gran may hold nothing about p1, so nothing about p1 is in it.
        let forAnyone = try await SyncUpdate.makeFile(careCircle: mum.careCircle)
        _ = try await SyncUpdate.openFile(forAnyone, careCircle: gran.careCircle)
        #expect(await !Self.holds(gran, "seizure", seizure))
        let forDad = try await SyncUpdate.makeFile(
            careCircle: mum.careCircle, for: dad.careCircle.deviceId)
        _ = try await SyncUpdate.openFile(forDad, careCircle: dad.careCircle)
        #expect(await Self.holds(dad, "seizure", seizure))
        _ = try await SyncUpdate.openFile(forDad, careCircle: gran.careCircle)
        #expect(await !Self.holds(gran, "seizure", seizure))
    }

    /// Whatever the links and the order of meetings, no device holds a patient's record without a
    /// link, unless it made the record itself and it waits to go home.
    @Test(arguments: [1, 2, 3, 4, 5, 6])
    func noDeviceHoldsAPatientWithoutALink(seed: UInt64) async throws {
        var rng = SeededGenerator(seed: seed)
        let devices = try await Self.circle(["a", "b", "c"])
        let ids = await devices.asyncMap { $0.careCircle.deviceId }
        // b's person also has seizures (one id, both roles) and decides for herself.
        let p2 = Self.person(devices[1])
        try await Self.addPatient(devices[1], p2)
        try await devices[1].careCircle.changeCare(of: p2) { $0.canConsent = true }
        for (i, j) in [(0, 1), (1, 2), (0, 2)] {
            try await CircleMembershipTests.meetFully(devices[i], devices[j])
        }
        for target in [1, 2] where Bool.random(using: &rng) {
            try await devices[0].careCircle.link([Self.person(devices[target])], to: "p1")
        }
        for target in [0, 2] where Bool.random(using: &rng) {
            try await devices[1].careCircle.link([Self.person(devices[target])], to: p2)
        }
        for _ in 0..<12 {
            let index = Int.random(in: 0..<3, using: &rng)
            let maker = devices[index]
            let policy = await maker.careCircle.sharingPolicy()
            let person = Bool.random(using: &rng) ? "p1" : p2
            guard policy.holds(ids[index], person) else { continue }
            if Bool.random(using: &rng) {
                try await Self.addSeizure(maker, person: person)
            } else {
                try await Self.addDose(maker, person: person)
            }
        }
        for _ in 0..<2 {
            for (i, j) in [(0, 1), (1, 2), (0, 2), (2, 1)].shuffled(using: &rng) {
                try await CircleMembershipTests.meetFully(devices[i], devices[j])
            }
        }
        for (index, device) in devices.enumerated() {
            let policy = await device.careCircle.sharingPolicy()
            for record in await device.store.allRecords() where !record.isDeleted {
                guard let person = SharingPolicy.person(of: record) else { continue }
                let own = SharingPolicy.maker(of: record) == ids[index]
                #expect(
                    policy.holds(ids[index], person) || own,
                    "seed \(seed): \(device.name) holds \(record.type) of \(person)")
            }
        }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension Array {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for item in self { result.append(try await transform(item)) }
        return result
    }
}
