// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraStore
import CryptoKit
import Foundation

/// An update passed as a file or as QR codes, when two devices cannot meet (docs/spec/sync.md
/// rules 21, 22).
public enum SyncUpdate {
    public static let format = "auratrack.update"
    public static let fileExtension = "atupd"
    public static let qrPrefix = "AT7U1/"
    public static let qrPartBytes = 900
    public static let qrDays = 7

    struct Content: Codable {
        var format: String
        var v: Int
        var householdId: String
        var epoch: Int
        var from: String
        var madeAt: Int64
        var records: [VersionedRecord]
    }

    struct FileForm: Codable {
        var format: String
        var v: Int
        var epoch: Int
        var iv: String
        var ct: String
    }

    /// What opening an update did.
    public struct Opened: Sendable, Equatable {
        public var from: String
        public var madeAt: Int64
        public var records: Int
        public var changed: Int
        public var refused: [String]
        public var keysChanged: Bool
    }

    static func aad(householdId: String, epoch: Int) -> Data {
        Data("update:\(householdId):\(epoch)".utf8)
    }

    /// The sealed bytes (`epoch` 4 bytes, `iv` 12, `ct`+tag) of an update holding these records.
    static func seal(_ records: [VersionedRecord], household: Household) async throws -> (Data, Int)
    {
        guard let membership = await household.membership, let key = membership.currentKey else {
            throw SyncError.notInHousehold
        }
        let content = Content(
            format: format, v: 1, householdId: membership.householdId, epoch: membership.epoch,
            from: household.deviceId, madeAt: await household.nowMilliseconds, records: records)
        let json = try JSONEncoder().encode(content)
        let packed = try (json as NSData).compressed(using: .lzfse) as Data
        let box = try AES.GCM.seal(
            packed, using: SymmetricKey(data: key),
            authenticating: aad(householdId: membership.householdId, epoch: membership.epoch))
        var epochBytes = UInt32(membership.epoch).bigEndian
        let header = Data(bytes: &epochBytes, count: 4)
        return (header + Data(box.nonce) + box.ciphertext + box.tag, records.count)
    }

    /// What an update may hold (D-32, sharing.md rule 18): the household-wide records, and a
    /// person's records only where `target` may hold them; without a target, only what every
    /// other active device may hold (anyone in the household can open it).
    static func shareable(_ records: [VersionedRecord], household: Household, target: String?)
        async -> [VersionedRecord]
    {
        let policy = await household.sharingPolicy()
        let me = household.deviceId
        let targets =
            target.map { [$0] }
            ?? policy.devices.values.filter { !$0.removed && $0.id != me }.map(\.id)
        return records.compactMap { record in
            if SharingPolicy.isHouseholdWide(record) { return record }
            guard targets.allSatisfy({ policy.mayHold(record, device: $0) }) else { return nil }
            return targets.reduce(record) { policy.projected($0, for: $1) }
        }
    }

