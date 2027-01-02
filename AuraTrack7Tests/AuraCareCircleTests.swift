// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import AuraSync
import Foundation
import Testing

@testable import AuraKit

/// N16 and N9 on the app model: making a Care Circle in memory (no network), its choices, the
/// Watch's detection outcome and heart rate kept on the phone. Fake data only.
@MainActor
struct AuraCareCircleTests {
    private func model() async throws -> AuraAppModel {
        let app = await AuraAppModel.ready(seeded: false)
        return app
    }

    /// There is always a Care Circle (D-35, story 1): the first launch makes one of this device
    /// alone, without asking about sharing.
    @Test func theFirstLaunchMakesACircleOfThisDevice() async throws {
        let app = await AuraAppModel.ready(seeded: false, firstLaunch: true)
        let careCircle = try #require(app.careCircle)
        #expect(careCircle.phase == .member)
        #expect(careCircle.devices.count == 1)
        #expect(careCircle.isAlone)
        #expect(careCircle.others.isEmpty)
    }

    /// A circle of this device alone still records before set-up: Start works for the reserved
    /// first person, and nothing says the device holds no one.
    @Test func aCircleOfOneRecordsBeforeSetUp() async throws {
        let app = await AuraAppModel.ready(seeded: false, firstLaunch: true)
        #expect(!app.holdsNoOne)
        #expect(app.patientId == app.reservedPersonId)
        app.start()
        #expect(app.controller?.session != nil)
    }

    /// Belongs To survives leaving (D-35): the new circle of this device alone keeps the same
    /// own patient, so it still reads their Health and records as them.
    @Test func leavingKeepsWhoTheDeviceBelongsTo() async throws {
        let app = try await model()
        let careCircle = try #require(app.careCircle)
        let sam = app.patientId
        #expect(await careCircle.useThisDevice(for: sam) == nil)
        #expect(await careCircle.setUpCare(for: sam, canConsent: true, caregivers: []) == nil)
        #expect(app.ownPatientHere == sam)
        await app.leaveCareCircle()
        #expect(careCircle.phase == .member)
        #expect(careCircle.myPeople == [sam])
        #expect(app.ownPatientHere == sam)
    }

    /// Finish Setting Up Care (2027-01-02): the wizard's answers, run again later, make this
    /// device the Caregiver's and link them to the child, with the consent answer kept.
    @Test func theWizardsCareAnswersCanBeFinishedLater() async throws {
        let app = try await model()
        let careCircle = try #require(app.careCircle)
        let child = app.patientId
        #expect(
            await careCircle.setUpFromWizard(
                patient: child, firstLaunch: true, forSelf: false, ownName: "Parent Example",
                canConsent: false) == nil)
        let parent = try #require(careCircle.myPeople.first)
        #expect(careCircle.caregiverName(parent) == "Parent Example")
        #expect(careCircle.care(of: child)?.caregivers == [parent])
        #expect(careCircle.care(of: child)?.canConsent == false)
        #expect(app.ownPatientHere == nil)
    }

    /// Alone in the circle, Sync Now does not spin: it says another device is needed.
    @Test func syncAloneSaysWhyInsteadOfSpinning() async throws {
        let app = await AuraAppModel.ready(seeded: false, firstLaunch: true)
        let careCircle = try #require(app.careCircle)
        #expect(!careCircle.hasOtherDevices)
        await careCircle.search(for: 60)
        #expect(!careCircle.searching)
    }

    /// A Caregiver device never reads Health, even when the setting is on (D-35, rule 19a).
    @Test func aCaregiverDeviceNeverReadsHealth() async throws {
        let app = try await model()
        let careCircle = try #require(app.careCircle)
        let sam = app.patientId
        #expect(
            await careCircle.addCaregiver(name: "Dad Example", caringFor: [], usesThisDevice: true)
                == nil)
        let dad = try #require(careCircle.myPeople.first)
        #expect(await careCircle.setUpCare(for: sam, canConsent: false, caregivers: [dad]) == nil)
        #expect(await app.setSetting("readsHealth", .bool(true)))
        #expect(app.ownPatientHere == nil)
        #expect(!app.readsHealthForThisPerson)
        #expect(app.recordedBy == .carer)
    }

    @Test func choicesAreOffUntilTurnedOn() async throws {
        let app = try await model()
        let careCircle = try #require(app.careCircle)
        #expect(!careCircle.choices.relayOn)
        #expect(!careCircle.choices.namesInAlerts)
        #expect(!careCircle.choices.alertLocation)
        var on = careCircle.choices
        on.namesInAlerts = true
        await careCircle.setChoices(on)
        #expect(careCircle.choices.namesInAlerts)
    }

    @Test func leavingKeepsEveryRecord() async throws {
        let app = try await model()
        let careCircle = try #require(app.careCircle)
        let store = try #require(app.recordStore)
        let people = await store.patients().count
        let seizures = await store.records(ofType: "seizure").count
        await careCircle.leave()
        // A circle of its own starts at once; every person and record stays.
        #expect(careCircle.phase == .member)
        #expect(await store.patients().count == people)
        #expect(await store.records(ofType: "seizure").count == seizures)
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
