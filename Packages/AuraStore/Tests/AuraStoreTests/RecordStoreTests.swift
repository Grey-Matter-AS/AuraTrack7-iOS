// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

private final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int64
    init(_ start: Int64) { value = start }
    func next() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        value += 1
        return value
    }
}

private func makeStore(
    storage: any RecordStorage = MemoryRecordStorage(),
    key: SymmetricKey = SymmetricKey(size: .bits256),
    clock: Clock = Clock(1_800_000_000_000)
) throws -> RecordStore {
    try RecordStore.open(
        storage: storage, keyProvider: MemoryDeviceKey(key: key), now: { clock.next() })
}

struct RecordStoreTests {
    @Test func aRecordIsSealedAtRestAndCarriesTheDataVersion() async throws {
        let storage = MemoryRecordStorage()
        let store = try makeStore(storage: storage)
        let record = try await store.create(
            type: "seizure", id: "s1", values: ["note": .string("fake note, not real data")])
        #expect(record.fields["dataVersion"]?.value == .int(2))
        for item in try storage.readAll() {
            let text = String(data: try JSONEncoder().encode(item), encoding: .utf8) ?? ""
            #expect(!text.contains("fake note"))
        }
    }

    @Test func editsKeepHistoryAndOnlyRealChangesAreEdits() async throws {
        let store = try makeStore()
        try await store.create(
            type: "medication", id: "m1", values: ["dose": .int(100), "name": .string("Med")])
        let before = await store.changeLogEntries().count
        try await store.update(type: "medication", id: "m1", changes: ["dose": .int(100)])
        #expect(await store.changeLogEntries().count == before)
        let changed = try await store.update(
            type: "medication", id: "m1", changes: ["dose": .int(150)])
        #expect(changed.fields["dose"]?.value == .int(150))
        #expect(changed.fields["name"]?.stamp != changed.fields["dose"]?.stamp)
        let last = try #require(await store.changeLogEntries().last)
        #expect(last.kind == .update && last.fields == ["dose"])
    }

    @Test func aDeletionIsATombstoneThatIsFinalAndHidden() async throws {
        let store = try makeStore()
        try await store.create(type: "seizure", id: "s1", values: [:])
        try await store.delete(type: "seizure", id: "s1")
        #expect(await store.records(ofType: "seizure").isEmpty)
        let counts = await store.counts()
        #expect(counts.tombstones == 1)
        #expect(await store.record(type: "seizure", id: "s1")?.isDeleted == true)
        await #expect(throws: StoreError.notFound) {
            try await store.update(type: "seizure", id: "s1", changes: ["x": .int(1)])
        }
    }

    @Test func recordsComeBackAfterReopeningAndOpenNeverDeletes() async throws {
        let storage = MemoryRecordStorage()
        let key = SymmetricKey(size: .bits256)
        let first = try makeStore(storage: storage, key: key)
        try await first.create(type: "seizure", id: "s1", values: ["a": .int(1)])
        let again = try makeStore(storage: storage, key: key)
        #expect(await again.record(type: "seizure", id: "s1")?.fields["a"]?.value == .int(1))
        #expect(await again.deviceId == first.deviceId)

        // A store opened with the wrong key keeps the items apart, counted, and writes none away.
        let items = try storage.readAll().filter { $0.kind != "meta" }
        let wrong = try makeStore(storage: storage, key: SymmetricKey(size: .bits256))
        #expect(await wrong.counts().unreadable == items.count)
        #expect(try storage.readAll().count >= items.count)
    }

    @Test func aRecordOfAnUnknownTypeIsKeptAndCounted() async throws {
        let store = try makeStore()
        try await store.create(
            type: "futureThing", id: "f1", values: ["shape": .object(["new": .int(1)])])
        try await store.create(type: "seizure", id: "s1", values: [:])
        let counts = await store.counts()
        #expect(counts.unknownTypes == 1)
        #expect(counts.records["futureThing"] == 1)
        let all = await store.allRecords()
        #expect(all.contains { $0.type == "futureThing" })
    }

    @Test func aRecordFromBefore708IsRefusedAndNothingIsWritten() async throws {
        let storage = MemoryRecordStorage()
        let store = try makeStore(storage: storage)
        let stamp = try #require(Stamp(wall: 5, counter: 0, node: "x"))
        let old = VersionedRecord(
            id: "o1", type: "seizure", fields: ["a": FieldValue(value: .int(1), stamp: stamp)])
        let before = try storage.readAll().count
        await #expect(throws: StoreError.missingDataVersion(["o1"])) { try await store.merge(old) }
        #expect(try storage.readAll().count == before)
    }

    @Test func mergingTheSameRecordInAnyOrderConverges() async throws {
        let a = try makeStore()
        let b = try makeStore()
        let base = try await a.create(
            type: "medication", id: "m1", values: ["dose": .int(1), "name": .string("A")])
        try await b.merge(base)
        let editA = try await a.update(type: "medication", id: "m1", changes: ["dose": .int(2)])
        let editB = try await b.update(
            type: "medication", id: "m1", changes: ["name": .string("B")])
        try await a.merge(editB)
        try await b.merge(editA)
        let ra = await a.record(type: "medication", id: "m1")
        let rb = await b.record(type: "medication", id: "m1")
        #expect(ra == rb)
        #expect(ra?.fields["dose"]?.value == .int(2) && ra?.fields["name"]?.value == .string("B"))
    }

    @Test func aDoseReallyTakenIsNeverOverwrittenByAnAutomaticMissed() async throws {
        let store = try makeStore()
        let taken = try await store.create(
            type: "doseLog", id: "d1", values: ["status": .string("taken")])
        var missed = taken
        let later = try #require(Stamp(wall: 1_800_003_600_000, counter: 0, node: "zz"))
        missed.fields["status"] = FieldValue(value: .string("missed"), stamp: later)
        let merged = try await store.merge(missed)
        #expect(merged.fields["status"]?.value == .string("taken"))
    }

    @Test func aStampFromAWrongClockFarAheadIsRefused() async throws {
        let store = try makeStore()
        let farAhead = try #require(Stamp(wall: 9_000_000_000_000, counter: 0, node: "x"))
        let record = VersionedRecord(
            id: "r1", type: "seizure",
            fields: ["dataVersion": FieldValue(value: .int(2), stamp: farAhead)])
        await #expect(throws: ClockError.clockDrift) { try await store.merge(record) }
    }

    @Test func filesAreWrittenAndReadBackFromAFolder() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-store-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let storage = try FileRecordStorage(folder: folder)
        let first = try makeStore(storage: storage, key: key)
        try await first.create(type: "seizure", id: "s1", values: ["a": .int(1)])
        let again = try makeStore(storage: try FileRecordStorage(folder: folder), key: key)
        #expect(await again.record(type: "seizure", id: "s1") != nil)
        let values = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }
}

