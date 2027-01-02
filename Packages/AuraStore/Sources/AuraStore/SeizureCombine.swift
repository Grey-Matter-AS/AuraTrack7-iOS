// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// Combine (D-35, Recorded Twice): one seizure saved twice, on two devices, becomes one record.
/// Only when asked, never automatically. Nothing is lost: the other record stays as a tombstone
/// with `combinedInto`, its fields kept.
public struct SeizureCombinePlan: Sendable, Equatable {
    /// The record that stays: the one with the watch's heart rate, else the earliest Start.
    public let keptId: String
    /// The record that becomes a tombstone pointing at the kept one.
    public let otherId: String
    /// The kept record's Start moves to the other's, which is earlier.
    public let takesEarlierStart: Bool
    /// Fields that differ and keep the kept record's value (shown before confirming): names of
    /// stored fields, for the screen to describe.
    public let differing: [String]
}

extension RecordStore {
    /// Fields that Combine settles itself, or that tell records apart rather than describe the
    /// seizure.
    static let combineSettled: Set<String> = [
        "phases", "notes", "quickNotes", "heartRate", "recordingEvents", "dataVersion",
        "recordedOnWatch", "recordedWhileLocked", "recordedBy", "status",
    ]

    /// What combining two records would do, or nil when they may not be combined: both must be
    /// the same person's saved seizures (not running, not deleted, not cancelled).
    public func combinePlan(_ first: String, _ second: String) -> SeizureCombinePlan? {
        guard first != second,
            let a = record(type: SeizureRecord.type, id: first),
            let b = record(type: SeizureRecord.type, id: second),
            Self.mayCombine(a), Self.mayCombine(b),
            a.fields["patientId"]?.value == b.fields["patientId"]?.value,
            let startA = SeizureRecordMapper.phases(of: a)?.startMs,
            let startB = SeizureRecordMapper.phases(of: b)?.startMs
        else { return nil }
        let heartA = Self.hasHeartRate(a)
        let heartB = Self.hasHeartRate(b)
        let keepA: Bool =
            heartA != heartB ? heartA : (startA != startB ? startA < startB : first < second)
        let (kept, other) = keepA ? (a, b) : (b, a)
        let keptStart = keepA ? startA : startB
        let otherStart = keepA ? startB : startA
        let names = Set(kept.fields.keys).union(other.fields.keys).subtracting(Self.combineSettled)
        let differing = names.filter {
            kept.fields[$0]?.value != other.fields[$0]?.value
        }.sorted()
        return SeizureCombinePlan(
            keptId: kept.id, otherId: other.id, takesEarlierStart: otherStart < keptStart,
            differing: differing)
    }

    /// Combines two records of one seizure (D-35). Keeps the earliest Start and the watch's heart
    /// rate, joins notes and quick notes from both; the other record becomes a tombstone with
    /// `combinedInto`. Returns the kept id.
    @discardableResult
    public func combineSeizures(_ first: String, _ second: String) throws -> String {
        guard let plan = combinePlan(first, second),
            let kept = record(type: SeizureRecord.type, id: plan.keptId),
            let other = record(type: SeizureRecord.type, id: plan.otherId)
        else { throw StoreError.notFound }
        var changes: [String: AuraJSON] = [:]
        if plan.takesEarlierStart,
            var phases = kept.fields["phases"]?.value.objectValue,
            let start = other.fields["phases"]?.value.objectValue?["start"]
        {
            phases["start"] = start
            changes["phases"] = .object(phases)
        }
        // Notes in the order the records started: the earlier one's first.
        let inOrder = plan.takesEarlierStart ? [other, kept] : [kept, other]
        let notes = inOrder.compactMap { $0.fields["notes"]?.value.stringValue }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var uniqueNotes: [String] = []
        for note in notes where !uniqueNotes.contains(note) { uniqueNotes.append(note) }
        let joined = uniqueNotes.joined(separator: "\n\n")
        if joined != (kept.fields["notes"]?.value.stringValue ?? "") {
            changes["notes"] = .string(joined)
        }
        let keptNotes = Self.items(kept.fields["quickNotes"]?.value)
        let otherNotes = Self.items(other.fields["quickNotes"]?.value)
        let keptIds = Set(keptNotes.compactMap { $0.objectValue?["id"]?.stringValue })
        let added = otherNotes.filter { note in
            guard let id = note.objectValue?["id"]?.stringValue else {
                return !keptNotes.contains(note)
            }
            return !keptIds.contains(id)
        }
        if !added.isEmpty { changes["quickNotes"] = .array(keptNotes + added) }
        if !changes.isEmpty {
            _ = try update(type: SeizureRecord.type, id: kept.id, changes: changes)
        }
        _ = try update(
            type: SeizureRecord.type, id: other.id, changes: ["combinedInto": .string(kept.id)])
        try delete(type: SeizureRecord.type, id: other.id)
        return kept.id
    }

    static func mayCombine(_ record: VersionedRecord) -> Bool {
        guard !record.isDeleted else { return false }
        if record.fields["status"]?.value.stringValue == "in_progress" { return false }
        if record.fields["cancelled"]?.value == .bool(true) { return false }
        return true
    }

    static func items(_ value: AuraJSON?) -> [AuraJSON] {
        if case .array(let items)? = value { return items }
        return []
    }

    static func hasHeartRate(_ record: VersionedRecord) -> Bool {
        guard let value = record.fields["heartRate"]?.value else { return false }
        return value != .null
    }
}
