// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// D-34: devices of a Care Circle must hold the same data version. If they differ, nothing is
/// exchanged, relay alerts between them stop, and both say which device needs the update. It
/// ends by itself once they match. Fake data only.
struct DataVersionTests {
    struct Kept {
        let name: String
        let store: RecordStore
        let vault: MemoryVaultStorage
        let careCircle: CareCircle

        var device: CircleMembershipTests.Device {
            CircleMembershipTests.Device(name: name, store: store, careCircle: careCircle)
        }

        /// The same device after an update of the app to another data version.
        func updated(to version: Int) async throws -> Kept {
            Kept(
                name: name, store: store, vault: vault,
                careCircle: try await CareCircle(store: store, vault: vault, dataVersion: version))
        }
    }

    private func kept(_ name: String) async throws -> Kept {
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
        let vault = MemoryVaultStorage()
        return Kept(
            name: name, store: store, vault: vault,
            careCircle: try await CareCircle(store: store, vault: vault))
    }

    /// Two devices of one Care Circle that have met once, with push addresses for relay alerts.
    private func circle() async throws -> (Kept, Kept) {
        let a = try await kept("Fake A")
        let b = try await kept("Fake B")
        try await a.careCircle.create(name: a.name, platform: "iphone")
        try await CircleMembershipTests.join(b.device, sponsor: a.device)
        try await CircleMembershipTests.meet(a.device, b.device)
        for device in [a, b] {
            try await device.careCircle.updateDevice(device.careCircle.deviceId) {
                $0.pushAddress = "fake-address-\($0.name)"
                $0.pushSecret = Relay.makeSecret()
            }
        }
        try await CircleMembershipTests.meet(a.device, b.device)
        return (a, b)
    }

    private func alert(from kit: AlertKit) -> AlertContent {
        AlertContent(
            kind: .started, from: kit.deviceId, recordingId: "r1", personId: "p1", name: nil,
            startMs: 1_767_225_600_000, alertAtMs: 1_767_225_900_000, sentMs: 1_767_225_600_000,
            place: nil)
    }

    @Test func theSameVersionSyncsAndHasNoPause() async throws {
        let (a, b) = try await circle()
        #expect(await a.careCircle.versionPauses.isEmpty)
        #expect(await b.careCircle.versionPauses.isEmpty)
        let kit = try #require(await AlertKit.make(careCircle: a.careCircle))
        #expect(try Relay.requests(for: alert(from: kit), kit: kit).first?.items.count == 1)
    }

    @Test func aNewerDeviceAndAnOlderOneExchangeNothingAndBothSayWhoNeedsTheUpdate() async throws {
        let (a, oldB) = try await circle()
        let b = try await oldB.updated(to: AuraData.version + 1)
        try await b.store.create(type: "patient", values: ["name": .string("Fake Person")])

        let (one, two) = MemoryChannel.pair()
        async let first = Result {
            try await SyncSession.run(careCircle: a.careCircle, channel: one, initiator: true)
        }
        async let second = Result {
            try await SyncSession.run(careCircle: b.careCircle, channel: two, initiator: false)
        }
        let (x, y) = await (first, second)
        #expect(throws: SyncError.dataVersionDiffers(peerIsNewer: true)) { try x.get() }
        #expect(throws: SyncError.dataVersionDiffers(peerIsNewer: false)) { try y.get() }

        // Nothing was exchanged: the older device has not taken in the newer one's record.
        #expect(await a.store.records(ofType: "patient").isEmpty)

        // The older device knows it needs the update; the newer one names the older device.
        #expect(await a.careCircle.needsUpdate)
        #expect(await a.careCircle.versionPauses.first?.deviceId == b.careCircle.deviceId)
        #expect(await !b.careCircle.needsUpdate)
        #expect(await b.careCircle.versionPauses.first?.name == "Fake A")
    }

    @Test func relayAlertsStopBothWaysWhileVersionsDiffer() async throws {
        let (a, oldB) = try await circle()
        let b = try await oldB.updated(to: AuraData.version + 1)
        let (one, two) = MemoryChannel.pair()
        async let first = Result {
            try await SyncSession.run(careCircle: a.careCircle, channel: one, initiator: true)
        }
        async let second = Result {
            try await SyncSession.run(careCircle: b.careCircle, channel: two, initiator: false)
        }
        _ = await (first, second)

        // The older device sends no relay alert at all; the newer one sends none to it.
        let older = try #require(await AlertKit.make(careCircle: a.careCircle))
        let newer = try #require(await AlertKit.make(careCircle: b.careCircle))
        #expect(older.needsUpdate == true)
        #expect(try Relay.requests(for: alert(from: older), kit: older).isEmpty)
        #expect(newer.paused == [a.careCircle.deviceId])
        #expect(try Relay.requests(for: alert(from: newer), kit: newer).isEmpty)
    }

    @Test func updatingTheOlderDeviceEndsThePauseAndSyncGoesOn() async throws {
        let (oldA, oldB) = try await circle()
        let b = try await oldB.updated(to: AuraData.version + 1)
        let (one, two) = MemoryChannel.pair()
        async let first = Result {
            try await SyncSession.run(careCircle: oldA.careCircle, channel: one, initiator: true)
        }
        async let second = Result {
            try await SyncSession.run(careCircle: b.careCircle, channel: two, initiator: false)
        }
        _ = await (first, second)
        #expect(await oldA.careCircle.needsUpdate)

        // The app on A is updated: its own pause ends at once, before the devices meet.
        let a = try await oldA.updated(to: AuraData.version + 1)
        #expect(await !a.careCircle.needsUpdate)
        // B's pause ends when they meet with the same version, and records flow again.
        try await b.store.create(type: "patient", values: ["name": .string("Fake Person")])
        try await CircleMembershipTests.meet(a.device, b.device)
        #expect(await b.careCircle.versionPauses.isEmpty)
        #expect(await a.store.records(ofType: "patient").count == 1)
        let kit = try #require(await AlertKit.make(careCircle: b.careCircle))
        #expect(try Relay.requests(for: alert(from: kit), kit: kit).first?.items.count == 1)
    }

    @Test func thePauseIsKeptWhenTheAppIsClosedAndOpenedAgain() async throws {
        let (a, oldB) = try await circle()
        let b = try await oldB.updated(to: AuraData.version + 1)
        let (one, two) = MemoryChannel.pair()
        async let first = Result {
            try await SyncSession.run(careCircle: a.careCircle, channel: one, initiator: true)
        }
        async let second = Result {
            try await SyncSession.run(careCircle: b.careCircle, channel: two, initiator: false)
        }
        _ = await (first, second)
        // Opened again without an update: still paused on both sides.
        let reopenedA = try await a.updated(to: AuraData.version)
        let reopenedB = try await b.updated(to: AuraData.version + 1)
        #expect(await reopenedA.careCircle.needsUpdate)
        #expect(await reopenedB.careCircle.versionPauses.count == 1)
    }
}