struct BackupServiceTests {
    private func filled() async throws -> RecordStore {
        let store = try makeStore()
        try await store.create(type: "seizure", id: "s1", values: ["note": .string("fake")])
        try await store.create(type: "medication", id: "m1", values: ["dose": .int(5)])
        try await store.create(type: "futureThing", id: "f1", values: ["x": .array([.int(1)])])
        try await store.create(type: "seizure", id: "s2", values: [:])
        try await store.delete(type: "seizure", id: "s2")
        return store
    }

    @Test func aBackupRestoresEverythingIntoAFreshStore() async throws {
        let source = try await filled()
        let file = try await BackupService.export(
            from: source, passphrase: "correct horse battery staple", catalogueVersion: 2)
        let target = try makeStore()
        let report = try await BackupService.restore(
            file, passphrase: "correct horse battery staple", into: target)
        #expect(report.restored == 3 && report.tombstones == 1 && report.unknownTypeRecords == 1)
        #expect(report.differsFromBackup.isEmpty)
        #expect(await target.allRecords() == source.allRecords())
        #expect(await target.changeLogEntries() == source.changeLogEntries())
    }

    @Test func aWrongPassphraseAndADamagedFileLookTheSame() async throws {
        let source = try await filled()
        let file = try await BackupService.export(
            from: source, passphrase: "correct horse battery staple", catalogueVersion: 2)
        let target = try makeStore()
        await #expect(throws: BackupError.wrongPassphraseOrDamaged) {
            try await BackupService.restore(file, passphrase: "wrong passphrase here", into: target)
        }
        #expect(await target.allRecords().isEmpty)
    }

    @Test func aShortPassphraseMakesNoBackup() async throws {
        let source = try await filled()
        await #expect(throws: BackupError.passphraseTooShort) {
            try await BackupService.export(from: source, passphrase: "short", catalogueVersion: 2)
        }
    }

    /// Seals a hand-made payload, as a damaged or old-format file would be.
    private func backup(of payload: AuraJSON) throws -> BackupFile {
        try BackupCrypto.seal(
            payload: payload.stableText, passphrase: "correct horse battery staple",
            iterations: BackupCrypto.minIterations)
    }

    private func payload(records: [AuraJSON], counts: AuraJSON) -> AuraJSON {
        .object([
            "schema": .string("auratrack.backup"), "version": .int(1), "exportedAt": .int(1),
            "catalogueVersion": .int(2), "careCircleId": .null, "deviceId": .string("d"),
            "counts": counts, "records": .array(records), "changeLog": .array([]),
        ])
    }

    private func record(id: String, withDataVersion: Bool) -> AuraJSON {
        var fields: [String: AuraJSON] = [
            "a": .object(["value": .int(1), "stamp": .string("000000000000005-00000-x")])
        ]
        if withDataVersion {
            fields["dataVersion"] = .object([
                "value": .int(2), "stamp": .string("000000000000005-00000-x"),
            ])
        }
        return .object([
            "id": .string(id), "type": .string("seizure"), "fields": .object(fields),
            "deletedAt": .null,
        ])
    }

    @Test func aBackupWithRecordsFromBefore708IsRefusedBeforeAnythingIsWritten() async throws {
        let file = try backup(
            of: payload(
                records: [
                    record(id: "good", withDataVersion: true),
                    record(id: "old", withDataVersion: false),
                ],
                counts: .object([
                    "records": .object(["seizure": .int(2)]), "tombstones": .int(0),
                    "changeLog": .int(0),
                ])))
        let target = try makeStore()
        await #expect(throws: BackupError.recordsFromBefore708(["old"])) {
            try await BackupService.restore(
                file, passphrase: "correct horse battery staple", into: target)
        }
        #expect(await target.allRecords().isEmpty)
    }

    /// D-34: a record written by a newer version (dataVersion 3) is refused, as one from before
    /// 7.0.8 is, so nothing is misread and no report reads it wrongly.
    @Test func aRecordFromANewerVersionIsRefusedAndNothingIsWritten() async throws {
        let storage = MemoryRecordStorage()
        let store = try makeStore(storage: storage)
        let stamp = try #require(Stamp(wall: 5, counter: 0, node: "x"))
        let newer = VersionedRecord(
            id: "n1", type: "seizure",
            fields: [
                "a": FieldValue(value: .int(1), stamp: stamp),
                "dataVersion": FieldValue(value: .int(AuraData.version + 1), stamp: stamp),
            ])
        let before = try storage.readAll().count
        await #expect(throws: StoreError.newerDataVersion(["n1"])) { try await store.merge(newer) }
        #expect(try storage.readAll().count == before)
        #expect(await store.allRecords().isEmpty)
    }

    @Test func onlyDataVersionTwoIsTakenIn() throws {
        let stamp = try #require(Stamp(wall: 5, counter: 0, node: "x"))
        func record(_ version: AuraJSON?) -> VersionedRecord {
            var fields = ["a": FieldValue(value: .int(1), stamp: stamp)]
            if let version { fields["dataVersion"] = FieldValue(value: version, stamp: stamp) }
            return VersionedRecord(id: "r", type: "seizure", fields: fields)
        }
        #expect(throws: Never.self) { try RecordStore.requireDataVersion([record(.int(2))]) }
        for old: AuraJSON? in [nil, .int(1), .int(0), .int(-1), .string("2"), .double(2.5)] {
            #expect(throws: StoreError.missingDataVersion(["r"])) {
                try RecordStore.requireDataVersion([record(old)])
            }
        }
        for newer in [3, 99, Int.max] {
            #expect(throws: StoreError.newerDataVersion(["r"])) {
                try RecordStore.requireDataVersion([record(.int(newer))])
            }
        }
    }

    @Test func aBackupFromANewerVersionIsRefusedBeforeAnythingIsWritten() async throws {
        var newer = record(id: "newer", withDataVersion: true)
        if case .object(var top) = newer, case .object(var fields)? = top["fields"] {
            fields["dataVersion"] = .object([
                "value": .int(AuraData.version + 1), "stamp": .string("000000000000005-00000-x"),
            ])
            top["fields"] = .object(fields)
            newer = .object(top)
        }
        let file = try backup(
            of: payload(
                records: [record(id: "good", withDataVersion: true), newer],
                counts: .object([
                    "records": .object(["seizure": .int(2)]), "tombstones": .int(0),
                    "changeLog": .int(0),
                ])))
        let target = try makeStore()
        await #expect(throws: BackupError.recordsFromNewerVersion(["newer"])) {
            try await BackupService.restore(
                file, passphrase: "correct horse battery staple", into: target)
        }
        #expect(await target.allRecords().isEmpty)
    }

    @Test func aBackupWhoseCountsDoNotMatchIsRefused() async throws {
        let file = try backup(
            of: payload(
                records: [record(id: "good", withDataVersion: true)],
                counts: .object([
                    "records": .object(["seizure": .int(2)]), "tombstones": .int(0),
                    "changeLog": .int(0),
                ])))
        let target = try makeStore()
        await #expect(throws: BackupError.countsMismatch) {
            try await BackupService.restore(
                file, passphrase: "correct horse battery staple", into: target)
        }
        #expect(await target.allRecords().isEmpty)
    }
}