    /// An update file holding every record it may (tombstones too); `target` a device id.
    public static func makeFile(household: Household, for target: String? = nil) async throws
        -> Data
    {
        let records = await shareable(
            await household.store.allRecords(), household: household, target: target)
        let (sealed, _) = try await seal(records, household: household)
        let epoch = Int(sealed.prefix(4).reduce(0) { $0 << 8 | UInt32($1) })
        let body = sealed.dropFirst(4)
        let form = FileForm(
            format: format, v: 1, epoch: epoch, iv: Base64URL.encode(body.prefix(12)),
            ct: Base64URL.encode(body.dropFirst(12)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(form)
    }

    /// QR code texts holding the records changed in the last 7 days.
    public static func makeCodes(household: Household, for target: String? = nil) async throws
        -> [String]
    {
        let since = await household.nowMilliseconds - Int64(qrDays) * 86_400_000
        let records = await shareable(
            await household.store.allRecords().filter { ($0.latestStamp?.wall ?? 0) >= since },
            household: household, target: target)
        let (sealed, _) = try await seal(records, household: household)
        let id = SyncCrypto.random(4).hex
        let parts = stride(from: 0, to: sealed.count, by: qrPartBytes).map {
            sealed.subdata(in: $0..<min($0 + qrPartBytes, sealed.count))
        }
        return parts.enumerated().map { index, part in
            "\(qrPrefix)\(index + 1)/\(parts.count)/\(id)/\(Base64URL.encode(part))"
        }
    }

    /// Collects QR code parts in any order.
    public struct Collector: Sendable, Equatable {
        public private(set) var id: String?
        public private(set) var total = 0
        private var parts: [Int: Data] = [:]

        public init() {}

        public var count: Int { parts.count }
        public var isComplete: Bool { total > 0 && parts.count == total }

        /// Adds one scanned text; false when it is not a part of this update.
        public mutating func add(_ text: String) -> Bool {
            let pieces = text.split(separator: "/", omittingEmptySubsequences: false)
            guard text.hasPrefix(qrPrefix), pieces.count == 5, let index = Int(pieces[1]),
                let total = Int(pieces[2]), total > 0, (1...total).contains(index),
                let data = Base64URL.decode(String(pieces[4]))
            else { return false }
            let id = String(pieces[3])
            if self.id != id {
                self.id = id
                self.total = total
                parts = [:]
            }
            parts[index] = data
            return true
        }

        public var sealed: Data? {
            guard isComplete else { return nil }
            return (1...total).compactMap { parts[$0] }.reduce(Data(), +)
        }
    }

    /// Opens an update file and merges it.
    public static func openFile(_ data: Data, household: Household) async throws -> Opened {
        guard let form = try? JSONDecoder().decode(FileForm.self, from: data),
            form.format == format,
            form.v == 1, let iv = Base64URL.decode(form.iv), let ct = Base64URL.decode(form.ct)
        else { throw SyncError.damaged }
        var epochBytes = UInt32(form.epoch).bigEndian
        return try await open(Data(bytes: &epochBytes, count: 4) + iv + ct, household: household)
    }

    /// Opens collected QR codes and merges them.
    public static func open(_ sealed: Data, household: Household) async throws -> Opened {
        guard let membership = await household.membership, sealed.count > 4 + 12 + 16 else {
            throw SyncError.damaged
        }
        let epoch = Int(sealed.prefix(4).reduce(0) { $0 << 8 | UInt32($1) })
        // Only the current epoch: an older key may be held by a removed device (rule 22).
        guard epoch == membership.epoch, let key = membership.key(epoch: epoch) else {
            throw SyncError.damaged
        }
        let body = sealed.dropFirst(4)
        guard
            let box = try? AES.GCM.SealedBox(
                nonce: AES.GCM.Nonce(data: body.prefix(12)),
                ciphertext: body.dropFirst(12).dropLast(16),
                tag: body.suffix(16)),
            let packed = try? AES.GCM.open(
                box, using: SymmetricKey(data: key),
                authenticating: aad(householdId: membership.householdId, epoch: epoch)),
            let json = try? (packed as NSData).decompressed(using: .lzfse) as Data,
            let content = try? JSONDecoder().decode(Content.self, from: json),
            content.format == format, content.v == 1, content.householdId == membership.householdId
        else { throw SyncError.damaged }
        // Household-wide records first, then only what this device may hold (sharing.md 19).
        let wide = content.records.filter(SharingPolicy.isHouseholdWide)
        var applied = await SyncSession.apply(
            wide, refusedByMode: 0, to: household.store, myId: household.deviceId, since: nil)
        let policy = await household.sharingPolicy()
        let mine = content.records.filter {
            !SharingPolicy.isHouseholdWide($0) && policy.mayHold($0, device: household.deviceId)
        }
        applied.add(
            await SyncSession.apply(
                mine.map { policy.projected($0, for: household.deviceId) }, refusedByMode: 0,
                to: household.store, myId: household.deviceId, since: nil, policy: policy))
        let keysChanged = try await household.adoptKeys()
        return Opened(
            from: content.from, madeAt: content.madeAt, records: content.records.count,
            changed: applied.changed, refused: applied.refused, keysChanged: keysChanged)
    }
}
