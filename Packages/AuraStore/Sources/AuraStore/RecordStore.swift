// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import CryptoKit
import Foundation

public enum StoreError: Error, Sendable, Equatable {
    case alreadyExists
    case notFound
    /// A record without `dataVersion` (2) is from before 7.0.8: refused before anything is written.
    case missingDataVersion([String])
    /// A record written by a newer version of AuraTrack7 (`dataVersion` above 2): refused before
    /// anything is written, so nothing is misread or reported wrongly (D-34).
    case newerDataVersion([String])
    case emptyType
}

/// The record types of docs/spec/data-model.md. A record of any other type is **kept, synced,
/// backed up and counted**, never dropped (D-18).
public enum KnownRecordTypes {
    public static let all: Set<String> = [
        "seizure", "interictalEvent", "symptomSet", "seizureProfile", "medication",
        "medicationChange", "doseLog", "patient", "wellbeingEntry", "eegSession", "eegActivity",
        "setting", "customCode", "medicationSupply", "doctorQuestion", "trip", "careCircle",
        "careCircleDevice", "careCircleKey", "detectionEvent", "careState", "personDevices",
        "caregiver", "careRequest", "careLog",
    ]
}

/// What the store holds, for Home and for the backup checks.
public struct StoreCounts: Sendable, Equatable {
    /// Live records per type, unknown types included.
    public var records: [String: Int]
    /// Deleted records (tombstones).
    public var tombstones: Int
    public var changeLog: Int
    /// Live records of a type this version does not know: they are kept and shown as a count.
    public var unknownTypes: Int
    /// Items that did not open (wrong key or damaged): kept on disk untouched, never deleted.
    public var unreadable: Int
}

