// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation
import Testing

@testable import AuraStore

/// One damaged file must never take the whole store, and with it Start and the alerts, away (C3).
/// A damaged file is set apart and counted, never deleted.
struct StorageDamageTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-damage-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func jsonFiles(_ url: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: url.path).filter {
            $0.hasSuffix(".json")
        }
    }

    @Test func aTruncatedAnEmptyAndAForeignFileDoNotStopTheStoreOpening() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let key = MemoryDeviceKey()
        let store = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: key)
        try await store.create(type: "seizure", id: "s1", values: ["patientId": .string("p")])
        try await store.create(type: "seizure", id: "s2", values: ["patientId": .string("p")])

        // A write cut short, an empty file after a full disk, and something that is not ours.
        let good = try jsonFiles(dir).first { $0.hasPrefix("record-") }
        let goodName = try #require(good)
        let goodData = try Data(contentsOf: dir.appendingPathComponent(goodName))
        try goodData.prefix(goodData.count / 2).write(
            to: dir.appendingPathComponent("record-cut.json"))
        try Data().write(to: dir.appendingPathComponent("record-empty.json"))
        try Data("not a record".utf8).write(to: dir.appendingPathComponent("notes.json"))

        let reopened = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: key)
        #expect(await reopened.records(ofType: "seizure").count == 2)
        #expect(await reopened.counts().unreadable == 3)

        // Set apart, not deleted: every byte is still on the device.
        let apart = dir.appendingPathComponent(FileRecordStorage.setApartFolder, isDirectory: true)
        let kept = try FileManager.default.contentsOfDirectory(atPath: apart.path).sorted()
        #expect(kept == ["notes.json", "record-cut.json", "record-empty.json"])
        #expect(
            try Data(contentsOf: apart.appendingPathComponent("notes.json"))
                == Data("not a record".utf8))

        // Opening again finds the set-apart files still counted, and moves nothing else.
        let third = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: key)
        #expect(await third.records(ofType: "seizure").count == 2)
        #expect(await third.counts().unreadable == 3)
    }

    /// A batch cut short by a crash (the journal down, the items not yet all written) is
    /// finished when the store next opens: all of it is there, never a part.
    @Test func aBatchCutShortIsFinishedAtTheNextOpen() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let key = MemoryDeviceKey()
        let store = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: key)
        try await store.create(type: "seizure", id: "s1", values: ["patientId": .string("p")])
        // What a batch of two would have written, left as the journal only.
        let items = try FileRecordStorage(folder: dir).readAll().filter { $0.kind == "record" }
        let one = try #require(items.first)
        let two = StoredItem(kind: one.kind, type: "note", id: "n1", sealed: one.sealed)
        try JSONEncoder().encode([one, two]).write(
            to: dir.appendingPathComponent(FileRecordStorage.journalName))
        let read = try FileRecordStorage(folder: dir).readAll()
        #expect(read.contains { $0.type == "note" && $0.id == "n1" })
        #expect(
            !FileManager.default.fileExists(
                atPath: dir.appendingPathComponent(FileRecordStorage.journalName).path))
    }

    /// A batch written in full leaves no journal behind.
    @Test func aBatchWrittenInFullLeavesNoJournal() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = try FileRecordStorage(folder: dir)
        let sealed = try Sealing.seal(
            Data("x".utf8), key: SymmetricKey(size: .bits256), aad: Sealing.aad(type: "n", id: "a"))
        try storage.writeAll([
            StoredItem(kind: "record", type: "note", id: "a", sealed: sealed),
            StoredItem(kind: "record", type: "note", id: "b", sealed: sealed),
        ])
        #expect(try storage.readAll().count == 2)
        #expect(
            !FileManager.default.fileExists(
                atPath: dir.appendingPathComponent(FileRecordStorage.journalName).path))
    }

    @Test func aFileThatCannotBeReadIsNotMovedAndOpeningFails() throws {
        // A read error (as on a phone that has not been unlocked since it restarted) is not
        // damage: nothing is set apart, and opening fails so the app can try again later.
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = try FileRecordStorage(folder: dir)
        try FileManager.default.createDirectory(
            at: dir.appendingPathComponent("record-folder.json"), withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try storage.readAll() }
        #expect(storage.setApartCount == 0)
        #expect(
            FileManager.default.fileExists(
                atPath: dir.appendingPathComponent("record-folder.json").path))
    }

    @Test func aSetApartFileWithTheSameNameIsNeverOverwritten() throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("first".utf8).write(to: dir.appendingPathComponent("record-x.json"))
        _ = try FileRecordStorage(folder: dir).readAll()
        try Data("second".utf8).write(to: dir.appendingPathComponent("record-x.json"))
        let storage = try FileRecordStorage(folder: dir)
        _ = try storage.readAll()
        let apart = dir.appendingPathComponent(FileRecordStorage.setApartFolder, isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: apart.path)
        #expect(names.count == 2)
        let contents = try Set(
            names.map {
                String(
                    decoding: try Data(contentsOf: apart.appendingPathComponent($0)), as: UTF8.self)
            })
        #expect(contents == ["first", "second"])
        #expect(storage.setApartCount == 2)
    }

    @Test func aMissingDeviceKeyLeavesEveryRecordUnreadableButOnDisk() async throws {
        // The Keychain item is gone (a restore onto another phone): a new key is made, nothing
        // opens, and nothing is deleted.
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let first = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: MemoryDeviceKey())
        try await first.create(type: "seizure", id: "s1", values: ["patientId": .string("p")])
        let before = try jsonFiles(dir).count

        let other = try RecordStore.open(
            storage: try FileRecordStorage(folder: dir), keyProvider: MemoryDeviceKey())
        #expect(await other.records(ofType: "seizure").isEmpty)
        #expect(await other.counts().unreadable >= 1)
        #expect(try jsonFiles(dir).count >= before)
    }
}
