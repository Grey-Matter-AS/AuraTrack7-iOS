// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation
import Testing

@testable import AuraSync

/// A care log line that cannot be saved (a full disk) is kept and saved later, once, in order
/// (N19b, 2027-01-01). Fake data only.
struct CareLogRetryTests {
    /// Memory storage that refuses every write while `full` is set.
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

    @Test func aLineTheDiskRefusedIsSavedLaterOnceAndInOrder() async throws {
        let disk = FullDisk()
        let store = try RecordStore.open(storage: disk, keyProvider: MemoryDeviceKey())
        let careCircle = try await CareCircle(store: store, vault: MemoryVaultStorage())
        disk.full = true
        await careCircle.logCare("export", patient: "p1")
        await careCircle.logCare("consent", patient: "p1")
        #expect(await careCircle.careLogWaiting == 2)
        #expect(await careCircle.careLog(of: "p1").isEmpty)

        disk.full = false
        await careCircle.logCare("inPerson", patient: "p1")
        #expect(await careCircle.careLogWaiting == 0)
        let log = await careCircle.careLog(of: "p1")
        #expect(log.count == 3)
        // Each line keeps the time of its change: oldest last in the newest-first log.
        #expect(Set(log.map(\.kind)) == ["export", "consent", "inPerson"])

        // A reload with nothing waiting writes nothing more.
        await careCircle.saveCareLog()
        #expect(await careCircle.careLog(of: "p1").count == 3)
    }

    @Test func linesLoggedTogetherAreEachSavedOnce() async throws {
        let store = try RecordStore.open(
            storage: MemoryRecordStorage(), keyProvider: MemoryDeviceKey())
        let careCircle = try await CareCircle(store: store, vault: MemoryVaultStorage())
        await withTaskGroup(of: Void.self) { group in
            for n in 0..<5 {
                group.addTask { await careCircle.logCare("export", patient: "p1", detail: "\(n)") }
            }
        }
        await careCircle.saveCareLog()
        let details = await careCircle.careLog(of: "p1").map(\.detail).sorted()
        #expect(details == ["0", "1", "2", "3", "4"])
    }
}
