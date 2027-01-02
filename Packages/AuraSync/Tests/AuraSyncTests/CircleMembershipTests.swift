// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// N16 in memory: devices joining, meeting in different orders, deleting, removing, refusing.
/// Fake data only.
struct CircleMembershipTests {
    struct Device {
        let name: String
        let store: RecordStore
        let careCircle: CareCircle
    }

    static func device(_ name: String) async throws -> Device {
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
        let careCircle = try await CareCircle(store: store, vault: MemoryVaultStorage())
        return Device(name: name, store: store, careCircle: careCircle)
    }

    /// A Care Circle of the given size: the first device makes it, the others join with the PIN.
    static func careCircle(_ names: [String]) async throws -> [Device] {
        var devices: [Device] = []
        for name in names { devices.append(try await device(name)) }
        try await devices[0].careCircle.create(name: names[0], platform: "iphone")
        for joiner in devices.dropFirst() {
            try await join(joiner, sponsor: devices[0])
        }
        return devices
    }

    static func join(_ joiner: Device, sponsor: Device) async throws {
        let (invite, pin) = try await sponsor.careCircle.makeInvite()
        let scanned = try #require(JoinInvite(text: invite.text))
        let request = try await joiner.careCircle.requestJoin(
            invite: scanned, pin: pin, name: joiner.name, platform: "iphone")
        let (accept, _) = try await sponsor.careCircle.acceptJoin(
            try #require(JoinRequest(text: request.text)))
        try await joiner.careCircle.completeJoin(
            try #require(JoinAccept(text: accept.text)), name: joiner.name, platform: "iphone")
    }

    @discardableResult
    static func meet(_ a: Device, _ b: Device) async throws -> (SyncResult, SyncResult) {
        let (one, two) = MemoryChannel.pair()
        async let first = SyncSession.run(careCircle: a.careCircle, channel: one, initiator: true)
        async let second = SyncSession.run(careCircle: b.careCircle, channel: two, initiator: false)
        return try await (first, second)
    }

    /// Meets until neither side changes (after a removal a limited session comes first).
    static func meetFully(_ a: Device, _ b: Device) async throws {
        for _ in 0..<3 {
            let (x, y) = try await meet(a, b)
            if x.mode == .full && y.mode == .full { return }
        }
    }

    static func texts(_ device: Device) async -> [String] {
        await device.store.allRecords().map(\.stableText)
    }

    @Test func aDeviceJoinsWithTheQRCodeAndPIN() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B"])
        let (a, b) = (devices[0], devices[1])
        let aIn = await a.careCircle.isMember
        let bIn = await b.careCircle.isMember
        #expect(aIn && bIn)
        #expect(
            await a.careCircle.membership?.careCircleId == b.careCircle.membership?.careCircleId)
        try await a.store.create(type: "patient", values: ["name": .string("Fake Person")])
        try await Self.meet(a, b)
        #expect(await Self.texts(a) == Self.texts(b))
        #expect(await b.careCircle.devices().count == 2)
        #expect(await b.store.records(ofType: "patient").count == 1)
    }

