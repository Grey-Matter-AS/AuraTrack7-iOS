// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import Foundation

/// One sealed item as stored. The `type` is in the clear because it is part of the additional
/// authenticated data (`<type>:<id>`); everything else is inside the ciphertext.
public struct StoredItem: Sendable, Equatable, Codable {
    public var kind: String
    public var type: String
    public var id: String
    public var sealed: SealedValue

    public init(kind: String, type: String, id: String, sealed: SealedValue) {
        self.kind = kind
        self.type = type
        self.id = id
        self.sealed = sealed
    }
}

/// Where sealed items are kept. Items are only ever added or replaced here; nothing is deleted on
/// load (D-24), and a deletion of a record is a tombstone record, not a removed item.
public protocol RecordStorage: Sendable {
    func readAll() throws -> [StoredItem]
    func write(_ item: StoredItem) throws
    /// Writes items together: after a crash or a failed write, either all of them are there or
    /// none (N19b: a dose change and its change record). Throws only if none were written.
    func writeAll(_ items: [StoredItem]) throws
    /// Removes every item except the store's own `meta` items (device id, clock). Only for Clear
    /// All Data, which the person asks for and confirms by typing (F-805).
    func removeAllButMeta() throws
    /// Removes one item from this device only (D-32, sharing.md rule 22: a copy a caregiver's
    /// device may no longer hold, once a home device holds it). Never a deletion elsewhere.
    func remove(kind: String, type: String, id: String) throws
    /// Files found damaged and set apart (kept, never deleted), counted with the unreadable items.
    var setApartCount: Int { get }
}

extension RecordStorage {
    public var setApartCount: Int { 0 }

    /// In memory (tests) a write cannot stop halfway: one after another.
    public func writeAll(_ items: [StoredItem]) throws {
        for item in items { try write(item) }
    }
}

/// Items in memory, for tests.
public final class MemoryRecordStorage: RecordStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String: StoredItem] = [:]

    public init() {}

    public func readAll() throws -> [StoredItem] {
        lock.lock()
        defer { lock.unlock() }
        return Array(items.values)
    }

    public func write(_ item: StoredItem) throws {
        lock.lock()
        defer { lock.unlock() }
        items["\(item.kind)/\(item.type)/\(item.id)"] = item
    }

    public func removeAllButMeta() throws {
        lock.lock()
        defer { lock.unlock() }
        items = items.filter { $0.value.kind == "meta" }
    }

    public func remove(kind: String, type: String, id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        items["\(kind)/\(type)/\(id)"] = nil
    }
}

/// One file per item in a folder: written atomically, protected until the first unlock, and left
/// out of device backups (the person's own encrypted backup file is the way to move data).
public final class FileRecordStorage: RecordStorage, @unchecked Sendable {
    private let folder: URL
    private let lock = NSLock()

    public init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var url = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }

    private func fileName(_ item: StoredItem) -> String {
        fileName(kind: item.kind, type: item.type, id: item.id)
    }

    private func fileName(kind: String, type: String, id: String) -> String {
        // The id and type are codes and UUIDs; encode anyway so no name can leave the folder.
        let safe = { (text: String) in Base64URL.encode(Data(text.utf8)) }
        return "\(kind)-\(safe(type))-\(safe(id)).json"
    }

    public func remove(kind: String, type: String, id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        let url = folder.appendingPathComponent(fileName(kind: kind, type: type, id: id))
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Where damaged files go: beside the store, kept as they are, never deleted.
    public static let setApartFolder = "Damaged"

    /// The batch being written (`writeAll`): one file, written atomically before any item, so a
    /// batch cut short by a crash is finished when the store next opens. Not a `.json` file, so it
    /// is never read as an item.
    static let journalName = "batch.journal"

    private var writeOptions: Data.WritingOptions {
        #if os(iOS) || os(watchOS)
            [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
            [.atomic]
        #endif
    }

    /// All the items, or none: the journal first (one atomic write; if it fails nothing was
    /// written and this throws), then each item, then the journal goes. If an item write fails
    /// after the journal is down, the batch is already kept: it is finished at the next open.
    public func writeAll(_ items: [StoredItem]) throws {
        lock.lock()
        defer { lock.unlock() }
        let journal = folder.appendingPathComponent(Self.journalName)
        try JSONEncoder().encode(items).write(to: journal, options: writeOptions)
        if (try? applyJournal(items)) != nil {
            try? FileManager.default.removeItem(at: journal)
        }
    }

    private func applyJournal(_ items: [StoredItem]) throws {
        for item in items {
            try JSONEncoder().encode(item).write(
                to: folder.appendingPathComponent(fileName(item)), options: writeOptions)
        }
    }

    /// A batch left by a crash is written out before anything is read; a journal that does not
    /// read is set apart like any damaged file (its batch was never confirmed as saved).
    private func finishJournal() throws {
        let journal = folder.appendingPathComponent(Self.journalName)
        guard FileManager.default.fileExists(atPath: journal.path) else { return }
        let data = try Data(contentsOf: journal)
        if let items = try? JSONDecoder().decode([StoredItem].self, from: data) {
            try applyJournal(items)
            try FileManager.default.removeItem(at: journal)
        } else {
            try setApart(Self.journalName)
        }
    }

    /// Reads every item. A file that reads but is not a stored item (cut short, empty, not ours)
    /// is moved to `Damaged/` and counted, so one damaged file never stops the store opening, and
    /// with it Start and the alerts. A file that cannot be read at all (the phone has not been
    /// unlocked since it restarted) is not damage: nothing is moved and this throws.
    public func readAll() throws -> [StoredItem] {
        lock.lock()
        defer { lock.unlock() }
        try finishJournal()
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        var items: [StoredItem] = []
        for name in names {
            let data = try Data(contentsOf: folder.appendingPathComponent(name))
            if let item = try? JSONDecoder().decode(StoredItem.self, from: data) {
                items.append(item)
            } else {
                try setApart(name)
            }
        }
        return items
    }

    public var setApartCount: Int {
        let apart = folder.appendingPathComponent(Self.setApartFolder, isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: apart.path).count) ?? 0
    }

    /// Moves a damaged file aside under a name that never replaces an earlier one.
    private func setApart(_ name: String) throws {
        let apart = folder.appendingPathComponent(Self.setApartFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: apart, withIntermediateDirectories: true)
        var target = apart.appendingPathComponent(name)
        var n = 1
        while FileManager.default.fileExists(atPath: target.path) {
            n += 1
            target = apart.appendingPathComponent(
                "\((name as NSString).deletingPathExtension)-\(n).json")
        }
        try FileManager.default.moveItem(at: folder.appendingPathComponent(name), to: target)
    }

    public func write(_ item: StoredItem) throws {
        lock.lock()
        defer { lock.unlock() }
        let data = try JSONEncoder().encode(item)
        try data.write(to: folder.appendingPathComponent(fileName(item)), options: writeOptions)
    }

    public func removeAllButMeta() throws {
        lock.lock()
        defer { lock.unlock() }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") && !$0.hasPrefix("meta-") }
        for name in names {
            try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        // Clear All Data, asked for and confirmed by typing, also clears what was set apart.
        let apart = folder.appendingPathComponent(Self.setApartFolder, isDirectory: true)
        if FileManager.default.fileExists(atPath: apart.path) {
            try FileManager.default.removeItem(at: apart)
        }
    }
}
