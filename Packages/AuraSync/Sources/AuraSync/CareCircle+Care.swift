// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraStore
import Foundation

/// The Care Circle as this device changes it (D-33, docs/spec/care-circle.md; N16c). Every change
/// is signed here and checked by `CareRules` before it is written, as every other device will.
extension CareCircle {
    /// The rules as this device sees them now. New states accepted are pinned.
    public func sharingPolicy() async -> SharingPolicy {
        let policy = SharingPolicy(
            records: await store.allRecords(), pins: pins, nowMs: nowMilliseconds)
        if policy.pins != pins { try? savePins(policy.pins) }
        return policy
    }

    /// The people who use this device.
    public func myPeople() async -> Set<String> {
        await sharingPolicy().people(of: deviceId)
    }

    // MARK: Care states

    /// Writes the next care state of a patient, made by `change` from the current one (or a first
    /// one), after checking it as every device will. Throws `notAllowed` otherwise.
    @discardableResult
    public func changeCare(
        of patient: String, cosignFrom request: CareState? = nil,
        _ change: @Sendable (inout CareState) -> Void
    ) async throws -> CareState {
        guard isMember else { throw SyncError.notInCareCircle }
        let policy = await sharingPolicy()
        let old = policy.care[patient]
        var next =
            request
            ?? {
                var made =
                    old
                    ?? CareState(patientId: patient, seq: 0, canConsent: true, caregivers: [])
                made.seq += 1
                made.cosign = nil
                change(&made)
                made.caregivers = Array(Set(made.caregivers)).sorted()
                return made
            }()
        if request == nil {
            next = try next.signed(
                by: deviceId, signingPrivate: identity.signingPrivate, nowMs: nowMilliseconds)
        } else {
            next = try next.cosigned(by: deviceId, signingPrivate: identity.signingPrivate)
        }
        let cosigner = next.cosign.map { policy.people(of: $0.by) } ?? []
        guard
            CareRules.allows(
                next, after: old, signer: policy.people(of: next.signedBy), cosigner: cosigner,
                patientHasDevice: !policy.activeDevices(of: patient).isEmpty)
        else { throw SyncError.notAllowed }
        try await store.create(type: CareTypes.careState, id: next.recordId, values: next.fields)
        var updated = pins
        updated.care[patient] = next
        try savePins(updated)
        return next
    }

    /// Links caregivers to a patient (rule 3).
    public func link(_ caregivers: [String], to patient: String) async throws {
        try await changeCare(of: patient) { $0.caregivers += caregivers }
    }

    /// Unlinks a caregiver. Oneself, or anyone when the patient decides alone; otherwise this makes
    /// a request a second caregiver agrees to (rule 11). Returns the request's id, if one was made.
    @discardableResult
    public func unlink(_ caregiver: String, from patient: String) async throws -> String? {
        let policy = await sharingPolicy()
        let mine = policy.people(of: deviceId)
        guard let state = policy.care[patient] else { throw SyncError.notAllowed }
        if mine.contains(caregiver) || state.canConsent {
            try await changeCare(of: patient) { $0.caregivers.removeAll { $0 == caregiver } }
            return nil
        }
        var proposed = state
        proposed.seq += 1
        proposed.cosign = nil
        proposed.caregivers.removeAll { $0 == caregiver }
        proposed = try proposed.signed(
            by: deviceId, signingPrivate: identity.signingPrivate, nowMs: nowMilliseconds)
        let request = try await store.create(
            type: CareTypes.careRequest,
            values: [
                "patientId": .string(patient), "kind": .string("unlink"),
                "target": .string(caregiver), "proposed": proposed.json,
                "by": .string(mine.sorted().first ?? ""), "at": .int(Int(nowMilliseconds)),
            ])
        return request.id
    }

    /// Asks a second caregiver to agree to deleting a patient (rule 12).
    public func requestDelete(_ patient: String) async throws -> String {
        let mine = await myPeople()
        let request = try await store.create(
            type: CareTypes.careRequest,
            values: [
                "patientId": .string(patient), "kind": .string("deletePatient"),
                "target": .string(patient), "proposed": .null,
                "by": .string(mine.sorted().first ?? ""), "at": .int(Int(nowMilliseconds)),
            ])
        return request.id
    }

