// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// N16c S3: copies leave a device once it is unlinked and a deciding device holds them
/// (sharing.md rules 20, 22). The only copy is never removed. Fake data only.
struct CareTidyTests {
    typealias Sync = CareSyncTests

    @Test func steppingDownRemovesTheCaregiversCopies() async throws {
        let devices = try await Sync.circle(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        let seizure = try await Sync.addSeizure(mum)
        try await CircleMembershipTests.meetFully(mum, dad)
        #expect(await Sync.holds(dad, "seizure", seizure))
        try await dad.careCircle.unlink(Sync.person(dad), from: "p1")
        try await CircleMembershipTests.meetFully(dad, mum)
        #expect(await !Sync.holds(dad, "seizure", seizure))
        #expect(await !Sync.holds(dad, "patient", "p1"))
        #expect(await Sync.holds(mum, "seizure", seizure))
    }

    @Test func aCaregiversOwnRecordingWaitsUntilItReachesHome() async throws {
        let devices = try await Sync.circle(["mum", "dad"])
        let (mum, dad) = (devices[0], devices[1])
        try await mum.careCircle.link([Sync.person(dad)], to: "p1")
        try await CircleMembershipTests.meetFully(mum, dad)
        let seizure = try await Sync.addSeizure(dad)
        try await dad.careCircle.unlink(Sync.person(dad), from: "p1")
        let waiting = try await dad.careCircle.tidy()
        #expect(waiting.waiting["p1", default: 0] >= 1)
        #expect(await Sync.holds(dad, "seizure", seizure))
        try await CircleMembershipTests.meetFully(dad, mum)
        #expect(await Sync.holds(mum, "seizure", seizure))
        #expect(await !Sync.holds(dad, "seizure", seizure))
    }

    @Test func aDecidingDeviceAndAPatientNotSetUpAreNeverTidied() async throws {
        let devices = try await Sync.circle(["mum", "gran"])
        let (mum, gran) = (devices[0], devices[1])
        try await Sync.addSeizure(mum)
        try await Sync.addPatient(gran, "p9")
        try await Sync.addSeizure(gran, person: "p9")
        try await CircleMembershipTests.meetFully(mum, gran)
        #expect(try await mum.careCircle.tidy().removed == 0)
        #expect(await Sync.holds(gran, "patient", "p9"))
        #expect(await Sync.holds(mum, "patient", "p9"))
    }
}
