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
    /// Removes every item except the store's own `meta` items (device id, clock). Only for Clear
    /// All Data, which the person asks for and confirms by typing (F-805).
    func removeAllButMeta() throws
    /// Removes one item from this device only (D-32, sharing.md rule 22: a copy a caregiver's
    /// device may no longer hold, once a home device holds it). Never a deletion elsewhere.
    func remove(kind: String, type: String, id: String) throws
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

    public func readAll() throws -> [StoredItem] {
        lock.lock()
        defer { lock.unlock() }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        return try names.map {
            try JSONDecoder().decode(
                StoredItem.self, from: Data(contentsOf: folder.appendingPathComponent($0)))
        }
    }

    public func write(_ item: StoredItem) throws {
        lock.lock()
        defer { lock.unlock() }
        let data = try JSONEncoder().encode(item)
        #if os(iOS) || os(watchOS)
            let options: Data.WritingOptions = [
                .atomic, .completeFileProtectionUntilFirstUserAuthentication,
            ]
        #else
            let options: Data.WritingOptions = [.atomic]
        #endif
        try data.write(to: folder.appendingPathComponent(fileName(item)), options: options)
    }

    public func removeAllButMeta() throws {
        lock.lock()
        defer { lock.unlock() }
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.hasSuffix(".json") && !$0.hasPrefix("meta-") }
        for name in names {
            try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
}
