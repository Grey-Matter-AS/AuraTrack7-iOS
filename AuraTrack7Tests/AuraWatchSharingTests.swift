// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraKit

/// Who the watch belongs to (D-35, care-circle.md rule 19) and the explicit send to iPhone
/// (sharing.md rule 15). Fake recordings and names only.
@Suite("Watch owner and send")
struct AuraWatchSharingTests {
    private let people = [
        AuraWatchPerson(id: "p1", name: "Test Person"),
        AuraWatchPerson(id: "p2", name: "Second Person"),
    ]

    private func kept(_ id: String, startMs: Int64, ended: Bool, released: Bool)
        -> AuraWatchKeptRecording
    {
        var events = [
            RecordingEvent(
                id: "\(id)-s", atMs: startMs,
                kind: .start(
                    seizureId: id, patientId: "p1", recordedBy: .carer, timeZone: "Europe/Oslo"))
        ]
        if ended {
            events.append(RecordingEvent(id: "\(id)-c", atMs: startMs + 60_000, kind: .cancel))
        }
        return AuraWatchKeptRecording(
            message: AuraWatchRecordingMessage(recordingId: id, events: events),
            released: released)
    }

    // MARK: D-35: the watch belongs to its iPhone's person (care-circle.md rule 19)

    @Test func heartRateIsKeptOnlyOnAnOwnWatchForItsOwner() {
        #expect(AuraWatchSharing.keepsHeartRate(owner: "p1", patientId: "p1"))
        // Story 7: the owner's watch recording her child keeps none.
        #expect(!AuraWatchSharing.keepsHeartRate(owner: "p1", patientId: "p2"))
        // Story 3 and 4: a Caregiver watch keeps none.
        #expect(!AuraWatchSharing.keepsHeartRate(owner: nil, patientId: "p1"))
        #expect(!AuraWatchSharing.keepsHeartRate(owner: "", patientId: ""))
        #expect(AuraWatchSharing.recordedBy(owner: "p1", patientId: "p1") == .person)
        #expect(AuraWatchSharing.recordedBy(owner: nil, patientId: "p1") == .carer)
    }

    @Test func automaticRecordingIsOfferedOnlyOnAnOwnWatch() {
        #expect(AuraWatchSharing.offersAutomaticRecording(owner: "p1"))
        #expect(!AuraWatchSharing.offersAutomaticRecording(owner: nil))
        #expect(!AuraWatchSharing.offersAutomaticRecording(owner: ""))
    }

    /// Story 3: one Start per person on a Caregiver's watch; story 7: the owner first.
    @Test func startsArePerPersonWithTheOwnerFirst() {
        let caregiver = AuraWatchContext(people: people)
        #expect(AuraWatchSharing.starts(caregiver).map(\.id) == ["p1", "p2"])
        let lena = AuraWatchContext(owner: "p2", people: people)
        #expect(AuraWatchSharing.starts(lena).map(\.id) == ["p2", "p1"])
        #expect(AuraWatchSharing.starts(AuraWatchContext()).isEmpty)
    }

    /// A Start from outside the app always starts (D-20): for the owner, the only person, or
    /// (with several to choose from) whoever the iPhone records for.
    @Test func aQuickStartAlwaysStarts() {
        let owned = AuraWatchContext(owner: "p2", people: people)
        #expect(AuraWatchSharing.quickStartPerson(owned) == "p2")
        #expect(AuraWatchSharing.quickStartPerson(AuraWatchContext(people: [people[0]])) == "p1")
        #expect(AuraWatchSharing.quickStartPerson(AuraWatchContext(people: people)) == "")
    }

    /// Each person's own plan goes to the watch; someone it has not heard of gets the standard one.
    @Test func eachPersonHasTheirPlanOnTheWatch() {
        let context = AuraWatchContext(
            people: [AuraWatchPerson(id: "p1", name: "A", alertMinutes: 3), people[1]])
        #expect(context.settings(for: "p1").emergencyAlertMinutes == 3)
        #expect(context.settings(for: "p2").emergencyAlertMinutes == 5)
        #expect(context.settings(for: "nobody").emergencyAlertMinutes == 5)
        let back = AuraWatchContext(applicationContext: context.applicationContext)
        #expect(back == context)
    }

    // MARK: Rule 15: the send choice

