// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// The automatic backup (N15, D-27, docs/spec/backup.md): on a schedule, the same sealed file as
/// Make a Backup, written to a folder the person chose, the last few kept. The passphrase is in
/// this device's Keychain only (`AutoBackupKeychain`).
public enum AutoBackup {
    /// `AuraTrack7-YYYY-MM-DD.atbak`, the local day it was made.
    public static func fileName(day: String) -> String { "AuraTrack7-\(day).atbak" }

    /// Whether a name is one of ours: only these are ever removed from the folder.
    public static func isOurs(_ name: String) -> Bool {
        name.range(
            of: #"^AuraTrack7-\d{4}-\d{2}-\d{2}\.atbak$"#, options: .regularExpression) != nil
    }

    /// Due when the interval has passed since the last automatic backup; a run is let off up
    /// to 2 hours early, so a daily backup at a slightly different time each night still runs.
    public static func isDue(nowMs: Int64, lastMs: Int64, intervalDays: Int) -> Bool {
        lastMs <= 0 || nowMs - lastMs >= Int64(max(1, intervalDays)) * 86_400_000 - 7_200_000
    }

    /// Our files in the folder that go so only the newest `keep` stay (names sort by day).
    public static func toRemove(_ names: [String], keep: Int) -> [String] {
        let ours = names.filter(isOurs).sorted(by: >)
        return Array(ours.dropFirst(max(1, keep)))
    }

    /// Makes the backup and writes it to `folder`, then removes our older files beyond `keep`.
    /// Never touches a file that is not ours. Returns the file written.
    @discardableResult
    public static func run(
        store: RecordStore, passphrase: String, folder: URL, keep: Int, day: String,
        catalogueVersion: Int, nowMs: Int64
    ) async throws -> URL {
        let file = try await BackupService.export(
            from: store, passphrase: passphrase, catalogueVersion: catalogueVersion, nowMs: nowMs)
        let data = try BackupService.fileData(file)
        let url = folder.appendingPathComponent(fileName(day: day))
        try data.write(to: url, options: [.atomic])
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        for name in toRemove(names, keep: keep) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        return url
    }
}

/// Where the automatic backup's passphrase and folder are kept.
public protocol AutoBackupSecrets: Sendable {
    func passphrase() -> String?
    func folderBookmark() -> Data?
    func save(passphrase: String, folderBookmark: Data) throws
    /// Turning automatic backup off deletes both.
    func delete()
}

public enum AutoBackupKeychainError: Error, Sendable, Equatable {
    case keychain(Int32)
}

/// This device's Keychain: after the first unlock (a night-time run works while the phone is
/// locked), this device only, never synced to iCloud Keychain and never in a device backup.
public struct AutoBackupKeychain: AutoBackupSecrets {
    private let service: String

    public init(service: String = "eu.greymatter.auratrack7.autobackup") {
        self.service = service
    }

    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    private func read(_ account: String) -> Data? {
        var read = query(account)
        read[kSecReturnData as String] = true
        read[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(read as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private func write(_ account: String, _ data: Data) throws {
        SecItemDelete(query(account) as CFDictionary)
        var add = query(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw AutoBackupKeychainError.keychain(status) }
    }

    public func passphrase() -> String? {
        read("passphrase").flatMap { String(data: $0, encoding: .utf8) }
    }

    public func folderBookmark() -> Data? { read("folder") }

    public func save(passphrase: String, folderBookmark: Data) throws {
        try write("passphrase", Data(passphrase.utf8))
        try write("folder", folderBookmark)
    }

    public func delete() {
        SecItemDelete(query("passphrase") as CFDictionary)
        SecItemDelete(query("folder") as CFDictionary)
    }
}

/// Secrets in memory, for tests and previews.
public final class MemoryAutoBackupSecrets: AutoBackupSecrets, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: (String, Data)?

    public init() {}

    public func passphrase() -> String? {
        lock.withLock { stored?.0 }
    }

    public func folderBookmark() -> Data? {
        lock.withLock { stored?.1 }
    }

    public func save(passphrase: String, folderBookmark: Data) throws {
        lock.withLock { stored = (passphrase, folderBookmark) }
    }

    public func delete() {
        lock.withLock { stored = nil }
    }
}