/// The secure store: every record sealed with the device key (AES-GCM, AAD `<type>:<id>`), field
/// level stamps from the hybrid clock, an append-only change log, tombstones for deletions.
/// Loading never deletes anything (D-24).
public actor RecordStore {
    private let storage: any RecordStorage
    private let key: SymmetricKey
    private let nowMs: @Sendable () -> Int64
    public let deviceId: String

    private var records: [String: VersionedRecord] = [:]
    private var log: [String: ChangeLogEntry] = [:]
    private var clock: Stamp
    private var unreadableItems: [StoredItem] = []
    /// Damaged files the storage set apart when the store opened (kept, never deleted).
    private var setApartFiles = 0
    /// Inside `transaction`: the items waiting to be written together.
    private var batch: [StoredItem]?
    /// The seizure editor's unsaved changes on this device (N19b), sealed, by seizure id. Not
    /// records: never synced, backed up or counted; Clear All Data removes them.
    private var drafts: [String: StoredItem] = [:]
    static let draftKind = "draft"
    static let draftType = "editorDraft"

    static let dataVersionField = "dataVersion"

    /// Opens the store: reads and opens every item. An item that does not open is kept apart and
    /// counted, never dropped.
    public static func open(
        storage: any RecordStorage, keyProvider: any DeviceKeyProvider,
        now: @escaping @Sendable () -> Int64 = {
            Int64(Date().timeIntervalSince1970 * 1000)
        }
    ) throws -> RecordStore {
        let key = try keyProvider.loadOrCreate()
        let items = try storage.readAll()

        func read(_ type: String, _ id: String) -> Data? {
            guard
                let item = items.first(where: {
                    $0.kind == "meta" && $0.type == type && $0.id == id
                })
            else {
                return nil
            }
            return try? Sealing.open(item.sealed, key: key, aad: Sealing.aad(type: type, id: id))
        }
        func write(_ type: String, _ id: String, _ data: Data) throws {
            let sealed = try Sealing.seal(data, key: key, aad: Sealing.aad(type: type, id: id))
            try storage.write(StoredItem(kind: "meta", type: type, id: id, sealed: sealed))
        }

        let deviceId: String
        if let data = read("meta", "deviceId"), let text = String(data: data, encoding: .utf8) {
            deviceId = text
        } else {
            deviceId = UUID().uuidString.lowercased()
            try write("meta", "deviceId", Data(deviceId.utf8))
        }
        let saved = read("meta", "clock").flatMap { String(data: $0, encoding: .utf8) }
            .flatMap(Stamp.init(text:))
        guard let clock = saved ?? Stamp(wall: 0, counter: 0, node: deviceId) else {
            throw StoreError.emptyType
        }
        let state = load(items, key: key)
        let drafts = Dictionary(
            items.filter { $0.kind == draftKind }.map { ($0.id, $0) },
            uniquingKeysWith: { a, _ in a })
        return RecordStore(
            storage: storage, key: key, deviceId: deviceId, clock: clock, now: now,
            records: state.records, log: state.log, unreadable: state.unreadable, drafts: drafts)
    }

    private init(
        storage: any RecordStorage, key: SymmetricKey, deviceId: String, clock: Stamp,
        now: @escaping @Sendable () -> Int64, records: [String: VersionedRecord],
        log: [String: ChangeLogEntry], unreadable: [StoredItem], drafts: [String: StoredItem]
    ) {
        self.drafts = drafts
        self.records = records
        self.log = log
        self.unreadableItems = unreadable
        self.setApartFiles = storage.setApartCount
        self.storage = storage
        self.key = key
        self.deviceId = deviceId
        self.clock = clock
        self.nowMs = now
    }

    /// Opens every stored item. An item that does not open is kept apart, never dropped.
    private static func load(_ items: [StoredItem], key: SymmetricKey) -> (
        records: [String: VersionedRecord], log: [String: ChangeLogEntry], unreadable: [StoredItem]
    ) {
        var records: [String: VersionedRecord] = [:]
        var log: [String: ChangeLogEntry] = [:]
        var unreadable: [StoredItem] = []
        for item in items where item.kind != "meta" && item.kind != draftKind {
            let plain = try? Sealing.open(
                item.sealed, key: key, aad: Sealing.aad(type: item.type, id: item.id))
            switch item.kind {
            case "record":
                if let plain,
                    let record = try? JSONDecoder().decode(VersionedRecord.self, from: plain),
                    record.id == item.id, record.type == item.type
                {
                    records["\(record.type)/\(record.id)"] = record
                } else {
                    unreadable.append(item)
                }
            case "changeLog":
                if let plain,
                    let entry = try? JSONDecoder().decode(ChangeLogEntry.self, from: plain),
                    entry.id == item.id
                {
                    log[entry.id] = entry
                } else {
                    unreadable.append(item)
                }
            default:
                unreadable.append(item)
            }
        }
        return (records, log, unreadable)
    }

    // MARK: Reading

    public func record(type: String, id: String) -> VersionedRecord? { records["\(type)/\(id)"] }

    /// Live records of a type, by id. Deleted ones are not shown.
    public func records(ofType type: String) -> [VersionedRecord] {
        records.values.filter { $0.type == type && !$0.isDeleted }
            .sorted { $0.id.bytewiseLess(than: $1.id) }
    }

    /// Every record, deleted ones included (tombstones), by type then id.
    public func allRecords() -> [VersionedRecord] {
        records.values.sorted {
            ($0.type, $0.id) < ($1.type, $1.id)
        }
    }

    public func changeLogEntries() -> [ChangeLogEntry] { log.values.sorted { $0.stamp < $1.stamp } }

    public func counts() -> StoreCounts {
        var byType: [String: Int] = [:]
        var tombstones = 0
        for record in records.values {
            if record.isDeleted { tombstones += 1 } else { byType[record.type, default: 0] += 1 }
        }
        let unknown = byType.filter { !KnownRecordTypes.all.contains($0.key) }.values.reduce(0, +)
        return StoreCounts(
            records: byType, tombstones: tombstones, changeLog: log.count, unknownTypes: unknown,
            unreadable: unreadableItems.count + setApartFiles)
    }

    // MARK: Writing

    /// A new record. Every record carries `dataVersion` (2).
    @discardableResult
    public func create(
        type: String, id: String = UUID().uuidString.lowercased(), values: [String: AuraJSON]
    ) throws -> VersionedRecord {
        guard !type.isEmpty else { throw StoreError.emptyType }
        guard records["\(type)/\(id)"] == nil else { throw StoreError.alreadyExists }
        let stamp = try nextStamp()
        var fields = values.mapValues { FieldValue(value: $0, stamp: stamp) }
        fields[Self.dataVersionField] = FieldValue(value: .int(AuraData.version), stamp: stamp)
        let record = VersionedRecord(id: id, type: type, fields: fields)
        try persist(record)
        try appendLog(kind: .create, record: record, fields: fields.keys.sorted(), stamp: stamp)
        return record
    }

    /// New records in one go (a CSV import): every one is checked first (a type, an id not in
    /// the store and not twice in the batch) and nothing is written if any fails.
    @discardableResult
    public func createAll(_ batch: [(type: String, id: String, values: [String: AuraJSON])]) throws
        -> Int
    {
        var seen: Set<String> = []
        for item in batch {
            guard !item.type.isEmpty else { throw StoreError.emptyType }
            let key = "\(item.type)/\(item.id)"
            guard records[key] == nil, seen.insert(key).inserted else {
                throw StoreError.alreadyExists
            }
        }
        for item in batch { try create(type: item.type, id: item.id, values: item.values) }
        return batch.count
    }

    /// Clear All Data (F-805): every record, tombstone, change-log line and unreadable item on
    /// this device goes; the device id and clock stay. Nothing is sent anywhere: other devices
    /// keep their copies. The person confirms by typing and is offered a backup first.
    public func clearAll() throws {
        try storage.removeAllButMeta()
        records = [:]
        log = [:]
        drafts = [:]
        unreadableItems = []
        setApartFiles = storage.setApartCount
    }

    /// Changes some fields of a live record; a value that did not change is not an edit.
    @discardableResult
    public func update(type: String, id: String, changes: [String: AuraJSON]) throws
        -> VersionedRecord
    {
        guard var record = records["\(type)/\(id)"], !record.isDeleted else {
            throw StoreError.notFound
        }
        let changed = changes.filter { record.fields[$0.key]?.value != $0.value }
        guard !changed.isEmpty else { return record }
        let stamp = try nextStamp()
        for (name, value) in changed {
            record.fields[name] = FieldValue(value: value, stamp: stamp)
        }
        try persist(record)
        try appendLog(kind: .update, record: record, fields: changed.keys.sorted(), stamp: stamp)
        return record
    }

    /// Deletes a record: a tombstone that is final. Its fields stay.
    public func delete(type: String, id: String) throws {
        guard var record = records["\(type)/\(id)"], !record.isDeleted else {
            throw StoreError.notFound
        }
        let stamp = try nextStamp()
        record.deletedAt = stamp
        try persist(record)
        try appendLog(kind: .delete, record: record, fields: [], stamp: stamp)
        // A deleted seizure's unsaved editor changes go with it.
        if type == SeizureRecord.type { try? removeEditorDraft(seizureId: id) }
    }

    // MARK: The editor's unsaved changes (N19b, your decision 2027-01-01)

    /// Keeps the editor's unsaved changes on this device, sealed with the device key.
    public func keepEditorDraft(_ draft: EditorDraft) throws {
        let aad = Sealing.aad(type: Self.draftType, id: draft.seizureId)
        let sealed = try Sealing.seal(try JSONEncoder().encode(draft), key: key, aad: aad)
        let item = StoredItem(
            kind: Self.draftKind, type: Self.draftType, id: draft.seizureId, sealed: sealed)
        try storage.write(item)
        drafts[draft.seizureId] = item
    }

    /// The unsaved changes kept for a seizure, if any. One that does not open is left on disk.
    public func editorDraft(seizureId: String) -> EditorDraft? {
        guard let item = drafts[seizureId],
            let plain = try? Sealing.open(
                item.sealed, key: key, aad: Sealing.aad(type: Self.draftType, id: seizureId)),
            let draft = try? JSONDecoder().decode(EditorDraft.self, from: plain),
            draft.seizureId == seizureId
        else { return nil }
        return draft
    }

    /// After Save, Leave or Discard: the kept changes go.
    public func removeEditorDraft(seizureId: String) throws {
        guard drafts[seizureId] != nil else { return }
        try storage.remove(kind: Self.draftKind, type: Self.draftType, id: seizureId)
        drafts[seizureId] = nil
    }

    /// Removes this device's copy of a record (D-32, sharing.md rule 22), with no tombstone: the
    /// record stays on its person's own devices. The caller checks that a home device holds this
    /// version first; the change log keeps a line, without content.
    public func removeHere(type: String, id: String) throws {
        guard let record = records["\(type)/\(id)"] else { throw StoreError.notFound }
        try storage.remove(kind: "record", type: type, id: id)
        records["\(type)/\(id)"] = nil
        try appendLog(kind: .removedHere, record: record, fields: [], stamp: try nextStamp())
    }

    /// Takes in a record from elsewhere (a backup, a sync): merged field by field with what is
    /// here. A record without `dataVersion` (2) is refused and nothing is written.
    @discardableResult
    public func merge(_ incoming: VersionedRecord, logImport: Bool = true) throws -> VersionedRecord
    {
        try Self.requireDataVersion([incoming])
        for stamp in incoming.fields.values.map(\.stamp) + [incoming.deletedAt].compactMap({ $0 }) {
            clock = try HybridClock.receive(local: clock, remote: stamp, nowMs: nowMs())
        }
        let key = "\(incoming.type)/\(incoming.id)"
        let rules = RecordMerge.rules(forType: incoming.type)
        let merged =
            try records[key].map { try RecordMerge.merge($0, incoming, rules: rules) } ?? incoming
        if merged != records[key] {
            try persist(merged)
            if logImport {
                let stamp = try nextStamp()
                try appendLog(
                    kind: .import, record: merged, fields: incoming.fields.keys.sorted(),
                    stamp: stamp)
            }
        }
        try persistClock()
        return merged
    }

    /// Adds change-log lines from elsewhere (a backup): a union by id, never losing a line.
    public func addChangeLog(_ entries: [ChangeLogEntry]) throws {
        for entry in entries where log[entry.id] == nil { try persistLog(entry) }
    }

    /// Refuses records from before 7.0.8 (no `dataVersion`, or below 2) and records from a newer
    /// version (above 2, D-34). Only 2 is taken in.
    public static func requireDataVersion(_ records: [VersionedRecord]) throws {
        let versions = records.map { ($0.id, $0.fields[dataVersionField]?.value.intValue) }
        let newer = versions.filter { ($0.1 ?? 0) > AuraData.version }.map(\.0)
        if !newer.isEmpty { throw StoreError.newerDataVersion(newer) }
        let old = versions.filter { $0.1 != AuraData.version }.map(\.0)
        if !old.isEmpty { throw StoreError.missingDataVersion(old) }
    }

    // MARK: Persistence

    private func nextStamp() throws -> Stamp {
        clock = try HybridClock.tick(local: clock, nowMs: nowMs())
        try persistClock()
        return clock
    }

    private func persistClock() throws {
        let aad = Sealing.aad(type: "meta", id: "clock")
        let sealed = try Sealing.seal(Data(clock.text.utf8), key: key, aad: aad)
        try store(StoredItem(kind: "meta", type: "meta", id: "clock", sealed: sealed))
    }

    /// Written now, or kept for the transaction's one write.
    private func store(_ item: StoredItem) throws {
        if batch != nil {
            batch?.append(item)
        } else {
            try storage.write(item)
        }
    }

    /// Every write `body` makes is saved together or not at all (N19b, your decision
    /// 2027-01-01): if `body` or the one write fails, the store is as it was before and this
    /// throws. Inside another transaction, it joins that one.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        if batch != nil { return try body() }
        let saved = (records, log, clock)
        batch = []
        do {
            let result = try body()
            let items = batch ?? []
            batch = nil
            try storage.writeAll(items)
            return result
        } catch {
            batch = nil
            (records, log, clock) = saved
            throw error
        }
    }

    private func persist(_ record: VersionedRecord) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let sealed = try Sealing.seal(
            try encoder.encode(record), key: key,
            aad: Sealing.aad(type: record.type, id: record.id))
        try store(StoredItem(kind: "record", type: record.type, id: record.id, sealed: sealed))
        records["\(record.type)/\(record.id)"] = record
    }

    private func appendLog(
        kind: ChangeLogEntry.Kind, record: VersionedRecord, fields: [String], stamp: Stamp
    ) throws {
        let entry = ChangeLogEntry(
            id: UUID().uuidString.lowercased(), stamp: stamp, at: nowMs(), recordType: record.type,
            recordId: record.id, kind: kind, fields: fields)
        try persistLog(entry)
    }

    private func persistLog(_ entry: ChangeLogEntry) throws {
        let sealed = try Sealing.seal(
            try JSONEncoder().encode(entry), key: key,
            aad: Sealing.aad(type: "changeLog", id: entry.id))
        try store(StoredItem(kind: "changeLog", type: "changeLog", id: entry.id, sealed: sealed))
        log[entry.id] = entry
    }
}