    @Test func aRecordingLeavesAtOnceOnlyWithSendAutomatically() {
        #expect(AuraWatchSharing.sendsAtOnce(.automatic))
        #expect(!AuraWatchSharing.sendsAtOnce(.whenIChoose))
        // Nothing pre-selected: before anyone chose, it waits on the watch.
        #expect(!AuraWatchSharing.sendsAtOnce(nil))
    }

    @Test func notSentYetListsFinishedHeldRecordingsOldestFirst() {
        let list = AuraWatchSharing.notSentYet([
            kept("b", startMs: 2_000_000, ended: true, released: false),
            kept("a", startMs: 1_000_000, ended: true, released: false),
            kept("sent", startMs: 3_000_000, ended: true, released: true),
            kept("running", startMs: 4_000_000, ended: false, released: false),
        ])
        #expect(list.map(\.id) == ["a", "b"])
    }

    @Test func onlyWhatTheIPhoneSavedIsLetGo() {
        let items = [
            kept("a", startMs: 1_000_000, ended: true, released: true),
            kept("b", startMs: 2_000_000, ended: true, released: false),
            kept("running", startMs: 3_000_000, ended: false, released: true),
        ]
        #expect(AuraWatchSharing.releasable(items, saved: ["a", "running"]) == ["a"])
        #expect(AuraWatchSharing.releasable(items, saved: []).isEmpty)
    }

    @Test func aKeptRecordingComesBackTheSameFromItsFile() throws {
        var item = kept("r1", startMs: 1_780_000_000_000, ended: true, released: false)
        item.message.heartRate = [HeartRateSample(second: 5, bpm: 90)]
        let back = try #require(AuraWatchKeptRecording(json: item.json))
        #expect(back == item)
        item.released = true
        #expect(AuraWatchKeptRecording(json: item.json)?.released == true)
    }

    @Test func aKeptFileWithAnUnreadableEventIsNotHalfRead() {
        let json = AuraJSON.object([
            "recordingId": .string("r1"),
            "events": .array([.object(["id": .string("x"), "kind": .string("a_newer_kind")])]),
            "released": .bool(true),
        ])
        #expect(AuraWatchKeptRecording(json: json) == nil)
    }

    // MARK: Alerts always go (rules 15, 25)

    @Test func theAlertMessageCarriesOnlyStartAndEnd() throws {
        let started = AuraWatchAlertMessage(
            recordingId: "r1", patientId: "p1", startMs: 1_780_000_000_000)
        #expect(Set(started.userInfo.keys) == ["kind", "recordingId", "patientId", "start"])
        #expect(AuraWatchAlertMessage(userInfo: started.userInfo) == started)
        #expect(started.session.status == .running)

        let ended = AuraWatchAlertMessage(
            recordingId: "r1", patientId: "p1", startMs: 1_780_000_000_000,
            endedAtMs: 1_780_000_120_000)
        let back = try #require(AuraWatchAlertMessage(userInfo: ended.userInfo))
        #expect(back == ended)
        #expect(back.session.status == .finished)
        #expect(back.session.endedAtMs == 1_780_000_120_000)
        #expect(back.session.quickNotes.isEmpty && back.session.symptoms.isEmpty)

        // End Seizure on the Watch while recovery is timed (C2): the end of the seizure travels.
        let recovering = AuraWatchAlertMessage(
            recordingId: "r1", patientId: "p1", startMs: 1_780_000_000_000,
            seizureEndMs: 1_780_000_090_000)
        let again = try #require(AuraWatchAlertMessage(userInfo: recovering.userInfo))
        #expect(again == recovering)
        #expect(again.session.status == .running)
        #expect(again.session.seizureEndMs == 1_780_000_090_000)
    }

    @Test func anAlertMessageIsNotARecording() {
        let alert = AuraWatchAlertMessage(recordingId: "r1", patientId: "p1", startMs: 1)
        #expect(AuraWatchRecordingMessage(userInfo: alert.userInfo) == nil)
        #expect(AuraWatchDetectionMessage(userInfo: alert.userInfo) == nil)
        #expect(AuraWatchAlertMessage(userInfo: ["kind": "aura.watch.recording"]) == nil)
    }

    @Test func aHeldAutomaticRecordingOutcomeComesBackTheSame() throws {
        let message = AuraWatchDetectionMessage(
            id: "d1", atMs: 1_780_000_000_000, onsetMs: 1_779_999_990_000, outcome: "cancelled",
            recordingId: nil, patientId: "p1", detector: "rules-1")
        let back = try #require(
            AuraWatchDetectionMessage(stored: .object(message.storedFields)))
        #expect(back == message)
    }
}
