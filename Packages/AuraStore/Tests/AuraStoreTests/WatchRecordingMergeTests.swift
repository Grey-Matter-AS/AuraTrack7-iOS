// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// A Watch recording reaching the phone intact in every order of events (N9 part 1, "done
/// when"): all at once, step by step, late, twice, out of order, after the phone opened, and
/// never taken over by the phone's own crash recovery while the Watch is timing it.
@MainActor
struct WatchRecordingMergeTests {
    static let start: Int64 = 1_780_000_000_000

    private func makeStore(now: Int64 = start + 600_000) throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { now })
    }

    /// Start, End aura at 30 s, End seizure at 90 s, Back to usual self at 300 s.
    private var events: [RecordingEvent] {
        [
            RecordingEvent(
                id: "w1", atMs: Self.start,
                kind: .start(
                    seizureId: "r1", patientId: "p1", recordedBy: .carer,
                    timeZone: "Europe/Oslo")),
            RecordingEvent(id: "w2", atMs: Self.start + 30_000, kind: .endAura(late: false)),
            RecordingEvent(id: "w3", atMs: Self.start + 90_000, kind: .endSeizure(late: false)),
            RecordingEvent(id: "w4", atMs: Self.start + 300_000, kind: .backToNormal(late: false)),
        ]
    }

    private func phases(_ store: RecordStore) async throws -> SeizurePhases {
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        return try #require(SeizureRecordMapper.phases(of: record))
    }

    private let expected = SeizurePhases(
        startMs: start, auraEndMs: start + 30_000, seizureEndMs: start + 90_000,
        recoveryEndMs: start + 300_000)

    @Test func allAtOnce() async throws {
        let store = try makeStore()
        let result = try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        #expect(result?.added == 4)
        #expect(try await phases(store) == expected)
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        #expect(record.fields["recordedOnWatch"]?.value == .bool(true))
        #expect(record.fields["status"]?.value == .string("recorded"))
    }

    /// Heart rate (N9, D-28): each message carries every sample so far; the longer list is kept,
    /// a shorter or repeated one changes nothing, and the phases are untouched.
    @Test func heartRateIsKeptAndNeverShrinks() async throws {
        let store = try makeStore()
        let two = [HeartRateSample(second: 5, bpm: 80), HeartRateSample(second: 10, bpm: 96)]
        let three = two + [HeartRateSample(second: 15, bpm: 110)]
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(2)), patientId: "p1", heartRate: two)
        try await store.mergeWatchRecording(
            id: "r1", events: events, patientId: "p1", heartRate: three)
        try await store.mergeWatchRecording(
            id: "r1", events: events, patientId: "p1", heartRate: two)
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        #expect(HeartRateSample.samples(in: record.fields["heartRate"]?.value) == three)
        #expect(try await phases(store) == expected)
    }

    /// A Start made by a detection is marked `detected` on every replay (detection.md rule 9).
    @Test func detectedStartIsMarked() async throws {
        let store = try makeStore()
        var detected = events
        detected[0] = RecordingEvent(
            id: SeizureRecordMapper.detectedStartPrefix + "w1", atMs: Self.start,
            kind: events[0].kind)
        try await store.mergeWatchRecording(
            id: "r1", events: Array(detected.prefix(2)), patientId: "p1")
        try await store.mergeWatchRecording(id: "r1", events: detected, patientId: "p1")
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        let start = record.fields["phases"]?.value.objectValue?["start"]?.objectValue
        #expect(start?["source"] == .string(PhaseSource.detected))
        #expect(try await phases(store) == expected)
    }

    @Test func stepByStepAsTheWatchSendsThem() async throws {
        let store = try makeStore()
        for count in 1...4 {
            try await store.mergeWatchRecording(
                id: "r1", events: Array(events.prefix(count)), patientId: "p1")
        }
        #expect(try await phases(store) == expected)
        #expect(await store.records(ofType: "seizure").count == 1)
    }

    @Test func outOfOrderAndTwice() async throws {
        let store = try makeStore()
        // The last message first, then the earlier ones, then the last again.
        try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(2)), patientId: "p1")
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(1)), patientId: "p1")
        let again = try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        #expect(again?.added == 0)
        #expect(try await phases(store) == expected)
    }

    @Test func eventsInAnyOrderInsideOneMessage() async throws {
        let store = try makeStore()
        try await store.mergeWatchRecording(
            id: "r1", events: events.reversed(), patientId: "p1")
        #expect(try await phases(store) == expected)
    }

    @Test func aMarkWithoutItsStartWritesNothingYet() async throws {
        let store = try makeStore()
        let result = try await store.mergeWatchRecording(
            id: "r1", events: [events[2]], patientId: "p1")
        #expect(result == nil)
        #expect(await store.records(ofType: "seizure").isEmpty)
        // When the Start arrives (with the rest), the recording is whole.
        try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        #expect(try await phases(store) == expected)
    }

    @Test func theWatchWithoutAPersonGetsThePhonesPerson() async throws {
        let store = try makeStore()
        var mine = events
        mine[0] = RecordingEvent(
            id: "w1", atMs: Self.start,
            kind: .start(
                seizureId: "r1", patientId: "", recordedBy: .carer, timeZone: "Europe/Oslo"))
        try await store.mergeWatchRecording(id: "r1", events: mine, patientId: "p9")
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        #expect(record.fields["patientId"]?.value == .string("p9"))
    }

    @Test func aDeletedRecordingIsNotBroughtBack() async throws {
        let store = try makeStore()
        try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        try await store.delete(type: "seizure", id: "r1")
        let result = try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        #expect(result == nil)
    }

    @Test func detailsTheFamilyAddedOnThePhoneStay() async throws {
        let store = try makeStore()
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(3)), patientId: "p1")
        try await store.update(
            type: "seizure", id: "r1", changes: ["notes": .string("Fell asleep")])
        try await store.mergeWatchRecording(id: "r1", events: events, patientId: "p1")
        let record = try #require(await store.record(type: "seizure", id: "r1"))
        #expect(record.fields["notes"]?.value == .string("Fell asleep"))
        #expect(try await phases(store) == expected)
    }

    @Test func thePhoneDoesNotTakeOverARecordingTheWatchIsTiming() async throws {
        // Two minutes in, only Start and End aura have arrived.
        let now = Self.start + 120_000
        let store = try makeStore(now: now)
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(2)), patientId: "p1")
        let controller = RecordingController(store: store, now: { now })
        await controller.recover()
        #expect(controller.session == nil)
    }

    @Test func afterTwelveMinutesThePhoneEndsIt() async throws {
        // The Watch went quiet (battery) after End aura; 13 minutes later the phone settles it.
        let now = Self.start + 13 * 60_000
        let store = try makeStore(now: now)
        try await store.mergeWatchRecording(
            id: "r1", events: Array(events.prefix(2)), patientId: "p1")
        let controller = RecordingController(store: store, now: { now })
        await controller.recover()
        #expect(controller.session?.status == .finished)
        #expect(controller.session?.autoStopped == true)
    }
}