    /// Agrees to a request (rule 11, 12). For an unlink, the change is cosigned and written; for a
    /// deletion, returns true and the app deletes the patient. The request is then closed.
    @discardableResult
    public func agree(toRequest id: String) async throws -> CareRequest {
        guard let record = await store.record(type: CareTypes.careRequest, id: id),
            let request = CareRequest(record: record)
        else { throw SyncError.notAllowed }
        let policy = await sharingPolicy()
        let mine = policy.people(of: deviceId)
        guard !mine.contains(request.by), !mine.contains(request.target),
            !mine.isDisjoint(with: policy.caregivers(of: request.patientId))
        else { throw SyncError.notAllowed }
        if request.kind == "unlink" {
            guard let proposed = request.proposed else { throw SyncError.notAllowed }
            try await changeCare(of: request.patientId, cosignFrom: proposed) { _ in }
        }
        try await store.delete(type: CareTypes.careRequest, id: id)
        return request
    }

    /// Closes a request without doing it.
    public func decline(request id: String) async throws {
        try await store.delete(type: CareTypes.careRequest, id: id)
    }

    /// Requests waiting for this device's people to agree.
    public func requests() async -> [CareRequest] {
        await store.records(ofType: CareTypes.careRequest).compactMap(CareRequest.init)
            .sorted { $0.atMs < $1.atMs }
    }

    /// "Can [name] consent?" (rules 8, 9): a caregiver's switch to No keeps Undo possible; the
    /// patient's own switch back is the Undo.
    public func setConsent(_ canConsent: Bool, for patient: String) async throws {
        let policy = await sharingPolicy()
        let wasConsenting = policy.care[patient]?.canConsent ?? true
        let byPatient = policy.people(of: deviceId).contains(patient)
        try await changeCare(of: patient) { state in
            state.canConsent = canConsent
            if !canConsent && wasConsenting && !byPatient { state.undoable = true }
            if canConsent { state.undoable = false }
            if byPatient { state.confirmed = true }
        }
    }

    public func setSharesReports(_ on: Bool, for patient: String) async throws {
        try await changeCare(of: patient) { $0.sharesReports = on }
    }

    /// The patient confirms on their own device, or agreed in person on a caregiver's (rule 13).
    public func confirmCare(of patient: String, inPerson: Bool) async throws {
        try await changeCare(of: patient) { state in
            state.confirmed = true
            state.inPerson = inPerson
        }
    }

    // MARK: Devices

    /// Writes the next device list of a person (rules 15–18).
    @discardableResult
    public func setDevices(
        of person: String, _ change: (inout PersonDevices) -> Void
    ) async throws -> PersonDevices {
        guard isMember else { throw SyncError.notInCareCircle }
        let policy = await sharingPolicy()
        let old = policy.personDevices[person]
        var next = old ?? PersonDevices(personId: person, seq: 0, devices: [])
        next.seq += 1
        change(&next)
        next = PersonDevices(
            personId: person, seq: next.seq, devices: next.devices, emergency: next.emergency)
        next = try next.signed(
            by: deviceId, signingPrivate: identity.signingPrivate, nowMs: nowMilliseconds)
        let gone = old.map { $0.devices.allSatisfy { policy.devices[$0]?.removed ?? true } } ?? true
        guard
            CareRules.allowsDevices(
                next, after: old, signerDevice: deviceId,
                signerDecides: policy.decidesDevices(deviceId, of: person),
                signerDecidesForLinked: policy.patients(caredForBy: person).contains {
                    policy.decides(deviceId, for: $0)
                },
                signerDecidesForAny: policy.decidesForAny(deviceId), oldDevicesGone: gone)
        else { throw SyncError.notAllowed }
        try await store.create(
            type: CareTypes.personDevices, id: next.recordId, values: next.fields)
        var updated = pins
        updated.devices[person] = next
        try savePins(updated)
        return next
    }

    /// Adds a device to a person, as an emergency phone or not.
    public func addDevice(_ device: String, to person: String, emergency: Bool = false)
        async throws
    {
        try await setDevices(of: person) { state in
            state.devices.append(device)
            if emergency { state.emergency.append(device) }
        }
    }

    /// Takes a device out of a person's list (and off their emergency phones), D-35.
    public func removeDevice(_ device: String, from person: String) async throws {
        try await setDevices(of: person) { state in
            state.devices.removeAll { $0 == device }
            state.emergency.removeAll { $0 == device }
        }
    }

