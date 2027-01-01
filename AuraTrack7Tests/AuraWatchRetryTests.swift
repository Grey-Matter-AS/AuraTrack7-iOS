// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraStore
import Foundation
import Testing

@testable import AuraKit

/// An entry from the Watch that this iPhone fails to save is kept, shown on Home and tried
/// again, never dropped: the Watch has already let go of it (N19b data-loss review). Fake data.
@MainActor
struct AuraWatchRetryTests {
    /// Memory storage that refuses every write while `full` is set, as a full disk would.
    final class FullDisk: RecordStorage, @unchecked Sendable {
        private let inner = MemoryRecordStorage()
        var full = false
        struct DiskFull: Error {}

        func readAll() throws -> [StoredItem] { try inner.readAll() }
        func write(_ item: StoredItem) throws {
            if full { throw DiskFull() }
            try inner.write(item)
        }
        func removeAllButMeta() throws { try inner.removeAllButMeta() }
        func remove(kind: String, type: String, id: String) throws {
            try inner.remove(kind: kind, type: type, id: id)
        }
    }

    private func detection(_ id: String) -> AuraWatchDetectionMessage {
        AuraWatchDetectionMessage(
            id: id, atMs: 1_780_000_000_000, onsetMs: 1_779_999_990_000, outcome: "cancelled",
            recordingId: nil, patientId: "p1", detector: "rules-1")
    }

    @Test func anEntryTheIPhoneCouldNotSaveIsKeptAndSavedOnceLater() async throws {
        let disk = FullDisk()
        let store = try RecordStore.open(storage: disk, keyProvider: MemoryDeviceKey())
        let app = AuraAppModel(store: store, scheduler: NoAlertScheduler())
        app.usesDevicePreferences = false
        app.remindersEnabled = false
        app.widgetsEnabled = false

        disk.full = true
        await app.receiveWatchDetection(detection("d1"))
        #expect(app.watchItemsNotSaved.count == 1)
        #expect(await store.record(type: "detectionEvent", id: "d1") == nil)

        // The disk has room again: the next message from the Watch brings the first one in too.
        disk.full = false
        await app.receiveWatchDetection(detection("d2"))
        #expect(app.watchItemsNotSaved.isEmpty)
        #expect(await store.record(type: "detectionEvent", id: "d1") != nil)
        #expect(await store.record(type: "detectionEvent", id: "d2") != nil)

        // The same message again changes nothing.
        await app.receiveWatchDetection(detection("d1"))
        #expect(app.watchItemsNotSaved.isEmpty)
        #expect(await store.records(ofType: "detectionEvent").count == 2)
    }
}
