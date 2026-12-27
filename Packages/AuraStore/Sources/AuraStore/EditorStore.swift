// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation

/// One line of a record's edit history (F-311): when, what kind of change, which fields.
public struct EditHistoryLine: Sendable, Equatable, Identifiable {
    public let id: String
    public let atMs: Int64
    public let kind: ChangeLogEntry.Kind
    public let fields: [String]
}

/// What the seizure editor and its screens read and write (docs/spec/editor.md).
extension RecordStore {
    // MARK: Seizures

    public func seizure(id: String) -> SeizureRecord? {
        guard let record = record(type: SeizureRecord.type, id: id), !record.isDeleted else {
            return nil
        }
        return SeizureRecord(id: id, fields: record.fields.mapValues(\.value))
    }

    /// Every live seizure of a patient (all patients when `patientId` is nil), newest first.
    public func seizures(patientId: String? = nil) -> [SeizureRecord] {
        records(ofType: SeizureRecord.type)
            .compactMap { SeizureRecord(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted { $0.start.atMs > $1.start.atMs }
    }

    /// Saves the editor's patch: only the fields it holds are written; an empty patch writes
    /// nothing (docs/spec/editor.md#patch).
    /// Saves an edit. With `expecting` (the fields as they were when the editor opened), the
    /// edit is refused if any field it writes changed meanwhile (a replay merged while the
    /// editor was open), so nothing that arrived is overwritten. Checked and written in one step.
    public func saveSeizure(
        id: String, patch: [String: AuraJSON], expecting: [String: AuraJSON]? = nil
    ) throws {
        guard !patch.isEmpty else { return }
        if let expecting {
            let current = record(type: SeizureRecord.type, id: id)?.fields ?? [:]
            for key in patch.keys where current[key]?.value != expecting[key] {
                throw EditorStoreError.changedMeanwhile
            }
        }
        try update(type: SeizureRecord.type, id: id, changes: patch)
    }

    /// The edit history of a record, oldest first.
    public func editHistory(type: String, id: String) -> [EditHistoryLine] {
        changeLogEntries().filter { $0.recordType == type && $0.recordId == id }.map {
            EditHistoryLine(id: $0.id, atMs: $0.at, kind: $0.kind, fields: $0.fields)
        }
    }

    // MARK: Profiles

    public func profiles(patientId: String) -> [SeizureProfile] {
        SeizureProfile.ordered(
            records(ofType: SeizureProfile.type)
                .compactMap { SeizureProfile(id: $0.id, fields: $0.fields.mapValues(\.value)) }
                .filter { $0.patientId == patientId })
    }

    /// A new profile goes last. Refused when the patient already has 12.
    @discardableResult
    public func addProfile(
        patientId: String, name: String, ilae: IlaeAnswers, signs: [SignItem]
    ) throws -> SeizureProfile {
        let existing = profiles(patientId: patientId)
        guard existing.count < SeizureProfile.maxCount else {
            throw EditorStoreError.tooManyProfiles
        }
        let profile = SeizureProfile(
            id: UUID().uuidString.lowercased(), patientId: patientId,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), ilae: ilae, signs: signs,
            position: (existing.map(\.position).max() ?? -1) + 1)
        guard !profile.name.isEmpty else { throw EditorStoreError.emptyName }
        try create(type: SeizureProfile.type, id: profile.id, values: profile.fields)
        return profile
    }

    public func saveProfile(_ profile: SeizureProfile) throws {
        guard !profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw EditorStoreError.emptyName
        }
        try saveChanged(type: SeizureProfile.type, id: profile.id, fields: profile.fields) {
            SeizureProfile(id: profile.id, fields: $0)?.fields
        }
    }

    /// Writes only the fields whose value, as this version reads it, changed; each written over
    /// the stored value, so keys and entries this version does not read are kept (D-18).
    private func saveChanged(
        type: String, id: String, fields: [String: AuraJSON],
        read: ([String: AuraJSON]) -> [String: AuraJSON]?
    ) throws {
        let stored = record(type: type, id: id)?.fields.mapValues(\.value) ?? [:]
        let before = read(stored) ?? [:]
        var changes: [String: AuraJSON] = [:]
        for (key, value) in fields where before[key] != value {
            // A value a newer version recorded details about is not changed or removed here.
            if case .array(let items) = value, case .array(let old)? = stored[key] {
                let staying = items.compactMap { SignItem(json: $0) }
                let lost = old.contains { entry in
                    guard let item = SignItem(json: entry), entry.hasKeys(beyond: item.json)
                    else { return false }
                    return !staying.contains(item)
                }
                if lost { throw EditorStoreError.newerDetails }
            } else if let old = stored[key], old.hasKeys(beyond: before[key]) {
                throw EditorStoreError.newerDetails
            }
            if case .array(let items) = value, case .array(let old)? = stored[key] {
                changes[key] = .array(Self.keepingUnknown(signs: items, over: old))
            } else {
                changes[key] = value.keepingUnknown(over: stored[key])
            }
        }
        guard !changes.isEmpty else { return }
        try update(type: type, id: id, changes: changes)
    }

