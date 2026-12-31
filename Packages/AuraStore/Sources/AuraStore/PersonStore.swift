// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import Foundation

public enum PersonStoreError: Error, Sendable, Equatable {
    /// The last person cannot be removed.
    case lastPerson
    /// A value the setting does not allow; nothing was written.
    case invalidSetting(String)
    /// An EEG session is already running for this person.
    case sessionRunning
}

/// People, settings, wellbeing and the EEG diary (docs/spec/rules.md#settings, #wellbeing,
/// #eeg-diary). Records this version cannot read are kept, never dropped.
extension RecordStore {
    // MARK: Settings

    /// Every setting record, ordered by when its value was written.
    public func settingRecords() -> [SettingRecord] {
        records(ofType: SettingRecord.type).compactMap { record in
            SettingRecord(
                id: record.id, fields: record.fields.mapValues(\.value),
                order: record.fields["value"]?.stamp.text ?? "")
        }
    }

    /// The values that count for this person on this device.
    public func settings(patientId: String) -> Settings.Resolved {
        Settings.resolve(settingRecords(), patientId: patientId, deviceId: deviceId)
    }

    /// Changes a setting: the record that counts now is changed, else a new one is made. A value
    /// the key does not allow is refused.
    public func setSetting(_ key: String, _ value: AuraJSON, patientId: String) throws {
        guard let definition = Settings.definitions[key], Settings.isValid(value, for: key) else {
            throw PersonStoreError.invalidSetting(key)
        }
        if let holder = Settings.holder(
            settingRecords(), key: key, patientId: patientId, deviceId: deviceId)
        {
            try update(type: SettingRecord.type, id: holder.id, changes: ["value": value])
        } else {
            let record = SettingRecord(
                patientId: patientId, deviceId: deviceId, scope: definition.scope.rawValue,
                key: key, value: value)
            try create(type: SettingRecord.type, values: record.fields)
        }
    }

    // MARK: People

    /// Live people, in the order they were added.
    public func patients() -> [Patient] {
        records(ofType: Patient.type)
            .sorted {
                let a = $0.fields[Self.dataVersionField]?.stamp
                let b = $1.fields[Self.dataVersionField]?.stamp
                if a != b, let a, let b { return a < b }
                return $0.id.bytewiseLess(than: $1.id)
            }
            .compactMap { Patient(id: $0.id, fields: $0.fields.mapValues(\.value)) }
    }

    /// The people, making the first one if there is none. One step on the store, so two loads at
    /// the same moment cannot each make a person.
    public func ensurePatient() throws -> [Patient] {
        if patients().isEmpty { try addPatient(Patient(name: "")) }
        return patients()
    }

    /// Adds a person; returns the new id. `id` keeps an id already given out (the first person's,
    /// reserved before anything was written for them).
    @discardableResult
    public func addPatient(_ patient: Patient, id given: String? = nil) throws -> String {
        let id = given ?? UUID().uuidString.lowercased()
        var stored = patient
        stored.id = id
        try create(type: Patient.type, id: id, values: stored.fields)
        return id
    }

    public func updatePatient(_ patient: Patient) throws {
        var changes = patient.fields
        changes["patientId"] = nil
        try update(type: Patient.type, id: patient.id, changes: changes)
    }

    /// The record types that belong to one person and go with them (the PWA's list). Medicine
    /// change records are only ever added to, so they stay.
    public static let personOwnedTypes = [
        "seizure", "interictalEvent", "symptomSet", "seizureProfile", "medication", "doseLog",
        "wellbeingEntry", "eegActivity", "eegSession", "customCode", "medicationSupply",
    ]

    /// Whether anything was written for a person id: a record of theirs or a setting of theirs.
    public func hasAnything(of patientId: String) -> Bool {
        if recordsOwned(by: patientId).total > 0 { return true }
        return settingRecords().contains {
            $0.patientId == patientId && Settings.definitions[$0.key]?.scope == .patient
        }
    }

