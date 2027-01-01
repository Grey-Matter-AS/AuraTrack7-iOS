// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraKit

/// The watch's wearer and the explicit send to iPhone (D-32 Part 0, docs/spec/sharing.md rules
/// 13–15). Fake recordings and names only.
@Suite("Watch wearer and send")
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

    // MARK: Rule 13: the wearer

    @Test func theWearerIsStoredAsACode() {
        #expect(AuraWatchWearer(code: "carer") == .caregiver)
        #expect(AuraWatchWearer(code: "p1") == .person("p1"))
        #expect(AuraWatchWearer(code: "") == nil)
        var settings = AuraWatchSettings()
        #expect(settings.wearer == nil)
        #expect(settings.sendChoice == nil)
        settings.wearer = .person("p2")
        #expect(settings.wearerCode == "p2")
    }

    @Test func aWearerWhoLeftTheHouseholdIsAskedForAgain() {
        #expect(AuraWatchSharing.wearer(.person("p1"), in: people) == .person("p1"))
        #expect(AuraWatchSharing.wearer(.person("gone"), in: people) == nil)
        #expect(AuraWatchSharing.wearer(.caregiver, in: people) == .caregiver)
        // Before the iPhone has told the watch who is in the household, the choice stays.
        #expect(AuraWatchSharing.wearer(.person("p1"), in: []) == .person("p1"))
    }

    // MARK: Rule 14: heart rate and Automatic Recording only for the wearer

    @Test func heartRateIsKeptOnlyOnTheWearersOwnRecordings() {
        #expect(AuraWatchSharing.keepsHeartRate(wearer: .person("p1"), patientId: "p1"))
        #expect(!AuraWatchSharing.keepsHeartRate(wearer: .person("p2"), patientId: "p1"))
        #expect(!AuraWatchSharing.keepsHeartRate(wearer: .caregiver, patientId: "p1"))
        #expect(!AuraWatchSharing.keepsHeartRate(wearer: nil, patientId: "p1"))
        #expect(!AuraWatchSharing.keepsHeartRate(wearer: .person(""), patientId: ""))
    }

    @Test func automaticRecordingIsOfferedOnlyToTheWearer() {
        #expect(AuraWatchSharing.offersAutomaticRecording(wearer: .person("p1"), patientId: "p1"))
        #expect(!AuraWatchSharing.offersAutomaticRecording(wearer: .caregiver, patientId: "p1"))
        #expect(!AuraWatchSharing.offersAutomaticRecording(wearer: nil, patientId: "p1"))
        #expect(
            !AuraWatchSharing.offersAutomaticRecording(wearer: .person("p2"), patientId: "p1"))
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
