// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import AuraSync
import Foundation
import Testing

@testable import AuraKit

/// N16 and N9 on the app model: making a household in memory (no network), its choices, the
/// Watch's detection outcome and heart rate kept on the phone. Fake data only.
@MainActor
struct AuraHouseholdTests {
    private func model() async throws -> AuraAppModel {
        let app = AuraAppModel.preview(seeded: false)
        for _ in 0..<500 where app.patientId.isEmpty || app.household == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        return app
    }

    @Test func makingAHouseholdListsThisDevice() async throws {
        let app = try await model()
        let household = try #require(app.household)
        #expect(household.phase == .none)
        let problem = await household.create(name: "  Test iPhone  ", choices: HouseholdChoices())
        #expect(problem == nil)
        #expect(household.phase == .member)
        #expect(household.devices.count == 1)
        #expect(household.me?.name == "Test iPhone")
        #expect(household.others.isEmpty)
    }

    /// One answer to "Who uses this device?": the wizard's goes into a new Care Circle, and comes
    /// back when the device leaves it (first-launch review).
    @Test func whoUsesThisDeviceGoesIntoTheCircleAndBack() async throws {
        let app = try await model()
        let household = try #require(app.household)
        let sam = app.patientId
        #expect(await app.setSetting("selfPatient", .string(sam)))
        _ = await household.create(name: "Test iPhone", choices: HouseholdChoices())
        #expect(await app.carryWhoUsesIntoCircle())
        #expect(household.myPeople == [sam])
        #expect(app.simpleRecording(for: sam))
        await app.setSetting("selfPatient", .string(""))
        await app.leaveCareCircle()
        #expect(household.phase == .none)
        #expect(app.settings.string("selfPatient") == sam)
    }

    /// In a Care Circle no first person is made: a device holding no one says so and records for
    /// no one (care-circle.md rule 20).
    @Test func aCircleDeviceHoldingNoOneRecordsForNoOne() async throws {
        let app = AuraAppModel.preview(seeded: false, firstLaunch: true)
        for _ in 0..<500 where app.patientId.isEmpty || app.household == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        let household = try #require(app.household)
        _ = await household.create(name: "Test iPhone", choices: HouseholdChoices())
        await app.householdChanged()
        #expect(app.patients.isEmpty)
        #expect(app.holdsNoOne)
        app.start()
        #expect(app.controller?.session == nil)
        #expect(!app.unfinishedSetUp)
    }

    @Test func choicesAreOffUntilTurnedOn() async throws {
        let app = try await model()
        let household = try #require(app.household)
        _ = await household.create(name: "Test iPad", choices: HouseholdChoices())
        #expect(!household.choices.relayOn)
        #expect(!household.choices.namesInAlerts)
        #expect(!household.choices.alertLocation)
        var on = household.choices
        on.namesInAlerts = true
        await household.setChoices(on)
        #expect(household.choices.namesInAlerts)
    }

    @Test func leavingKeepsEveryRecord() async throws {
        let app = try await model()
        let household = try #require(app.household)
        _ = await household.create(name: "Test iPhone", choices: HouseholdChoices())
        let store = try #require(app.recordStore)
        let before = await store.allRecords().count
        await household.leave()
        #expect(household.phase == .none)
        #expect(await store.allRecords().count >= before)
    }

    @Test func aDetectionOutcomeIsKeptOnce() async throws {
        let app = try await model()
        let message = AuraWatchDetectionMessage(
            id: "det-1", atMs: 1_780_000_060_000, onsetMs: 1_780_000_000_000, outcome: "cancelled",
            recordingId: nil, patientId: app.patientId, detector: "rule-1")
        let copy = try #require(AuraWatchDetectionMessage(userInfo: message.userInfo))
        #expect(copy == message)
        await app.receiveWatchDetection(copy)
        await app.receiveWatchDetection(copy)
        let store = try #require(app.recordStore)
        let record = try #require(await store.record(type: "detectionEvent", id: "det-1"))
        #expect(record.fields["outcome"]?.value == .string("cancelled"))
        #expect(record.fields["recordingId"]?.value == .null)
    }

    @Test func heartRateTravelsWithTheWatchMessage() throws {
        let samples = [HeartRateSample(second: 0, bpm: 72), HeartRateSample(second: 5, bpm: 101)]
        let message = AuraWatchRecordingMessage(recordingId: "r1", events: [], heartRate: samples)
        let copy = try #require(AuraWatchRecordingMessage(userInfo: message.userInfo))
        #expect(copy.heartRate == samples)
    }
}
