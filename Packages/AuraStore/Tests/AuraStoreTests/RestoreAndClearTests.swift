// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// N15 in the store: a backup is opened and counted before anything is written, restored into
/// a second store with the same counts, a CSV batch is all or nothing, Clear All Data leaves
/// nothing, and the automatic backup keeps only its own newest files. Fake data only.
struct RestoreAndClearTests {
    private final class Ticker: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Int64 = 1_800_000_000_000
        func next() -> Int64 {
            lock.withLock {
                value += 1
                return value
            }
        }
    }

    private func makeStore(storage: any RecordStorage = MemoryRecordStorage()) throws
        -> RecordStore
    {
        let ticker = Ticker()
        return try RecordStore.open(
            storage: storage, keyProvider: MemoryDeviceKey(), now: { ticker.next() })
    }

    private let passphrase = "fake passphrase 123"

    /// Two seizures (one deleted), a question and a record of a type from a later version.
    private func filled() async throws -> RecordStore {
        let store = try makeStore()
        try await store.create(type: "seizure", id: "s1", values: ["notes": .string("fake")])
        try await store.create(type: "seizure", id: "s2", values: [:])
        try await store.delete(type: "seizure", id: "s2")
        try await store.create(type: "doctorQuestion", id: "q1", values: ["text": .string("fake?")])
        try await store.create(type: "futureThing", id: "f1", values: ["x": .int(1)])
        return store
    }

    @Test func aBackupIsOpenedAndCountedBeforeAnythingIsWritten() async throws {
        let file = try await BackupService.export(
            from: try await filled(), passphrase: passphrase, catalogueVersion: 2)
        let contents = try BackupService.open(file, passphrase: passphrase)
        #expect(contents.perType == ["seizure": 1, "doctorQuestion": 1, "futureThing": 1])
        #expect(contents.tombstones == 1)
        #expect(contents.unknownTypeRecords == 1)
        #expect(contents.exportedAtMs != nil)
        #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try BackupService.open(file, passphrase: "another fake passphrase")
        }
    }

    @Test func aRestoreIntoASecondStoreHasTheSameCounts() async throws {
        let source = try await filled()
        let file = try await BackupService.export(
            from: source, passphrase: passphrase, catalogueVersion: 2)
        let target = try makeStore()
        let contents = try BackupService.open(file, passphrase: passphrase)
        let report = try await BackupService.restore(contents, into: target)
        let before = await source.counts()
        let after = await target.counts()
        #expect(after.records == before.records)
        #expect(after.tombstones == before.tombstones)
        #expect(after.unknownTypes == 1)
        #expect(report.unknownTypeRecords == 1)
        #expect(report.differsFromBackup.isEmpty)
        #expect(await target.record(type: "futureThing", id: "f1")?.fields["x"]?.value == .int(1))
    }

    @Test func aCSVBatchIsAllOrNothing() async throws {
        let store = try makeStore()
        try await store.create(type: "seizure", id: "there", values: [:])
        await #expect(throws: StoreError.alreadyExists) {
            try await store.createAll([
                (type: "seizure", id: "new1", values: [:]),
                (type: "seizure", id: "there", values: [:]),
            ])
        }
        #expect(await store.record(type: "seizure", id: "new1") == nil)
        await #expect(throws: StoreError.alreadyExists) {
            try await store.createAll([
                (type: "seizure", id: "twice", values: [:]),
                (type: "seizure", id: "twice", values: [:]),
            ])
        }
        #expect(await store.record(type: "seizure", id: "twice") == nil)
        let written = try await store.createAll([
            (type: "seizure", id: "a", values: [:]), (type: "wellbeingEntry", id: "b", values: [:]),
        ])
        #expect(written == 2)
        #expect(await store.counts().records == ["seizure": 2, "wellbeingEntry": 1])
    }

    @Test func clearAllLeavesNothingButTheDeviceId() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "clear-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let store = try RecordStore.open(
            storage: try FileRecordStorage(folder: folder), keyProvider: MemoryDeviceKey(key: key))
        try await store.create(type: "seizure", id: "s1", values: [:])
        try await store.create(type: "futureThing", id: "f1", values: [:])
        let deviceId = await store.deviceId
        try await store.clearAll()
        let empty = await store.counts()
        #expect(empty.records.isEmpty && empty.tombstones == 0 && empty.changeLog == 0)
        // Opened again from the folder: still empty, the same device.
        let again = try RecordStore.open(
            storage: try FileRecordStorage(folder: folder), keyProvider: MemoryDeviceKey(key: key))
        #expect(await again.counts().records.isEmpty)
        #expect(await again.counts().changeLog == 0)
        #expect(await again.deviceId == deviceId)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(left.allSatisfy { $0.hasPrefix("meta-") })
    }

    @Test func theAutomaticBackupNamesAndTimesItsFiles() {
        #expect(AutoBackup.fileName(day: "2026-12-28") == "AuraTrack7-2026-12-28.atbak")
        #expect(AutoBackup.isOurs("AuraTrack7-2026-12-28.atbak"))
        #expect(!AutoBackup.isOurs("auratrack-backup-2026-12-28.atbak"))
        #expect(!AutoBackup.isOurs("AuraTrack7-2026-12-28.atbak.txt"))
        let day: Int64 = 86_400_000
        #expect(AutoBackup.isDue(nowMs: 10 * day, lastMs: 0, intervalDays: 1))
        #expect(AutoBackup.isDue(nowMs: 10 * day, lastMs: 9 * day + 3_600_000, intervalDays: 1))
        #expect(!AutoBackup.isDue(nowMs: 10 * day, lastMs: 9 * day + 10_000_000, intervalDays: 1))
        #expect(!AutoBackup.isDue(nowMs: 10 * day, lastMs: 5 * day, intervalDays: 7))
    }

    @Test func theAutomaticBackupKeepsOnlyItsOwnNewestFiles() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "auto-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = folder.appendingPathComponent("holiday notes.txt")
        try Data("not ours".utf8).write(to: other)
        let store = try await filled()
        for day in ["2026-12-20", "2026-12-21", "2026-12-22", "2026-12-23"] {
            try await AutoBackup.run(
                store: store, passphrase: passphrase, folder: folder, keep: 2, day: day,
                catalogueVersion: 2, nowMs: 1_800_000_000_000)
        }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        #expect(
            names == [
                "AuraTrack7-2026-12-22.atbak", "AuraTrack7-2026-12-23.atbak", "holiday notes.txt",
            ])
        // The file written is a backup that opens.
        let data = try Data(
            contentsOf: folder.appendingPathComponent("AuraTrack7-2026-12-23.atbak"))
        let file = try JSONDecoder().decode(BackupFile.self, from: data)
        #expect(try BackupService.open(file, passphrase: passphrase).perType["seizure"] == 1)
    }

    @Test func turningAutomaticBackupOffForgetsThePassphrase() throws {
        let secrets = MemoryAutoBackupSecrets()
        try secrets.save(passphrase: passphrase, folderBookmark: Data([1, 2, 3]))
        #expect(secrets.passphrase() == passphrase)
        secrets.delete()
        #expect(secrets.passphrase() == nil && secrets.folderBookmark() == nil)
    }
}
