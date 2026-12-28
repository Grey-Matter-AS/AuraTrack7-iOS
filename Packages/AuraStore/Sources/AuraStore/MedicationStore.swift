// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

/// What the medicine screens read and write (docs/spec/rules.md#changing-a-medication,
/// #the-days-doses). Records this version cannot read are kept and counted, never dropped.
extension RecordStore {
    // MARK: Reading

    /// Live medicines of a patient (all patients when `patientId` is nil), by name.
    public func medications(patientId: String? = nil) -> [Medication] {
        records(ofType: Medication.type)
            .compactMap { Medication(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted {
                ($0.name.localizedLowercase, $0.id) < ($1.name.localizedLowercase, $1.id)
            }
    }

    public func medication(id: String) -> Medication? {
        guard let record = record(type: Medication.type, id: id), !record.isDeleted else {
            return nil
        }
        return Medication(id: id, fields: record.fields.mapValues(\.value))
    }

    /// Change records, oldest first by when they took effect.
    public func medicationChanges(patientId: String? = nil) -> [MedicationChange] {
        records(ofType: MedicationChange.type)
            .compactMap { MedicationChange(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted {
                ($0.effectiveAtMs, $0.recordedAtMs, $0.id)
                    < ($1.effectiveAtMs, $1.recordedAtMs, $1.id)
            }
    }

    public func doseLogs(patientId: String? = nil) -> [DoseLog] {
        records(ofType: DoseLog.type)
            .compactMap { DoseLog(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { patientId == nil || $0.patientId == patientId }
            .sorted { ($0.takenAtMs, $0.id) < ($1.takenAtMs, $1.id) }
    }

    /// Medicine, change and dose records this version cannot read: kept, and said on screen.
    public func medicineRecordsNotShown() -> Int {
        let medicines = records(ofType: Medication.type).count - medications().count
        let changes =
            records(ofType: MedicationChange.type).count - medicationChanges().count
        let doses = records(ofType: DoseLog.type).count - doseLogs().count
        return medicines + changes + doses + supplyEntriesNotShown()
    }

    /// The ids of dose logs changed after they were written (Dose History's "Edited").
    public func editedDoseLogIds() -> Set<String> {
        Set(
            changeLogEntries().filter { $0.recordType == DoseLog.type && $0.kind == .update }
                .map(\.recordId))
    }

    // MARK: Writing

    /// Writes a confirmed change: the medicine, then its change record. If the change record
    /// cannot be written, the medicine is put back as it was (a new one is removed), so there is
    /// never a change without its record. Returns the medicine's id.
    @discardableResult
    public func apply(_ plan: MedicationChanges.Plan) throws -> String {
        var change = plan.change
        if plan.isNew {
            let created = try create(type: Medication.type, values: plan.medication.fields)
            change.medicationId = created.id
            do {
                try create(type: MedicationChange.type, values: change.fields)
            } catch {
                try? delete(type: Medication.type, id: created.id)
                throw error
            }
            return created.id
        }
        let id = plan.medication.id
        guard let before = record(type: Medication.type, id: id), !before.isDeleted else {
            throw StoreError.notFound
        }
        let next = plan.medication.fields
        try update(type: Medication.type, id: id, changes: next)
        do {
            try create(type: MedicationChange.type, values: change.fields)
        } catch {
            let previous = next.keys.reduce(into: [String: AuraJSON]()) {
                $0[$1] = before.fields[$1]?.value ?? .null
            }
            try? update(type: Medication.type, id: id, changes: previous)
            throw error
        }
        return id
    }

    /// Writes dose logs (marked taken, an extra dose).
    public func logDoses(_ logs: [DoseLog]) throws {
        for log in logs { try create(type: DoseLog.type, values: log.fields) }
    }

    /// Changes a logged dose from Dose History: status, time and note. Shown as "Edited".
    public func editDose(id: String, status: String, takenAtMs: Int64, note: String) throws {
        try update(
            type: DoseLog.type, id: id,
            changes: [
                "status": .string(status), "takenAt": .instant(takenAtMs), "note": .string(note),
            ])
    }

    /// A medicine entered by mistake: a tombstone. Its change records and doses stay.
    public func deleteMedication(id: String) throws {
        try delete(type: Medication.type, id: id)
    }

    /// Fills in doses never logged (docs/spec/rules.md#scheduled-doses-and-their-status 4):
    /// `missed`, or `assumed` with "assume doses taken" on. Running it again writes nothing new.
    /// Returns how many were written.
    @discardableResult
    public func fillInMissedDoses(
        nowMs: Int64, assume: Bool, assumeSince: String?, zone: TimeZone
    ) throws -> Int {
        let medicines = medications()
        let byId = Dictionary(medicines.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let drafts = DoseRules.planMissed(
            nowMs: nowMs, medications: medicines, changes: medicationChanges(), logs: doseLogs(),
            assume: assume, assumeSince: assumeSince, zone: zone)
        for draft in drafts {
            try create(
                type: DoseLog.type,
                values: DoseLog(
                    patientId: byId[draft.medicationId]?.patientId ?? "",
                    medicationId: draft.medicationId, scheduledTime: draft.scheduledTime,
                    scheduledDay: draft.day, takenAtMs: draft.slotMs, status: draft.status.rawValue,
                    doseSnapshot: draft.dose, unitSnapshot: draft.unit
                ).fields)
        }
        return drafts.count
    }
}
