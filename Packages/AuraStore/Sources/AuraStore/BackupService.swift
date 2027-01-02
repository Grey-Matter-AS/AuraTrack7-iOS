// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import Foundation

public enum BackupError: Error, Sendable, Equatable {
    /// A wrong passphrase and a damaged file look the same ("wrong passphrase or damaged file").
    case wrongPassphraseOrDamaged
    case passphraseTooShort
    case passphraseTooWeak
    /// The file opened but its contents are not a valid backup (the reason is for the log).
    case invalid(String)
    /// The counts in the file do not match what is in it.
    case countsMismatch
    /// The backup holds records without `dataVersion`: refused before anything is written.
    case recordsFromBefore708([String])
    /// The backup was made by a newer version of AuraTrack7 (`dataVersion` above 2): refused
    /// before anything is written (D-34).
    case recordsFromNewerVersion([String])
}

/// What a restore did.
public struct RestoreReport: Sendable, Equatable {
    public var restored: Int
    public var tombstones: Int
    public var changeLogLines: Int
    /// Records of a type this version does not know: restored as they are, counted.
    public var unknownTypeRecords: Int
    /// Records that merged into something different from the backup's copy (the store already had
    /// newer edits of them). Empty when restoring into a fresh store.
    public var differsFromBackup: [String]
}

/// A backup opened and checked, before anything is written: what a restore would bring.
public struct BackupContents: Sendable, Equatable {
    public var records: [VersionedRecord]
    public var changeLog: [ChangeLogEntry]
    public var exportedAtMs: Int64?
    /// Live records per type in the file, unknown types included.
    public var perType: [String: Int]
    public var tombstones: Int
    /// Live records of a type this version does not know: restored as they are, counted (D-18).
    public var unknownTypeRecords: Int
}

/// Making and restoring the encrypted backup (docs/spec/crypto.md#backup-file). The payload is one
/// JSON text: records with their per-field stamps, tombstones and the whole change log.
public enum BackupService {
    public static let payloadSchema = "auratrack.backup"

    /// A backup of everything in the store, sealed under the passphrase. Counts are checked as it is
    /// made.
    public static func export(
        from store: RecordStore, passphrase: String, catalogueVersion: Int,
        careCircleId: String? = nil, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) async throws -> BackupFile {
        let records = await store.allRecords()
        let log = await store.changeLogEntries()
        let deviceId = store.deviceId
        let encoder = JSONEncoder()
        func json<T: Encodable>(_ value: T) throws -> AuraJSON {
            try JSONDecoder().decode(AuraJSON.self, from: encoder.encode(value))
        }
        var perType: [String: Int] = [:]
        var tombstones = 0
        for record in records {
            if record.isDeleted { tombstones += 1 } else { perType[record.type, default: 0] += 1 }
        }
        let payload: AuraJSON = .object([
            "schema": .string(payloadSchema), "version": .int(1), "exportedAt": .int(Int(nowMs)),
            "catalogueVersion": .int(catalogueVersion),
            "careCircleId": careCircleId.map(AuraJSON.string) ?? .null,
            "deviceId": .string(deviceId),
            "counts": .object([
                "records": .object(perType.mapValues { .int($0) }), "tombstones": .int(tombstones),
                "changeLog": .int(log.count),
            ]),
            "records": .array(try records.map(json)), "changeLog": .array(try log.map(json)),
        ])
        do {
            return try BackupCrypto.seal(payload: payload.stableText, passphrase: passphrase)
        } catch AuraCryptoError.passphraseTooShort {
            throw BackupError.passphraseTooShort
        } catch AuraCryptoError.passphraseTooWeak {
            throw BackupError.passphraseTooWeak
        }
    }

    /// The backup file as written to disk: its JSON, keys sorted.
    public static func fileData(_ file: BackupFile) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(file)
    }

    /// Opens and checks a backup without writing anything: the counts, the change-log lines,
    /// and that every record carries `dataVersion` (a file from before 7.0.8 is refused here).
    public static func open(_ file: BackupFile, passphrase: String) throws -> BackupContents {
        let text: String
        do {
            text = try BackupCrypto.open(file, passphrase: passphrase)
        } catch {
            throw BackupError.wrongPassphraseOrDamaged
        }
        let decoder = JSONDecoder()
        guard let root = try? decoder.decode(AuraJSON.self, from: Data(text.utf8)),
            let object = root.objectValue, object["schema"]?.stringValue == payloadSchema,
            object["version"]?.intValue == 1,
            case .array(let rawRecords)? = object["records"],
            case .array(let rawLog)? = object["changeLog"],
            let counts = object["counts"]?.objectValue
        else { throw BackupError.invalid("not a backup payload") }

        func decodeAll<T: Decodable>(_ type: T.Type, _ items: [AuraJSON], _ what: String) throws
            -> [T]
        {
            try items.map { item in
                do {
                    return try decoder.decode(T.self, from: JSONEncoder().encode(item))
                } catch {
                    throw BackupError.invalid("a \(what) is not valid")
                }
            }
        }
        let records = try decodeAll(VersionedRecord.self, rawRecords, "record")
        let log = try decodeAll(ChangeLogEntry.self, rawLog, "change-log line")

        var perType: [String: Int] = [:]
        var tombstones = 0
        for record in records {
            if record.isDeleted { tombstones += 1 } else { perType[record.type, default: 0] += 1 }
        }
        let wanted = (counts["records"]?.objectValue ?? [:]).compactMapValues(\.intValue)
        guard wanted == perType, counts["tombstones"]?.intValue == tombstones,
            counts["changeLog"]?.intValue == log.count
        else { throw BackupError.countsMismatch }

        let newer = records.filter {
            ($0.fields["dataVersion"]?.value.intValue ?? 0) > AuraData.version
        }
        guard newer.isEmpty else { throw BackupError.recordsFromNewerVersion(newer.map(\.id)) }
        let bad = records.filter { $0.fields["dataVersion"]?.value.intValue != AuraData.version }
        guard bad.isEmpty else { throw BackupError.recordsFromBefore708(bad.map(\.id)) }

        return BackupContents(
            records: records, changeLog: log,
            exportedAtMs: object["exportedAt"]?.intValue.map(Int64.init), perType: perType,
            tombstones: tombstones,
            unknownTypeRecords: perType.filter { !KnownRecordTypes.all.contains($0.key) }.values
                .reduce(0, +))
    }

    /// Restores a backup into the store. Everything is checked before anything is written: the
    /// counts, the change-log lines, and that every record carries `dataVersion`. Records of an
    /// unknown type or with unknown values are restored as they are and counted.
    public static func restore(
        _ file: BackupFile, passphrase: String, into store: RecordStore
    ) async throws -> RestoreReport {
        try await restore(open(file, passphrase: passphrase), into: store)
    }

    /// Restores what `open` checked. Each record merges field by field with what is here, so a
    /// newer edit on this device is never overwritten; those records are listed as differing.
    public static func restore(_ contents: BackupContents, into store: RecordStore) async throws
        -> RestoreReport
    {
        var differs: [String] = []
        for record in contents.records {
            let merged = try await store.merge(record, logImport: false)
            if merged != record { differs.append("\(record.type)/\(record.id)") }
        }
        try await store.addChangeLog(contents.changeLog)
        return RestoreReport(
            restored: contents.records.count - contents.tombstones,
            tombstones: contents.tombstones, changeLogLines: contents.changeLog.count,
            unknownTypeRecords: contents.unknownTypeRecords, differsFromBackup: differs)
    }
}
