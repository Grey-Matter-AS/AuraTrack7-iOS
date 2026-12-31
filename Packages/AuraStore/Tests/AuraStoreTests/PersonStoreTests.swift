// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// People, settings, wellbeing and the EEG diary in the store (docs/spec/rules.md#settings,
/// #wellbeing, #eeg-diary). Fake people only.
struct PersonStoreTests {
    private static let zone = TimeZone(identifier: "Europe/Oslo")!
    private static let nine = LocalDates.instant(day: "2026-06-15", time: "09:00", zone: zone)!
    private static let minute: Int64 = 60_000

    private func makeStore() throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { Self.nine })
    }

    private func seizure(
        _ store: RecordStore, id: String, patientId: String, startMs: Int64, endMs: Int64? = nil
    ) async throws {
        var phases: [String: AuraJSON] = [
            "start": PhaseMark(atMs: startMs, source: PhaseSource.timed).json
        ]
        if let endMs {
            phases["seizureEnd"] = PhaseMark(atMs: endMs, source: PhaseSource.timed).json
        }
        try await store.create(
            type: SeizureRecord.type, id: id,
            values: [
                "patientId": .string(patientId), "phases": .object(phases),
                "timeZone": .string("Europe/Oslo"), "status": .string("recorded"),
                "eegSessionId": .null,
            ])
    }

    // MARK: The first person

    /// Two loads at the same moment make one person, not two.
    @Test func loadsAtTheSameMomentMakeOnePerson() async throws {
        let store = try makeStore()
        async let first = store.ensurePatient()
        async let second = store.ensurePatient()
        let (a, b) = try await (first, second)
        #expect(a.count == 1)
        #expect(a.map(\.id) == b.map(\.id))
        #expect(await store.patients().count == 1)
    }

    // MARK: Settings

    @Test func settingsStartAtTheirDefaults() async throws {
        let store = try makeStore()
        let resolved = await store.settings(patientId: "p1")
        #expect(resolved.string("theme") == "system")
        #expect(resolved.plan.alertMinutes == 5)
        #expect(resolved.string("recordingMode") == "automatic")
    }

    @Test func changingASettingTwiceKeepsOneRecord() async throws {
        let store = try makeStore()
        try await store.setSetting("emergencyAlertMinutes", .int(4), patientId: "p1")
        try await store.setSetting("emergencyAlertMinutes", .int(6), patientId: "p1")
        #expect(await store.settingRecords().count == 1)
        #expect(await store.settings(patientId: "p1").plan.alertMinutes == 6)
        // The plan is each person's own: another person keeps the usual one.
        #expect(await store.settings(patientId: "p2").plan.alertMinutes == 5)
    }

    @Test func aPersonsSettingIsTheirsAlone() async throws {
        let store = try makeStore()
        try await store.setSetting("wellbeingEnabled", .bool(true), patientId: "p1")
        try await store.setSetting("wellbeingEnabled", .bool(false), patientId: "p2")
        #expect(await store.settings(patientId: "p1").bool("wellbeingEnabled"))
        #expect(await !store.settings(patientId: "p2").bool("wellbeingEnabled"))
        #expect(await store.settingRecords().count == 2)
    }

    @Test func aValueNotAllowedIsRefusedAndNothingWritten() async throws {
        let store = try makeStore()
        await #expect(throws: PersonStoreError.invalidSetting("historyPageSize")) {
            try await store.setSetting("historyPageSize", .int(500), patientId: "p1")
        }
        await #expect(throws: PersonStoreError.invalidSetting("noSuchKey")) {
            try await store.setSetting("noSuchKey", .bool(true), patientId: "p1")
        }
        #expect(await store.settingRecords().isEmpty)
    }

    @Test func aDeviceSettingIsWrittenWithThisDevice() async throws {
        let store = try makeStore()
        try await store.setSetting("theme", .string("dark"), patientId: "p1")
        let record = try #require(await store.settingRecords().first)
        let deviceId = await store.deviceId
        #expect(record.deviceId == deviceId)
        #expect(record.scope == "device")
        #expect(await store.settings(patientId: "p2").string("theme") == "dark")
    }

    // MARK: People

    @Test func peopleAreListedInTheOrderAdded() async throws {
        let store = try makeStore()
        let a = try await store.addPatient(Patient(name: "Zoe"))
        let b = try await store.addPatient(Patient(name: "Adam"))
        #expect(await store.patients().map(\.id) == [a, b])
        let zoe = try #require(await store.patients().first)
        #expect(zoe.fields["patientId"] == .string(a))
    }

    @Test func editingAPersonKeepsTheirId() async throws {
        let store = try makeStore()
        let id = try await store.addPatient(Patient(name: "Sam"))
        var sam = try #require(await store.patients().first)
        sam.name = "Sam B."
        sam.color = PatientColor.all[2].hex
        try await store.updatePatient(sam)
        let after = try #require(await store.patients().first)
        #expect(after.id == id && after.name == "Sam B." && after.color == "#15803d")
    }

    @Test func theLastPersonCannotBeRemoved() async throws {
        let store = try makeStore()
        let id = try await store.addPatient(Patient(name: "Sam"))
        await #expect(throws: PersonStoreError.lastPerson) {
            try await store.removePatient(id: id)
        }
        #expect(await store.patients().count == 1)
    }

    @Test func removingAPersonRemovesTheirRecordsOnly() async throws {
        let store = try makeStore()
        let sam = try await store.addPatient(Patient(name: "Sam"))
        let kim = try await store.addPatient(Patient(name: "Kim"))
        try await seizure(store, id: "z1", patientId: sam, startMs: Self.nine)
        try await seizure(store, id: "z2", patientId: sam, startMs: Self.nine + Self.minute)
        try await seizure(store, id: "z3", patientId: kim, startMs: Self.nine)
        try await store.saveWellbeing(
            WellbeingEntry(
                patientId: sam, recordedAtMs: Self.nine, dayKey: "2026-06-15",
                moodCode: "mood.scale.neutral"))
        let owned = await store.recordsOwned(by: sam)
        #expect(owned.total == 3 && owned.seizures == 2)
        #expect(try await store.removePatient(id: sam) == 3)
        #expect(await store.patients().map(\.id) == [kim])
        #expect(await store.seizures().map(\.id) == ["z3"])
        #expect(await store.wellbeingEntries(patientId: sam).isEmpty)
        // Tombstones, not gone: they sync and back up as deleted.
        #expect(await store.record(type: SeizureRecord.type, id: "z1")?.isDeleted == true)
    }

    // MARK: Wellbeing

    @Test func aCheckInIsSavedChangedAndDeleted() async throws {
        let store = try makeStore()
        let id = try await store.saveWellbeing(
            WellbeingEntry(
                patientId: "p1", recordedAtMs: Self.nine, dayKey: "2026-06-15",
                moodCode: "mood.scale.unpleasant", feelings: ["feeling.anxious", "feeling.low"],
                factors: ["factor.stress": .number(3)], fromHealth: ["moodCode"]))
        var entry = try #require(await store.wellbeingEntries(patientId: "p1").first)
        #expect(entry.factors["factor.stress"] == .number(3))
        #expect(entry.feelings == ["feeling.anxious", "feeling.low"])
        #expect(entry.fromHealth == ["moodCode"])
        entry.moodCode = "mood.scale.neutral"
        entry.feelings = []
        try await store.saveWellbeing(entry)
        let saved = await store.wellbeingEntries(patientId: "p1")
        #expect(saved.map(\.moodCode) == ["mood.scale.neutral"])
        #expect(saved.first?.feelings == [])
        try await store.deleteWellbeing(id: id)
        #expect(await store.wellbeingEntries(patientId: "p1").isEmpty)
    }

    // MARK: EEG diary

    @Test func oneSessionAtATime() async throws {
        let store = try makeStore()
        try await store.startEegSession(
            EegSession(patientId: "p1", startMs: Self.nine, durationPreset: "24h"))
        let session = try #require(await store.eegSessions(patientId: "p1").first)
        #expect(session.plannedEndMs == Self.nine + 24 * 60 * Self.minute)
        await #expect(throws: PersonStoreError.sessionRunning) {
            try await store.startEegSession(EegSession(patientId: "p1", startMs: Self.nine))
        }
        // Another person may run their own.
        try await store.startEegSession(EegSession(patientId: "p2", startMs: Self.nine))
    }

    @Test func entriesEndOnlyWhenToldAndEndingTheSessionEndsTheOpenOnes() async throws {
        let store = try makeStore()
        let sid = try await store.startEegSession(EegSession(patientId: "p1", startMs: Self.nine))
        let moments: Set<String> = ["activity.went_to_bed"]
        let eating = try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.eating_drinking",
                startMs: Self.nine))
        // Talking overlaps eating: nothing ends.
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.talking",
                startMs: Self.nine + 5 * Self.minute))
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.went_to_bed",
                startMs: Self.nine + 8 * Self.minute))
        var items = await store.eegActivities(patientId: "p1", sessionId: sid)
        #expect(items.allSatisfy { $0.endMs == nil })
        // Walking, asked to end eating.
        let open = items.filter { $0.id == eating }
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.walking",
                startMs: Self.nine + 10 * Self.minute),
            ending: open)
        // A forgotten entry with a length, added later.
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.brushing_teeth",
                startMs: Self.nine + 2 * Self.minute, endMs: Self.nine + 4 * Self.minute))
        try await store.endEegSession(
            id: sid, patientId: "p1", atMs: Self.nine + 15 * Self.minute, momentCodes: moments)
        items = await store.eegActivities(patientId: "p1", sessionId: sid)
        #expect(
            items.map(\.activityCode) == [
                "activity.eating_drinking", "activity.brushing_teeth", "activity.talking",
                "activity.went_to_bed", "activity.walking",
            ])
        // Eating ended by Walking; talking and walking by the session's end; the moment has none.
        #expect(items.map(\.durationSec) == [600, 120, 600, nil, 300])
        let session = try #require(await store.eegSessions(patientId: "p1").first)
        #expect(!session.isActive && session.actualEndMs == Self.nine + 15 * Self.minute)
    }

    @Test func anEventAndTheRecorderClockAreKept() async throws {
        let store = try makeStore()
        let sid = try await store.startEegSession(
            EegSession(patientId: "p1", startMs: Self.nine, recorderOffsetSec: -150))
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, kind: EegActivity.event,
                startMs: Self.nine + Self.minute, symptomCodes: ["symptom.a"], eventButton: true))
        let event = try #require(await store.eegActivities(patientId: "p1", sessionId: sid).first)
        #expect(event.kind == EegActivity.event && event.eventButton == true)
        #expect(event.symptomCodes == ["symptom.a"] && event.endMs == nil)
        #expect(await store.eegSessions(patientId: "p1").first?.recorderOffsetSec == -150)
    }

    @Test func theSweepTiesASeizureOnceAndStopsTheActivity() async throws {
        let store = try makeStore()
        let sid = try await store.startEegSession(EegSession(patientId: "p1", startMs: Self.nine))
        try await store.addEegEntry(
            EegActivity(
                patientId: "p1", sessionId: sid, activityCode: "activity.sitting_resting",
                startMs: Self.nine))
        let at = Self.nine + 30 * Self.minute
        try await seizure(store, id: "z1", patientId: "p1", startMs: at, endMs: at + 90_000)
        #expect(try await store.sweepEegLinks(nowMs: at + Self.minute * 5))
        #expect(try await store.sweepEegLinks(nowMs: at + Self.minute * 6) == false)
        let items = await store.eegActivities(patientId: "p1", sessionId: sid)
        #expect(items.count == 2)
        #expect(items[0].endMs == at && items[0].durationSec == 1800)
        #expect(items[1].kind == EegActivity.seizureReference && items[1].durationSec == 90)
        #expect(await store.seizure(id: "z1")?.stored["eegSessionId"] == .string(sid))
    }

    @Test func deletingASessionKeepsTheSeizure() async throws {
        let store = try makeStore()
        let sid = try await store.startEegSession(EegSession(patientId: "p1", startMs: Self.nine))
        try await seizure(store, id: "z1", patientId: "p1", startMs: Self.nine + Self.minute)
        try await store.sweepEegLinks(nowMs: Self.nine + 2 * Self.minute)
        try await store.deleteEegSession(id: sid, patientId: "p1")
        #expect(await store.eegSessions(patientId: "p1").isEmpty)
        #expect(await store.eegActivities(patientId: "p1").isEmpty)
        let z1 = try #require(await store.seizure(id: "z1"))
        #expect(z1.stored["eegSessionId"] == .null)
        // With the session gone the sweep has nothing to tie it to.
        #expect(try await store.sweepEegLinks(nowMs: Self.nine + 3 * Self.minute) == false)
    }
}