    /// How many of a person's records go with them, and how many of those are seizures.
    public func recordsOwned(by patientId: String) -> (total: Int, seizures: Int) {
        var total = 0
        var seizures = 0
        for type in Self.personOwnedTypes {
            let count = records(ofType: type).filter {
                $0.fields["patientId"]?.value.stringValue == patientId
            }.count
            total += count
            if type == SeizureRecord.type { seizures = count }
        }
        return (total, seizures)
    }

    /// Removes a person and every record of theirs (tombstones), the person record last. Only
    /// with two or more people. Returns how many records went with them.
    @discardableResult
    public func removePatient(id: String) throws -> Int {
        guard patients().count >= 2 else { throw PersonStoreError.lastPerson }
        var removed = 0
        for type in Self.personOwnedTypes {
            for record in records(ofType: type)
            where record.fields["patientId"]?.value.stringValue == id {
                try delete(type: type, id: record.id)
                removed += 1
            }
        }
        try delete(type: Patient.type, id: id)
        return removed
    }

    // MARK: Wellbeing

    /// A person's check-ins, newest first.
    public func wellbeingEntries(patientId: String) -> [WellbeingEntry] {
        records(ofType: WellbeingEntry.type)
            .compactMap { WellbeingEntry(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId }
            .sorted { ($0.recordedAtMs, $0.id) > ($1.recordedAtMs, $1.id) }
    }

    /// Saves a check-in: a new one when its id is empty. Returns its id.
    @discardableResult
    public func saveWellbeing(_ entry: WellbeingEntry) throws -> String {
        if entry.id.isEmpty {
            return try create(type: WellbeingEntry.type, values: entry.fields).id
        }
        try update(type: WellbeingEntry.type, id: entry.id, changes: entry.fields)
        return entry.id
    }

    public func deleteWellbeing(id: String) throws {
        try delete(type: WellbeingEntry.type, id: id)
    }

    // MARK: EEG diary

    /// A person's sessions, newest first.
    public func eegSessions(patientId: String) -> [EegSession] {
        records(ofType: EegSession.type)
            .compactMap { EegSession(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId }
            .sorted { ($0.startMs, $0.id) > ($1.startMs, $1.id) }
    }

    /// Activities and seizure references, oldest first (all sessions when `sessionId` is nil).
    public func eegActivities(patientId: String, sessionId: String? = nil) -> [EegActivity] {
        records(ofType: EegActivity.type)
            .compactMap { EegActivity(id: $0.id, fields: $0.fields.mapValues(\.value)) }
            .filter { $0.patientId == patientId && (sessionId == nil || $0.sessionId == sessionId) }
            .sorted { ($0.startMs, $0.id) < ($1.startMs, $1.id) }
    }

    /// Starts a session; one at a time per person. Returns its id.
    @discardableResult
    public func startEegSession(_ session: EegSession) throws -> String {
        guard
            EegDiary.activeSession(
                eegSessions(patientId: session.patientId),
                patientId: session.patientId) == nil
        else { throw PersonStoreError.sessionRunning }
        var new = session
        new.status = "active"
        new.plannedEndMs = EegDiary.plannedEnd(
            startMs: session.startMs, preset: session.durationPreset,
            customHours: session.customHours)
        return try create(type: EegSession.type, values: new.fields).id
    }

    public func updateEegSession(_ session: EegSession) throws {
        try update(type: EegSession.type, id: session.id, changes: session.fields)
    }

    /// Ends a session; its open activities end at the same moment (rules.md#eeg-diary 6).
    public func endEegSession(
        id: String, patientId: String, atMs: Int64, momentCodes: Set<String> = []
    ) throws {
        for open in EegDiary.openEntries(
            eegActivities(patientId: patientId, sessionId: id), sessionId: id,
            momentCodes: momentCodes)
        {
            try stopEegActivity(open, atMs: atMs)
        }
        try update(
            type: EegSession.type, id: id,
            changes: ["status": .string("completed"), "actualEndTime": .instant(atMs)])
    }

    /// Adds an entry at any time in the session; the entries in `ending` end at its start, only
    /// when the person said so (rules.md#eeg-diary 3). Returns its id.
    @discardableResult
    public func addEegEntry(_ entry: EegActivity, ending: [EegActivity] = []) throws -> String {
        for open in ending where open.endMs == nil {
            try stopEegActivity(open, atMs: entry.startMs)
        }
        var new = entry
        if let end = entry.endMs { new = EegDiary.withEnd(entry, endMs: end) }
        return try create(type: EegActivity.type, values: new.fields).id
    }

    public func stopEegActivity(_ activity: EegActivity, atMs: Int64) throws {
        let ended = EegDiary.withEnd(activity, endMs: atMs)
        try update(
            type: EegActivity.type, id: activity.id,
            changes: [
                "endTime": .instant(ended.endMs),
                "durationSec": ended.durationSec.map(AuraJSON.int) ?? .null,
            ])
    }

    /// Saves a changed entry; its length follows its end.
    public func updateEegActivity(_ activity: EegActivity) throws {
        let changed = EegDiary.withEnd(activity, endMs: activity.endMs)
        try update(type: EegActivity.type, id: activity.id, changes: changed.fields)
    }

    public func deleteEegActivity(id: String) throws {
        try delete(type: EegActivity.type, id: id)
    }

    /// Deletes a session and its diary; the seizures stay in History, no longer tied to it. The
    /// session goes first, so the sweep cannot tie a freed seizure to it again.
    public func deleteEegSession(id: String, patientId: String) throws {
        try delete(type: EegSession.type, id: id)
        for activity in eegActivities(patientId: patientId, sessionId: id) {
            try delete(type: EegActivity.type, id: activity.id)
        }
        for seizure in seizures(patientId: patientId)
        where seizure.stored["eegSessionId"]?.stringValue == id {
            try update(type: SeizureRecord.type, id: seizure.id, changes: ["eegSessionId": .null])
        }
    }

    /// Ties seizures to the session they began in (docs/spec/rules.md#eeg-diary 4 and 5). Safe to
    /// run again. Returns whether anything was written.
    @discardableResult
    public func sweepEegLinks(nowMs: Int64, momentCodes: Set<String> = []) throws -> Bool {
        let sessions = records(ofType: EegSession.type)
            .compactMap { EegSession(id: $0.id, fields: $0.fields.mapValues(\.value)) }
        guard !sessions.isEmpty else { return false }
        let activities = records(ofType: EegActivity.type)
            .compactMap { EegActivity(id: $0.id, fields: $0.fields.mapValues(\.value)) }
        let seizures = seizures().map {
            EegDiary.SeizureInput(
                id: $0.id, patientId: $0.patientId, startMs: $0.start.atMs,
                seizureEndMs: $0.seizureEnd?.atMs, cancelled: $0.cancelled,
                eegSessionId: $0.stored["eegSessionId"]?.stringValue)
        }
        let plan = EegDiary.planLinks(
            sessions: sessions, activities: activities, seizures: seizures, nowMs: nowMs,
            momentCodes: momentCodes)
        for link in plan.links {
            try create(type: EegActivity.type, values: link.reference.fields)
            try update(
                type: SeizureRecord.type, id: link.seizureId,
                changes: ["eegSessionId": .string(link.sessionId)])
        }
        for stop in plan.stops {
            try update(
                type: EegActivity.type, id: stop.activityId,
                changes: ["endTime": .instant(stop.endMs), "durationSec": .int(stop.durationSec)])
        }
        for refresh in plan.refreshes {
            try update(
                type: EegActivity.type, id: refresh.activityId,
                changes: [
                    "endTime": .instant(refresh.endMs),
                    "durationSec": refresh.durationSec.map(AuraJSON.int) ?? .null,
                ])
        }
        return !plan.isEmpty
    }
}
