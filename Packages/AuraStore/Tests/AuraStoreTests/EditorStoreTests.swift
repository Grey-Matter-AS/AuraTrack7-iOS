// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// The editor's store functions (docs/spec/editor.md). Fake data only.
struct EditorStoreTests {
    private static let base: Int64 = 1_800_000_000_000

    private func makeStore() throws -> RecordStore {
        try RecordStore.open(
            storage: MemoryRecordStorage(),
            keyProvider: MemoryDeviceKey(key: SymmetricKey(size: .bits256)), now: { Self.base })
    }

    private func recordedSeizure(_ store: RecordStore, id: String = "s1") async throws {
        var session = RecordingSession(
            seizureId: id, patientId: "p1", recordedBy: .person, timeZone: "Europe/Oslo",
            startMs: Self.base)
        session.seizureEndMs = Self.base + 90_000
        session.status = .finished
        session.symptoms = [
            RecordedSymptom(
                code: "symptom.eyes.staring_blankly", phase: "seizure", atMs: Self.base + 4000,
                id: "e1"),
            RecordedSymptom(
                code: "symptom.awareness.total_blackout", phase: "seizure", atMs: Self.base + 9000,
                id: "e2"),
        ]
        let fields = SeizureRecordMapper.fields(for: session, events: [])
        try await store.create(
            type: SeizureRecord.type, id: id, values: SeizureRecordMapper.creating(fields))
    }

    @Test func aRecordingHasEveryFieldAndTimedSymptoms() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        let record = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        for name in [
            "ilae2025", "profile", "afterFindings", "prodromeSecondsBefore", "recoveryOngoing",
            "triggerCodes", "notes", "video", "eegSessionId", "symptoms", "quickNotes",
        ] {
            #expect(record.fields[name] != nil, "missing \(name)")
        }
        let seizure = try #require(await store.seizure(id: "s1"))
        #expect(seizure.symptoms.map(\.id) == ["e1", "e2"])
        #expect(seizure.symptoms.map(\.sincePrevious) == [.exact(4000), .exact(5000)])
        #expect(seizure.symptoms.map(\.isFirst) == [true, false])
    }

    @Test func editingTheNotesWritesOnlyTheNotesAndKeepsUnknownFields() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        try await store.update(
            type: SeizureRecord.type, id: "s1",
            changes: ["fieldFromANewerVersion": .string("kept")])
        let seizure = try #require(await store.seizure(id: "s1"))
        let before = SeizureEditing.draft(from: seizure)
        var now = before
        now.notes = "Fake note for a test."
        let patch = SeizureEditing.patch(
            before: before, now: now, originalFindings: seizure.afterFindings)
        #expect(Array(patch.keys) == ["notes"])
        try await store.saveSeizure(id: "s1", patch: patch)
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        #expect(saved.fields["fieldFromANewerVersion"]?.value == .string("kept"))
        #expect(saved.fields["notes"]?.value == .string("Fake note for a test."))
        let history = await store.editHistory(type: SeizureRecord.type, id: "s1")
        #expect(history.map(\.kind) == [.create, .update, .update])
        #expect(history.last?.fields == ["notes"])
    }

    @Test func aReplayDoesNotOverwriteSavedDetails() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        try await store.saveSeizure(
            id: "s1", patch: ["status": .string("complete"), "notes": .string("Fake.")])
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let replay: [String: AuraJSON] = [
            "status": .string("recorded"), "symptoms": .array([]),
            "recordingEvents": .array([.string("e")]),
        ]
        let allowed = SeizureRecordMapper.updating(replay, saved: saved)
        #expect(Array(allowed.keys) == ["recordingEvents"])
    }

    @Test func aPastSeizureHasEveryFieldAndNoZeroWarning() {
        let fields = SeizureRecordMapper.manualFields(
            patientId: "p1", timeZone: "UTC", startMs: Self.base,
            phases: SeizurePhases(startMs: Self.base, seizureEndMs: Self.base + 60_000))
        #expect(fields["prodromeSecondsBefore"] == .null)
        #expect(fields["notes"] == .string(""))
        #expect(fields["afterFindings"] == .array([]))
    }

    @Test func atMostTwelveProfilesAreAddedHere() async throws {
        let store = try makeStore()
        for n in 0..<12 {
            try await store.addProfile(
                patientId: "p1", name: "Kind \(n)", ilae: IlaeAnswers(), signs: [])
        }
        await #expect(throws: EditorStoreError.tooManyProfiles) {
            try await store.addProfile(
                patientId: "p1", name: "One more", ilae: IlaeAnswers(), signs: [])
        }
        let profiles = await store.profiles(patientId: "p1")
        #expect(profiles.map(\.position) == Array(0..<12))
        try await store.reorderProfiles(profiles.reversed().map(\.id))
        #expect(await store.profiles(patientId: "p1").first?.name == "Kind 11")
    }

    @Test func anOwnSymptomIsAddedOnceByName() async throws {
        let store = try makeStore()
        let first = try await store.addCustomCode(kind: "symptom", label: " Tingling lips ")
        let again = try await store.addCustomCode(kind: "symptom", label: "tingling lips")
        #expect(first == again)
        #expect(first.code.hasPrefix("custom."))
        #expect(AuraCode.isCustom(first.code))
        #expect(await store.customCodes(kind: "symptom").count == 1)
    }

    @Test func aBetweenSeizuresEntryCannotBeInTheFuture() async throws {
        let store = try makeStore()
        let event = InterictalEvent(
            id: "i1", patientId: "p1", occurredAtMs: Self.base + 60_000, timeZone: "UTC",
            symptomCode: "symptom.small_twitching.single_muscle_jerks")
        await #expect(throws: EditorStoreError.inTheFuture) {
            try await store.addInterictalEvent(event, nowMs: Self.base)
        }
        try await store.addInterictalEvent(event, nowMs: Self.base + 120_000)
        #expect(await store.interictalEvents(patientId: "p1").count == 1)
    }

    @Test func aSavedSetNeedsAtLeastOneSymptom() async throws {
        let store = try makeStore()
        await #expect(throws: EditorStoreError.emptySet) {
            try await store.addSymptomSet(patientId: "p1", name: "Empty", items: [])
        }
        let set = try await store.addSymptomSet(
            patientId: "p1", name: "Usual start",
            items: [SignItem(code: "symptom.eyes.staring_blankly", phase: "seizure")])
        #expect(await store.symptomSets(patientId: "p1") == [set])
    }
}
