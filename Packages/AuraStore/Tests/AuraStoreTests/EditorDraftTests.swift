// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import Testing

@testable import AuraStore

/// The editor's unsaved changes (N19b): kept on this device, sealed, after a restart; never a
/// record (not synced, backed up or counted); gone with Clear All Data or the seizure. Fake data.
struct EditorDraftTests {
    private func draft(_ id: String = "s1") -> EditorDraft {
        EditorDraft(
            seizureId: id, savedAtMs: 1_780_000_000_000,
            patch: ["notes": .string("Fake note.")], base: ["notes": .string("")])
    }

    @Test func aKeptDraftComesBackAfterARestartAndIsNeverARecord() async throws {
        let storage = MemoryRecordStorage()
        let key = MemoryDeviceKey()
        let store = try RecordStore.open(storage: storage, keyProvider: key)
        try await store.keepEditorDraft(draft())
        let reopened = try RecordStore.open(storage: storage, keyProvider: key)
        #expect(await reopened.editorDraft(seizureId: "s1") == draft())
        #expect(await reopened.allRecords().isEmpty)
        #expect(await reopened.counts().unreadable == 0)
        #expect(await reopened.changeLogEntries().isEmpty)
        // Sealed at rest: the note is not readable in what is stored.
        let stored = try storage.readAll().filter { $0.kind == "draft" }
        #expect(stored.count == 1)
        let bytes = try JSONEncoder().encode(stored)
        #expect(String(decoding: bytes, as: UTF8.self).contains("Fake note") == false)
    }

    @Test func clearAllAndDeletingTheSeizureRemoveIt() async throws {
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
        try await store.keepEditorDraft(draft())
        try await store.clearAll()
        #expect(await store.editorDraft(seizureId: "s1") == nil)

        try await store.create(
            type: SeizureRecord.type, id: "s2", values: ["patientId": .string("p")])
        try await store.keepEditorDraft(draft("s2"))
        try await store.delete(type: SeizureRecord.type, id: "s2")
        #expect(await store.editorDraft(seizureId: "s2") == nil)
    }
}