    /// Marks a patient's own device as their emergency phone, or not.
    public func setEmergencyPhone(_ device: String, of patient: String, _ on: Bool) async throws {
        try await setDevices(of: patient) { state in
            state.emergency.removeAll { $0 == device }
            if on { state.emergency.append(device) }
        }
    }

    // MARK: People

    /// A new caregiver's name record; returns their person id.
    public func addCaregiver(
        name: String, phone: String = "", id: String = UUID().uuidString.lowercased()
    ) async throws -> String {
        if await store.record(type: CareTypes.caregiver, id: id) == nil {
            try await store.create(
                type: CareTypes.caregiver, id: id,
                values: [
                    "name": .string(String(name.prefix(80))),
                    "phone": .string(String(phone.prefix(40))),
                ])
        }
        return id
    }

    /// A Caregiver's name and phone, changed on the Care Circle page (D-35): the emergency plans
    /// that chose them show the new number without being changed.
    public func updateCaregiver(_ id: String, name: String, phone: String) async throws {
        guard let record = await store.record(type: CareTypes.caregiver, id: id),
            !record.isDeleted
        else { throw SyncError.notAllowed }
        var changes: [String: AuraJSON] = [:]
        let newName = String(name.prefix(80))
        let newPhone = String(phone.prefix(40))
        if record.fields["name"]?.value.stringValue != newName {
            changes["name"] = .string(newName)
        }
        if record.fields["phone"]?.value.stringValue != newPhone {
            changes["phone"] = .string(newPhone)
        }
        guard !changes.isEmpty else { return }
        _ = try await store.update(type: CareTypes.caregiver, id: id, changes: changes)
    }

    /// Caregivers' phone numbers this device holds, by person id (empty when none was given).
    public func caregiverPhones() async -> [String: String] {
        var phones: [String: String] = [:]
        for record in await store.records(ofType: CareTypes.caregiver) where !record.isDeleted {
            phones[record.id] = record.fields["phone"]?.value.stringValue ?? ""
        }
        return phones
    }

    /// Caregivers' names this device holds, by person id.
    public func caregiverNames() async -> [String: String] {
        var names: [String: String] = [:]
        for record in await store.records(ofType: CareTypes.caregiver) where !record.isDeleted {
            names[record.id] = record.fields["name"]?.value.stringValue ?? ""
        }
        return names
    }

    /// The patient's care log, newest first (rule 8).
    public func careLog(of patient: String) async -> [CareLogEntry] {
        await store.records(ofType: CareTypes.careLog).compactMap { record -> CareLogEntry? in
            guard !record.isDeleted,
                record.fields["patientId"]?.value.stringValue == patient,
                let kind = record.fields["kind"]?.value.stringValue
            else { return nil }
            return CareLogEntry(
                id: record.id, kind: kind, by: record.fields["by"]?.value.stringValue ?? "",
                atMs: Int64(record.fields["at"]?.value.intValue ?? 0),
                detail: record.fields["detail"]?.value.stringValue ?? "")
        }.sorted { $0.atMs > $1.atMs }
    }

    /// Notes a change in the patient's care log (rule 8): codes only. A line that cannot be saved
    /// now is kept and saved with the next one (or at the next reload), never dropped.
    public func logCare(_ kind: String, patient: String, detail: String = "") async {
        let by = await myPeople().sorted().first ?? ""
        unsavedCareLog.append([
            "patientId": .string(patient), "kind": .string(kind), "by": .string(by),
            "at": .int(Int(nowMilliseconds)), "detail": .string(detail),
        ])
        await saveCareLog()
    }

    /// Saves the care log lines still waiting, oldest first; the ones that fail stay waiting.
    public func saveCareLog() async {
        // One saver at a time: a second change while this one waits on the store only adds its
        // line, which this loop then saves, so no line is written twice.
        guard !savingCareLog else { return }
        savingCareLog = true
        defer { savingCareLog = false }
        while let values = unsavedCareLog.first {
            do {
                try await store.create(type: CareTypes.careLog, values: values)
            } catch {
                // Keep the order: once one fails, the rest wait behind it.
                return
            }
            unsavedCareLog.removeFirst()
        }
    }

    /// How many care log lines are waiting to be saved.
    public var careLogWaiting: Int { unsavedCareLog.count }
}

