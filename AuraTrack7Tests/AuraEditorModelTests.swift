// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// The editor's own logic (AuraEditorModel): lengths, the start, and what each way of saving
/// writes. On the preview store with its fake seizure: aura 20 s, 95 s in total (75 s after the
/// aura), recovery 305 s after the end.
@MainActor
struct AuraEditorModelTests {
    private func editor() async throws -> (AuraAppModel, AuraEditorModel) {
        let app = AuraAppModel.preview(seeded: false)
        for _ in 0..<200 where app.patientId.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        let id = try #require(await app.seedEditorPreview())
        let editor = try #require(await app.editor(for: id))
        await editor.load()
        return (app, editor)
    }

    private func savedFields(_ editor: AuraEditorModel) async -> [String] {
        await editor.store.editHistory(type: SeizureRecord.type, id: editor.original.id)
            .last?.fields ?? []
    }

    @Test func thePreviewSeizureHasTheLengthsTheTestsExpect() async throws {
        let (_, editor) = try await editor()
        #expect(editor.auraSec == 20)
        #expect(editor.afterAuraSec == 75)
        #expect(editor.seizureSec == 95)
        #expect(editor.recoverySec == 305)
    }

    @Test func changingTheAuraKeepsTheSeizureAfterItAndTheRecovery() async throws {
        let (_, editor) = try await editor()
        editor.setAura(30)
        #expect(editor.auraSec == 30)
        #expect(editor.afterAuraSec == 75)
        #expect(editor.seizureSec == 105)
        #expect(editor.recoverySec == 305)
    }

    @Test func noTimeAfterTheAuraEndsTheSeizureWithTheAura() async throws {
        let (_, editor) = try await editor()
        editor.setAfterAura(0)
        #expect(editor.draft.seizureEndMs == editor.draft.auraEndMs)
        #expect(editor.seizureSec == 20)
        #expect(editor.recoverySec == 305)
    }

    @Test func anAuraAloneStillEndsWithItsAuraWhenTheAuraChanges() async throws {
        let (_, editor) = try await editor()
        editor.setAfterAura(0)
        editor.setAura(45)
        #expect(editor.draft.seizureEndMs == editor.draft.auraEndMs)
        #expect(editor.seizureSec == 45)
        #expect(editor.timeProblem == nil)
    }

    @Test func anEndThatWasNotKnownStaysNotKnownAfterTheWheelsGoBackToZero() async throws {
        let (_, opened) = try await editor()
        var fields = opened.original.stored
        var phases = try #require(fields["phases"]?.objectValue)
        phases["seizureEnd"] = .null
        phases["recoveryEnd"] = .null
        fields["phases"] = .object(phases)
        let seizure = try #require(SeizureRecord(id: opened.original.id, fields: fields))
        let editor = AuraEditorModel(
            store: opened.store, catalogue: opened.catalogue, seizure: seizure)
        editor.setAfterAura(60)
        editor.setAfterAura(0)
        #expect(editor.draft.seizureEndMs == nil)
    }

    @Test func removingTheAuraKeepsTheSeizureLengthAfterIt() async throws {
        let (_, editor) = try await editor()
        editor.setAura(0)
        #expect(editor.draft.auraEndMs == nil)
        #expect(editor.afterAuraSec == 75)
        #expect(editor.seizureSec == 75)
    }

    @Test func movingTheStartMovesEveryMarkWithIt() async throws {
        let (_, editor) = try await editor()
        editor.setStart(editor.draft.startMs - 60_000)
        #expect(editor.auraSec == 20)
        #expect(editor.seizureSec == 95)
        #expect(editor.recoverySec == 305)
    }

    @Test func aStartInTheFutureIsNotSaved() async throws {
        let (_, editor) = try await editor()
        editor.setStart(Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000)
        #expect(editor.timeProblem != nil)
        #expect(await editor.save() == false)
    }

    @Test func savingANoteWritesTheNoteAndTheStatusOnly() async throws {
        let (_, editor) = try await editor()
        editor.draft.notes = "Fake note for a test."
        #expect(await editor.save())
        #expect(Set(await savedFields(editor)) == ["notes", "status"])
        let seizure = try #require(await editor.store.seizure(id: editor.original.id))
        #expect(seizure.status == "complete")
        #expect(seizure.notes == "Fake note for a test.")
    }

    @Test func saveTimingOnlyWritesOnlyTheTimesAndSaysWhatItLeavesOut() async throws {
        let (_, editor) = try await editor()
        editor.setAura(30)
        #expect(editor.hasChangesBeyondTiming == false)
        editor.draft.notes = "Another fake note for a test."
        #expect(editor.hasChangesBeyondTiming)
        #expect(await editor.saveTimingOnly())
        #expect(await savedFields(editor) == ["phases"])
        let seizure = try #require(await editor.store.seizure(id: editor.original.id))
        #expect(seizure.status == "recorded")
        #expect(seizure.notes == editor.original.notes)
    }

    @Test func discardKeepsTheSeizureAndMarksItCancelled() async throws {
        let (_, editor) = try await editor()
        #expect(await editor.discard())
        #expect(await savedFields(editor) == ["cancelled"])
        let seizure = try #require(await editor.store.seizure(id: editor.original.id))
        #expect(seizure.cancelled)
        #expect(seizure.symptoms.count == editor.original.symptoms.count)
    }

    @Test func changingATimeANewerVersionWroteAboutIsRefusedAndNothingIsSaved() async throws {
        let (_, opened) = try await editor()
        var phases = try #require(opened.original.stored["phases"]?.objectValue)
        guard case .object(var end) = phases["seizureEnd"] else {
            Issue.record("no end")
            return
        }
        end["confidence"] = .string("high")
        phases["seizureEnd"] = .object(end)
        try await opened.store.update(
            type: SeizureRecord.type, id: opened.original.id,
            changes: ["phases": .object(phases)])
        let seizure = try #require(await opened.store.seizure(id: opened.original.id))
        let editor = AuraEditorModel(
            store: opened.store, catalogue: opened.catalogue, seizure: seizure)
        #expect(editor.hasNewerDetails)
        editor.setAfterAura(90)
        #expect(await editor.save() == false)
        #expect(editor.problem?.contains("newer version") == true)
        #expect(await opened.store.seizure(id: seizure.id)?.stored == seizure.stored)
        // Everything else can still be edited.
        let fresh = AuraEditorModel(
            store: opened.store, catalogue: opened.catalogue, seizure: seizure)
        fresh.draft.notes = "Fake note for a test."
        #expect(await fresh.save())
    }

    @Test func theIlaeNamesComeFromTheSharedLabels() {
        #expect(
            AuraIlaeText.typeName("focal_impaired_consciousness")
                == "Focal impaired consciousness seizure")
        #expect(AuraIlaeText.kindTitle("tonic_clonic") == "Generalized tonic-clonic seizure")
        #expect(
            AuraIlaeText.result(IlaeAnswers(seizureClass: "generalized"))
                == "ILAE 2025: Generalized seizure")
        // A type from a newer version shows its code, never nothing.
        #expect(AuraIlaeText.typeName("newer_type") == "newer_type")
    }
}