    @Test func aWrongPINThreeTimesVoidsTheInvite() async throws {
        let a = try await Self.device("Fake A")
        let b = try await Self.device("Fake B")
        try await a.careCircle.create(name: "Fake A", platform: "iphone")
        let (invite, pin) = try await a.careCircle.makeInvite()
        let wrong = pin == "000000" ? "111111" : "000000"
        for attempt in 1...3 {
            let request = try await b.careCircle.requestJoin(
                invite: invite, pin: wrong, name: "Fake B", platform: "iphone")
            await #expect(throws: attempt < 3 ? SyncError.wrongPIN : SyncError.wrongPIN) {
                _ = try await a.careCircle.acceptJoin(request)
            }
        }
        let late = try await b.careCircle.requestJoin(
            invite: invite, pin: pin, name: "Fake B", platform: "iphone")
        await #expect(throws: SyncError.inviteVoid) { _ = try await a.careCircle.acceptJoin(late) }
    }

    @Test func threeDevicesConvergeInAnyOrder() async throws {
        let orders: [[(Int, Int)]] = [
            [(0, 1), (1, 2), (0, 2), (0, 1)],
            [(2, 1), (0, 2), (1, 0), (2, 1)],
            [(1, 2), (2, 0), (0, 1), (1, 2)],
        ]
        var finals: [[String]] = []
        for order in orders {
            let devices = try await Self.careCircle(["Fake A", "Fake B", "Fake C"])
            // Everyone learns the Care Circle first.
            try await Self.meet(devices[0], devices[1])
            try await Self.meet(devices[0], devices[2])
            // The same edits on each run, made before anyone meets.
            let shared = try await devices[0].store.create(
                type: "seizure", id: "s1", values: ["notes": .string("Fake one")])
            try await Self.meet(devices[0], devices[1])
            try await Self.meet(devices[0], devices[2])
            try await devices[1].store.update(
                type: "seizure", id: shared.id, changes: ["notes": .string("Fake from B")])
            try await devices[2].store.update(
                type: "seizure", id: shared.id, changes: ["quickNotes": .string("Fake from C")])
            try await devices[2].store.create(
                type: "wellbeingEntry", id: "w1", values: ["moodCode": .string("fake")])
            try await devices[0].store.delete(type: "seizure", id: shared.id)
            for (x, y) in order { try await Self.meet(devices[x], devices[y]) }
            let a = await Self.texts(devices[0])
            #expect(a == (await Self.texts(devices[1])))
            #expect(a == (await Self.texts(devices[2])))
            let seizure = try #require(await devices[1].store.record(type: "seizure", id: "s1"))
            #expect(seizure.isDeleted)
            #expect(seizure.fields["notes"]?.value == .string("Fake from B"))
            #expect(seizure.fields["quickNotes"]?.value == .string("Fake from C"))
            finals.append(
                await devices[0].store.allRecords().filter { $0.type == "wellbeingEntry" }.map(\.id)
            )
        }
        #expect(finals.allSatisfy { $0 == ["w1"] })
    }

    @Test func meetingTwiceSendsNothingNew() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B"])
        try await devices[0].store.create(type: "patient", values: ["name": .string("Fake")])
        try await Self.meet(devices[0], devices[1])
        let (again, other) = try await Self.meet(devices[0], devices[1])
        #expect(again.sent == 0 && other.sent == 0)
        #expect(again.changed == 0 && other.changed == 0)
    }

    @Test func aRemovedDeviceGetsNothingNew() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B", "Fake C"])
        let (a, b, c) = (devices[0], devices[1], devices[2])
        try await Self.meet(a, b)
        try await Self.meet(a, c)
        try await Self.meet(b, c)
        try await a.careCircle.remove(c.careCircle.deviceId)
        #expect(await a.careCircle.membership?.epoch == 1)
        try await a.store.create(type: "seizure", id: "after", values: ["notes": .string("Fake")])

        // B is still at epoch 0: a limited session gives it the new key, then a full one.
        let (limited, _) = try await Self.meet(b, a)
        #expect(limited.mode == .limited)
        #expect(await b.careCircle.membership?.epoch == 1)
        try await Self.meetFully(b, a)
        #expect(await b.store.record(type: "seizure", id: "after") != nil)

        // C meets B: it only learns that it was removed.
        let (fromC, _) = try await Self.meet(c, b)
        #expect(fromC.mode == .limited)
        #expect(await c.careCircle.removedAtMs != nil)
        #expect(await c.store.record(type: "seizure", id: "after") == nil)
        #expect(await c.careCircle.membership?.epoch == 0)

        // C cannot bring itself back: removal ranks over any later edit.
        _ = try? await c.store.update(
            type: CareCircleTypes.device, id: c.careCircle.deviceId,
            changes: ["state": .string("active")])
        _ = try? await Self.meet(c, b)
        #expect(await b.careCircle.device(c.careCircle.deviceId)?.removed == true)
        // An update file C makes at the old epoch does not open.
        let file = try await SyncUpdate.makeFile(careCircle: c.careCircle)
        await #expect(throws: SyncError.damaged) {
            _ = try await SyncUpdate.openFile(file, careCircle: b.careCircle)
        }
    }

    @Test func anOutsiderCannotSync() async throws {
        let ours = try await Self.careCircle(["Fake A"])
        let outsider = try await Self.careCircle(["Fake X"])
        await #expect(throws: (any Error).self) { try await Self.meet(ours[0], outsider[0]) }
        await #expect(throws: (any Error).self) { try await Self.meet(outsider[0], ours[0]) }
    }

    @Test func anUnknownTypePassesThroughAndIsCounted() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B"])
        try await devices[0].store.create(type: "futureThing", values: ["x": .int(1)])
        try await Self.meet(devices[0], devices[1])
        #expect(await devices[1].store.counts().unknownTypes == 1)
    }

    @Test func aRecordWithoutDataVersionIsRefusedNotWritten() async throws {
        let device = try await Self.device("Fake A")
        guard let stamp = Stamp(wall: 1, counter: 0, node: "x") else { return }
        let old = VersionedRecord(
            id: "old", type: "seizure",
            fields: ["notes": FieldValue(value: .string("Fake"), stamp: stamp)])
        let applied = await SyncSession.apply(
            [old], refusedByMode: 0, to: device.store, myId: device.careCircle.deviceId, since: nil)
        #expect(applied.refused.count == 1)
        #expect(await device.store.record(type: "seizure", id: "old") == nil)
    }

    @Test func bothDevicesEditingTheSameFieldLeavesANote() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B"])
        let (a, b) = (devices[0], devices[1])
        try await a.store.create(type: "seizure", id: "s", values: ["notes": .string("Fake")])
        try await Self.meet(a, b)
        try await a.store.update(type: "seizure", id: "s", changes: ["notes": .string("Fake A")])
        try await Task.sleep(for: .milliseconds(5))
        try await b.store.update(type: "seizure", id: "s", changes: ["notes": .string("Fake B")])
        let (fromA, fromB) = try await Self.meet(a, b)
        #expect(fromA.conflicts.map(\.field) == ["notes"])
        #expect(fromA.conflicts.first?.keptOurs == false)
        #expect(fromB.conflicts.first?.keptOurs == true)
        #expect(
            await a.store.record(type: "seizure", id: "s")?.fields["notes"]?.value
                == .string("Fake B"))
        #expect(await a.careCircle.changesSinceMeeting(b.careCircle.deviceId) == 0)
    }

    @Test func anUpdateTravelsAsAFileAndAsQRCodes() async throws {
        let devices = try await Self.careCircle(["Fake A", "Fake B"])
        let (a, b) = (devices[0], devices[1])
        for index in 0..<40 {
            try await a.store.create(
                type: "seizure", values: ["notes": .string("Fake note number \(index)")])
        }
        let file = try await SyncUpdate.makeFile(careCircle: a.careCircle)
        let opened = try await SyncUpdate.openFile(file, careCircle: b.careCircle)
        #expect(opened.refused.isEmpty)
        #expect(await b.store.records(ofType: "seizure").count == 40)

        let fresh = [try await Self.device("Fake C")]
        try await Self.join(fresh[0], sponsor: a)
        let codes = try await SyncUpdate.makeCodes(careCircle: a.careCircle)
        var collector = SyncUpdate.Collector()
        for code in codes.reversed() {
            let added = collector.add(code)
            #expect(added)
        }
        let junk = collector.add("not a code")
        #expect(!junk)
        let sealed = try #require(collector.sealed)
        _ = try await SyncUpdate.open(sealed, careCircle: fresh[0].careCircle)
        #expect(await fresh[0].store.records(ofType: "seizure").count == 40)
    }
}