/// One line of a patient's care log (care-circle.md rule 8).
public struct CareLogEntry: Sendable, Equatable, Identifiable {
    public var id: String
    /// `link`, `unlink`, `consent`, `undo`, `export`, `inPerson`, `unlink`, `deletePatient`.
    public var kind: String
    public var by: String
    public var atMs: Int64
    public var detail: String
}

/// A change waiting for a second caregiver (care-circle.md rules 11, 12).
public struct CareRequest: Sendable, Equatable, Identifiable {
    public var id: String
    public var patientId: String
    /// `unlink` or `deletePatient`.
    public var kind: String
    public var target: String
    public var proposed: CareState?
    public var by: String
    public var atMs: Int64

    public init?(record: VersionedRecord) {
        guard record.type == CareTypes.careRequest, !record.isDeleted,
            let patient = record.fields["patientId"]?.value.stringValue,
            let kind = record.fields["kind"]?.value.stringValue,
            let target = record.fields["target"]?.value.stringValue
        else { return nil }
        id = record.id
        patientId = patient
        self.kind = kind
        self.target = target
        proposed = CareState(patientId: patient, json: record.fields["proposed"]?.value)
        by = record.fields["by"]?.value.stringValue ?? ""
        atMs = Int64(record.fields["at"]?.value.intValue ?? 0)
    }
}

/// What tidying did (sharing.md rule 22).
public struct SharingTidy: Sendable, Equatable {
    /// Copies this device let go of, because a home device holds them and this one may not.
    public var removed = 0
    /// Per person: records this device may not hold that have not reached home yet. Hidden, kept
    /// until they reach a home device, then removed. The only copy is never removed.
    public var waiting: [String: Int] = [:]
}

extension CareCircle {
    /// Lets go of copies this device may no longer hold (a withdrawal, an expiry, a grant never
    /// given) once a home device of their person holds that very version (rules 20, 22). Run after
    /// each session and after a grant changes. Never on a home device; never the only copy.
    @discardableResult
    public func tidy() async throws -> SharingTidy {
        let policy = await sharingPolicy()
        let confirmed = confirmedHome
        var result = SharingTidy()
        var stillHeld: Set<String> = []
        let all = await store.allRecords()
        // Read before any record goes, so a video still finds its seizure.
        let byVideo = SessionVideos.seizuresByVideo(all)
        for record in all {
            guard let person = SharingPolicy.person(of: record) else { continue }
            let key = RecordDigest.confirmedKey(record)
            if policy.mayHold(record, device: deviceId) || policy.isHome(deviceId, of: person) {
                if confirmed.contains(key) { stillHeld.insert(key) }
                continue
            }
            // A seizure stays while its video waits to go home: without it the video could no
            // longer be matched to its patient and would stay here unseen.
            if let video = SeizureVideo(json: record.fields["video"]?.value),
                let videos = videoStore, let print = videos.fingerprint(video.fileName),
                !confirmed.contains("video/\(video.fileName):\(print.hash)")
            {
                result.waiting[person, default: 0] += 1
                continue
            }
            if confirmed.contains(key) {
                try await store.removeHere(type: record.type, id: record.id)
                result.removed += 1
            } else {
                result.waiting[person, default: 0] += 1
            }
        }
        // Videos: a copy this device may no longer hold goes once a home device has it (rule 21).
        if let videos = videoStore {
            for name in videos.names() {
                guard let seizure = byVideo[name], let person = SharingPolicy.person(of: seizure)
                else { continue }
                if policy.mayHoldVideo(of: seizure, device: deviceId) { continue }
                guard let print = videos.fingerprint(name) else { continue }
                let key = "video/\(name):\(print.hash)"
                if confirmed.contains(key) {
                    try videos.remove(name)
                    result.removed += 1
                } else {
                    result.waiting[person, default: 0] += 1
                }
            }
            for name in videos.names() {
                if let print = videos.fingerprint(name),
                    confirmed.contains("video/\(name):\(print.hash)")
                {
                    stillHeld.insert("video/\(name):\(print.hash)")
                }
            }
        }
        try pruneConfirmed(keeping: stillHeld)
        return result
    }

    /// Whether this device may show a record now (hidden records wait to go home, rule 22).
    public func mayShow(_ record: VersionedRecord) async -> Bool {
        await sharingPolicy().mayHold(record, device: deviceId)
    }
}