    /// A list of signs (a profile's signs, a set's items) written over the stored one: each
    /// keeps what a newer version added to the stored entry with the same code and phase, and
    /// stored entries this version cannot read stay at the end (D-18).
    static func keepingUnknown(signs: [AuraJSON], over stored: [AuraJSON]) -> [AuraJSON] {
        var unused = stored.filter { SignItem(json: $0) != nil }
        let kept = signs.map { sign -> AuraJSON in
            guard let item = SignItem(json: sign),
                let at = unused.firstIndex(where: { SignItem(json: $0) == item })
            else { return sign }
            return sign.keepingUnknown(over: unused.remove(at: at))
        }
        return kept + stored.filter { SignItem(json: $0) == nil }
    }

    /// Writes the positions in the order given.
    public func reorderProfiles(_ ids: [String]) throws {
        for (position, id) in ids.enumerated() {
            try update(type: SeizureProfile.type, id: id, changes: ["position": .int(position)])
        }
    }

    // MARK: Saved sets

    public func symptomSets(patientId: String) -> [SymptomSet] {
        records(ofType: SymptomSet.type)
            .compactMap { SymptomSet(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    @discardableResult
    public func addSymptomSet(patientId: String, name: String, items: [SignItem]) throws
        -> SymptomSet
    {
        guard !items.isEmpty else { throw EditorStoreError.emptySet }
        let set = SymptomSet(
            id: UUID().uuidString.lowercased(), patientId: patientId,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines), items: items)
        try create(type: SymptomSet.type, id: set.id, values: set.fields)
        return set
    }

    public func saveSymptomSet(_ set: SymptomSet) throws {
        guard !set.items.isEmpty else { throw EditorStoreError.emptySet }
        try saveChanged(type: SymptomSet.type, id: set.id, fields: set.fields) {
            SymptomSet(id: set.id, fields: $0)?.fields
        }
    }

    // MARK: Own codes

    public func customCodes(kind: String) -> [CustomCode] {
        records(ofType: CustomCode.type)
            .compactMap { CustomCode(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.kind == kind }
            .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    /// A new own code, or the existing one with the same label (no two with one name).
    @discardableResult
    public func addCustomCode(kind: String, label: String, parentCode: String? = nil) throws
        -> CustomCode
    {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw EditorStoreError.emptyName }
        if let same = customCodes(kind: kind).first(where: {
            $0.label.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive])
                == .orderedSame
        }) {
            return same
        }
        let code = CustomCode.new(
            id: UUID().uuidString.lowercased(), kind: kind, label: trimmed, parentCode: parentCode)
        try create(type: CustomCode.type, id: code.id, values: code.fields)
        return code
    }

    // MARK: Between seizures

    public func interictalEvents(patientId: String? = nil) -> [InterictalEvent] {
        records(ofType: InterictalEvent.type)
            .compactMap { InterictalEvent(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted { $0.occurredAtMs > $1.occurredAtMs }
    }

    /// Refused when it is in the future (docs/spec/editor.md#sets).
    @discardableResult
    public func addInterictalEvent(_ event: InterictalEvent, nowMs: Int64) throws
        -> InterictalEvent
    {
        guard event.occurredAtMs <= nowMs else { throw EditorStoreError.inTheFuture }
        try create(type: InterictalEvent.type, id: event.id, values: event.fields)
        return event
    }

    public func saveInterictalEvent(_ event: InterictalEvent, nowMs: Int64) throws {
        guard event.occurredAtMs <= nowMs else { throw EditorStoreError.inTheFuture }
        try update(type: InterictalEvent.type, id: event.id, changes: event.fields)
    }
}

public enum EditorStoreError: Error, Sendable, Equatable {
    /// The seizure changed while the editor was open; nothing was written.
    case changedMeanwhile
    /// The edit would change or remove something a newer version of the app recorded details
    /// about that this version does not read; nothing was written (update the app to edit it).
    case newerDetails
    case tooManyProfiles
    case emptyName
    case emptySet
    case inTheFuture
}
