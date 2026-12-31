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

    // MARK: Replays after the person changed something (docs/spec/editor.md#replay)

    private func event(_ id: String, _ at: Int64, _ kind: RecordingEvent.Kind) -> RecordingEvent {
        RecordingEvent(id: id, atMs: Self.base + at, kind: kind)
    }

    /// A recording saved from its first events, as the first merge round does; returns the
    /// fields a replay with every event would write.
    private func recordedThenReplayed(
        _ store: RecordStore, first: [RecordingEvent], all: [RecordingEvent]
    ) async throws -> [String: AuraJSON] {
        let session = try #require(RecordingEngine.replay(first))
        try await store.create(
            type: SeizureRecord.type, id: "s1",
            values: SeizureRecordMapper.creating(
                SeizureRecordMapper.fields(for: session, events: first)))
        let later = try #require(RecordingEngine.replay(all))
        return SeizureRecordMapper.fields(for: later, events: all)
    }

    private var startEvent: RecordingEvent {
        event(
            "a", 0,
            .start(seizureId: "s1", patientId: "p1", recordedBy: .person, timeZone: "Europe/Oslo"))
    }

    @Test func aReplayKeepsTimesFixedWithSaveTimingOnly() async throws {
        let store = try makeStore()
        let first = [startEvent, event("b", 60_000, .endSeizure(late: false))]
        let all = first + [event("c", 300_000, .backToNormal(late: false))]
        let replay = try await recordedThenReplayed(store, first: first, all: all)
        // The person fixes the seizure end ("Save timing only": the status stays recorded).
        let edited: AuraJSON = .object([
            "at": .int(Int(Self.base) + 75_000), "source": .string("edited"),
        ])
        let phases = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
            .fields["phases"]?.value.objectValue
        var fixed = try #require(phases)
        fixed["seizureEnd"] = edited
        try await store.saveSeizure(id: "s1", patch: ["phases": .object(fixed)])
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let allowed = SeizureRecordMapper.updating(replay, saved: saved)
        #expect(allowed["phases"] == nil)
        #expect(allowed["recordingEvents"] != nil)
    }

    @Test func aReplayDoesNotBringBackADiscardedSeizure() async throws {
        let store = try makeStore()
        let first = [startEvent, event("b", 60_000, .endSeizure(late: false))]
        let all = first + [event("c", 300_000, .backToNormal(late: false))]
        let replay = try await recordedThenReplayed(store, first: first, all: all)
        try await store.saveSeizure(id: "s1", patch: ["cancelled": .bool(true)])
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let allowed = SeizureRecordMapper.updating(replay, saved: saved)
        #expect(allowed["cancelled"] == nil)
    }

    @Test func aReplayStillAddsLaterTapsWhenNothingWasChanged() async throws {
        let store = try makeStore()
        let first = [startEvent, event("b", 60_000, .endSeizure(late: false))]
        let all = first + [event("c", 300_000, .backToNormal(late: false))]
        let replay = try await recordedThenReplayed(store, first: first, all: all)
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let allowed = SeizureRecordMapper.updating(replay, saved: saved)
        #expect(allowed["phases"] == replay["phases"])
    }

    @Test func anEditKeepsWhatANewerVersionWrote() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        // A newer version adds a key to a symptom, a key to a mark, and an entry this one cannot read.
        let raw = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        var symptoms = try #require(raw.fields["symptoms"]?.value.arrayValue)
        guard case .object(var first) = symptoms[0] else { Issue.record("no object"); return }
        first["intensity"] = .int(3)
        symptoms[0] = .object(first)
        symptoms.append(.object(["shapeFromANewerVersion": .bool(true)]))
        var phases = try #require(raw.fields["phases"]?.value.objectValue)
        guard case .object(var end) = phases["seizureEnd"] else { Issue.record("no end"); return }
        end["confidence"] = .string("high")
        phases["seizureEnd"] = .object(end)
        guard case .object(var start) = phases["start"] else { Issue.record("no start"); return }
        start["confidence"] = .string("high")
        phases["start"] = .object(start)
        try await store.update(
            type: SeizureRecord.type, id: "s1",
            changes: ["symptoms": .array(symptoms), "phases": .object(phases)])

        // The person changes the second symptom's gap and the end of the seizure.
        let seizure = try #require(await store.seizure(id: "s1"))
        let before = SeizureEditing.draft(from: seizure)
        var now = before
        now.items[1].saved = nil
        now.items[1].gap = .s10
        now.seizureEndMs = (now.seizureEndMs ?? 0) + 5000
        #expect(SeizureEditing.hasNewerDetails(seizure.stored))
        let result = SeizureEditing.edit(
            before: before, now: now, originalFindings: seizure.afterFindings,
            stored: seizure.stored)
        // Moving the end changes a mark a newer version wrote about: the editor refuses that
        // (Patch 10). The symptoms only change where this version reads everything.
        #expect(result.newer == ["phases"])
        // Below the editor, the merge still keeps what it can.
        try await store.saveSeizure(id: "s1", patch: result.patch)

        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let entries = try #require(saved.fields["symptoms"]?.value.arrayValue)
        #expect(entries.count == 3)
        #expect(entries[0].objectValue?["intensity"] == .int(3))
        #expect(entries[2] == .object(["shapeFromANewerVersion": .bool(true)]))
        let mark = saved.fields["phases"]?.value.objectValue?["seizureEnd"]?.objectValue
        // The end was moved: what the newer version said about the old time no longer holds.
        #expect(mark?["confidence"] == nil)
        #expect(mark?["source"] == .string(PhaseSource.edited))
        // The start was not moved: its extras stay.
        let savedStart = saved.fields["phases"]?.value.objectValue?["start"]?.objectValue
        #expect(savedStart?["confidence"] == .string("high"))
    }

    @Test func aReplayKeepsEventsThisVersionCannotRead() async throws {
        let store = try makeStore()
        let first = [startEvent, event("b", 60_000, .endSeizure(late: false))]
        let all = first + [event("c", 300_000, .backToNormal(late: false))]
        let replay = try await recordedThenReplayed(store, first: first, all: all)
        let newer: AuraJSON = .object([
            "id": .string("z"), "at": .int(Int(Self.base) + 70_000),
            "kind": .string("kindFromANewerVersion"),
        ])
        let raw = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let events = try #require(raw.fields["recordingEvents"]?.value.arrayValue)
        try await store.update(
            type: SeizureRecord.type, id: "s1",
            changes: ["recordingEvents": .array(events + [newer])])
        let saved = try #require(await store.record(type: SeizureRecord.type, id: "s1"))
        let allowed = SeizureRecordMapper.updating(replay, saved: saved)
        #expect(allowed["recordingEvents"]?.arrayValue?.last == newer)
    }

    @Test func anEditIsRefusedWhenTheSeizureChangedWhileItWasOpen() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        let opened = try #require(await store.seizure(id: "s1"))
        // A replay merged meanwhile sets the recovery end.
        var phases = try #require(opened.stored["phases"]?.objectValue)
        phases["recoveryEnd"] = PhaseMark(atMs: Self.base + 400_000, source: PhaseSource.timed).json
        try await store.update(
            type: SeizureRecord.type, id: "s1", changes: ["phases": .object(phases)])
        var stale = try #require(opened.stored["phases"]?.objectValue)
        stale["start"] = PhaseMark(atMs: Self.base - 5000, source: PhaseSource.edited).json
        await #expect(throws: EditorStoreError.changedMeanwhile) {
            try await store.saveSeizure(
                id: "s1", patch: ["phases": .object(stale)], expecting: opened.stored)
        }
        // A field nobody else changed is still saved.
        try await store.saveSeizure(
            id: "s1", patch: ["notes": .string("Fake.")], expecting: opened.stored)
        let saved = try #require(await store.seizure(id: "s1"))
        #expect(saved.recoveryEnd?.atMs == Self.base + 400_000)
        #expect(saved.notes == "Fake.")
    }

    @Test func editingAProfilesSignsKeepsEntriesThisVersionCannotRead() async throws {
        let store = try makeStore()
        let profile = try await store.addProfile(
            patientId: "p1", name: "Usual", ilae: IlaeAnswers(),
            signs: [SignItem(code: "x", phase: "aura"), SignItem(code: "y", phase: "seizure")])
        let newer: AuraJSON = .object(["shapeFromANewerVersion": .bool(true)])
        try await store.update(
            type: SeizureProfile.type, id: profile.id,
            changes: [
                "signs": .array([
                    .object([
                        "code": .string("x"), "phase": .string("aura"), "side": .string("left"),
                    ]),
                    SignItem(code: "y", phase: "seizure").json, newer,
                ])
            ])
        var edited = try #require(await store.profiles(patientId: "p1").first)
        edited.signs.removeAll { $0.code == "y" }
        try await store.saveProfile(edited)
        let saved = try #require(await store.record(type: SeizureProfile.type, id: profile.id))
        let signs = try #require(saved.fields["signs"]?.value.arrayValue)
        #expect(signs.count == 2)
        #expect(signs[0].objectValue?["side"] == .string("left"))
        #expect(signs[1] == newer)
    }

    @Test func removingAProfileSignANewerVersionWroteAboutIsRefused() async throws {
        let store = try makeStore()
        let profile = try await store.addProfile(
            patientId: "p1", name: "Usual", ilae: IlaeAnswers(),
            signs: [SignItem(code: "x", phase: "aura"), SignItem(code: "y", phase: "seizure")])
        try await store.update(
            type: SeizureProfile.type, id: profile.id,
            changes: [
                "signs": .array([
                    .object([
                        "code": .string("x"), "phase": .string("aura"), "side": .string("left"),
                    ]),
                    SignItem(code: "y", phase: "seizure").json,
                ])
            ])
        var edited = try #require(await store.profiles(patientId: "p1").first)
        edited.signs.removeAll { $0.code == "x" }
        await #expect(throws: EditorStoreError.newerDetails) { try await store.saveProfile(edited) }
        let saved = try #require(await store.record(type: SeizureProfile.type, id: profile.id))
        #expect(saved.fields["signs"]?.value.arrayValue?.count == 2)
        // Renaming it is still fine: the signs are not touched.
        edited = try #require(await store.profiles(patientId: "p1").first)
        edited.name = "Renamed"
        try await store.saveProfile(edited)
        #expect(await store.profiles(patientId: "p1").first?.name == "Renamed")
    }

    @Test func aSeizureThisVersionWroteHasNoNewerDetails() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        let seizure = try #require(await store.seizure(id: "s1"))
        #expect(!SeizureEditing.hasNewerDetails(seizure.stored))
        let before = SeizureEditing.draft(from: seizure)
        var now = before
        now.notes = "Fake note"
        now.seizureEndMs = (now.seizureEndMs ?? 0) + 5000
        now.items.removeLast()
        let result = SeizureEditing.edit(
            before: before, now: now, originalFindings: seizure.afterFindings,
            stored: seizure.stored)
        #expect(result.newer.isEmpty)
    }

    @Test func anOwnFindingKeepsItsPlaceOnTheBodyWhenAnotherFindingIsAdded() async throws {
        let store = try makeStore()
        try await recordedSeizure(store)
        let own = FindingEntry(
            code: FindingEntry.customCode, customLabel: "Fake tingling",
            places: [BodyPlace(part: "body.forearm", side: BodyPlace.left)])
        try await store.update(
            type: SeizureRecord.type, id: "s1", changes: ["afterFindings": .array([own.json])])
        let seizure = try #require(await store.seizure(id: "s1"))
        let before = SeizureEditing.draft(from: seizure)
        var now = before
        now.findings.append("after.tired")
        let patch = SeizureEditing.patch(
            before: before, now: now, originalFindings: seizure.afterFindings,
            stored: seizure.stored)
        try await store.saveSeizure(id: "s1", patch: patch, expecting: seizure.stored)
        let saved = try #require(await store.seizure(id: "s1"))
        #expect(
            saved.afterFindings.first { $0.code == FindingEntry.customCode }?.places == own.places)
    }

    @Test func renamingAProfileWritesOnlyItsName() async throws {
        let store = try makeStore()
        let profile = try await store.addProfile(
            patientId: "p1", name: "Usual", ilae: IlaeAnswers(seizureClass: "focal"), signs: [])
        guard case .object(var ilae)? = profile.fields["ilae"] else {
            Issue.record("no ilae"); return
        }
        ilae["keyFromANewerVersion"] = .string("kept")
        try await store.update(
            type: SeizureProfile.type, id: profile.id, changes: ["ilae": .object(ilae)])
        var renamed = try #require(await store.profiles(patientId: "p1").first)
        renamed.name = "Usual Seizure"
        try await store.saveProfile(renamed)
        let saved = try #require(await store.record(type: SeizureProfile.type, id: profile.id))
        #expect(saved.fields["ilae"]?.value.objectValue?["keyFromANewerVersion"] == .string("kept"))
        #expect(saved.fields["name"]?.value == .string("Usual Seizure"))
        let history = await store.editHistory(type: SeizureProfile.type, id: profile.id)
        #expect(history.last?.fields == ["name"])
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
