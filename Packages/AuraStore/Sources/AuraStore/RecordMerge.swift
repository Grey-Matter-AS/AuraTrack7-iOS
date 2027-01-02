// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel

/// One field of a versioned record: a value and the stamp of the edit that made it.
public struct FieldValue: Sendable, Hashable, Codable {
    public var value: AuraJSON
    public var stamp: Stamp

    public init(value: AuraJSON, stamp: Stamp) {
        self.value = value
        self.stamp = stamp
    }
}

/// A versioned record: fields merged one by one, and a deletion that is final
/// (docs/spec/merge.md#merging-two-copies-of-a-record).
public struct VersionedRecord: Sendable, Hashable, Codable {
    public var id: String
    public var type: String
    public var fields: [String: FieldValue]
    public var deletedAt: Stamp?

    public init(id: String, type: String, fields: [String: FieldValue], deletedAt: Stamp? = nil) {
        self.id = id
        self.type = type
        self.fields = fields
        self.deletedAt = deletedAt
    }

    public var isDeleted: Bool { deletedAt != nil }
}

public enum MergeError: Error, Sendable, Equatable {
    /// Two copies with another id or type: nothing is merged.
    case differentRecords
}

/// Merging is a maximum over a total order: commutative, associative and idempotent, so any two
/// devices that meet converge on the same data, in any order, any number of times.
public enum RecordMerge {
    /// Rank rules: for a field, the listed values in order of strength; the first wins whatever the
    /// clocks say, and a value not listed loses to any listed one. The only rule is the dose-log
    /// status.
    public static let doseLogRules: [String: [String]] = [
        "status": ["taken", "early", "late", "assumed", "missed"]
    ]

    /// A Care Circle device's removal is final whatever the clocks say (docs/spec/sync.md rule 4).
    public static let careCircleDeviceRules: [String: [String]] = ["state": ["removed", "active"]]

    /// The rank rules of a record type.
    public static func rules(forType type: String) -> [String: [String]] {
        switch type {
        case "doseLog": doseLogRules
        case "careCircleDevice": careCircleDeviceRules
        default: [:]
        }
    }

    public static func merge(
        _ a: VersionedRecord, _ b: VersionedRecord, rules: [String: [String]] = [:]
    ) throws -> VersionedRecord {
        guard a.id == b.id, a.type == b.type else { throw MergeError.differentRecords }
        var fields = a.fields
        for (name, theirs) in b.fields {
            if let ours = fields[name] {
                fields[name] = winner(ours, theirs, order: rules[name])
            } else {
                fields[name] = theirs
            }
        }
        let deletedAt = [a.deletedAt, b.deletedAt].compactMap { $0 }.max()
        return VersionedRecord(id: a.id, type: a.type, fields: fields, deletedAt: deletedAt)
    }

    /// The larger by rank, then stamp, then the value's stable text.
    private static func winner(_ a: FieldValue, _ b: FieldValue, order: [String]?) -> FieldValue {
        let rankA = rank(a.value, order), rankB = rank(b.value, order)
        if rankA != rankB { return rankA > rankB ? a : b }
        if a.stamp != b.stamp { return a.stamp > b.stamp ? a : b }
        return b.value.stableText.bytewiseLess(than: a.value.stableText) ? a : b
    }

    private static func rank(_ value: AuraJSON, _ order: [String]?) -> Int {
        guard let order else { return 0 }
        guard let text = value.stringValue, let index = order.firstIndex(of: text) else { return 0 }
        return order.count - index
    }

    /// Append-only records (medication changes, the change log) merge as a union by id. The same id
    /// with different content is reported, and the one whose stable text is smaller is kept so that
    /// all devices still agree. The result is ordered by id.
    public static func unionAppendOnly(
        _ a: [AuraJSON], _ b: [AuraJSON]
    ) -> (merged: [AuraJSON], conflicts: [String]) {
        var byId: [String: AuraJSON] = [:]
        var conflicts: Set<String> = []
        for item in a + b {
            guard let id = item.objectValue?["id"]?.stringValue else { continue }
            if let existing = byId[id], existing != item {
                conflicts.insert(id)
                if item.stableText.bytewiseLess(than: existing.stableText) { byId[id] = item }
            } else {
                byId[id] = item
            }
        }
        let ids = byId.keys.sorted { $0.bytewiseLess(than: $1) }
        return (ids.compactMap { byId[$0] }, ids.filter { conflicts.contains($0) })
    }
}
