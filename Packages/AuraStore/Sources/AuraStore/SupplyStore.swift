// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// The medication supply's entries (docs/spec/rules.md#medication-supply): a box added, or the
/// amount counted now. An entry can be changed or deleted for a mistake; the change log and the
/// tombstone keep what happened.
extension RecordStore {
    /// A patient's supply entries (all patients when nil), oldest first.
    public func supplyEntries(patientId: String? = nil) -> [MedicationSupply] {
        records(ofType: MedicationSupply.type)
            .compactMap { MedicationSupply(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted { ($0.atMs, $0.id) < ($1.atMs, $1.id) }
    }

    /// Supply entries this version cannot read: kept, and counted with the medicine records.
    public func supplyEntriesNotShown() -> Int {
        records(ofType: MedicationSupply.type).count - supplyEntries().count
    }

    @discardableResult
    public func addSupply(_ entry: MedicationSupply) throws -> String {
        try create(type: MedicationSupply.type, values: entry.fields).id
    }

    /// Changes an entry made by mistake. Only the fields this version writes are changed.
    public func editSupply(_ entry: MedicationSupply) throws {
        try update(type: MedicationSupply.type, id: entry.id, changes: entry.fields)
    }

    public func deleteSupply(id: String) throws {
        try delete(type: MedicationSupply.type, id: id)
    }
}
