// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraCrypto
import AuraModel
import AuraStore
import Foundation

// The Care Circle (D-33, docs/spec/care-circle.md, N16c): people with roles, caregivers linked to
// patients, who decides, which devices are whose, and so which records each device may hold. Pure
// values and rules; the session (`SyncSession`) and the app use them.

/// The record types of the Care Circle.
public enum CareTypes {
    /// A patient's care state, one record per change: id `<patientId>:<seq>`; circle-wide.
    public static let careState = "careState"
    /// The devices a person uses, one record per change: id `<personId>:<seq>`; circle-wide.
    public static let personDevices = "personDevices"
    /// A caregiver's name (id = the person's id); goes where care-circle.md rule 5 says.
    public static let caregiver = "caregiver"
    /// A change waiting for a second caregiver (patient-scoped).
    public static let careRequest = "careRequest"
    /// What was changed about a patient's care, for the patient to see (patient-scoped).
    public static let careLog = "careLog"

    /// The id of change `seq` of a chain.
    public static func id(_ owner: String, _ seq: Int) -> String { "\(owner):\(seq)" }

    /// The owner and sequence number of a chain record's id.
    public static func parse(_ id: String) -> (owner: String, seq: Int)? {
        guard let colon = id.lastIndex(of: ":"), let seq = Int(id[id.index(after: colon)...]),
            seq > 0
        else { return nil }
        let owner = String(id[..<colon])
        return owner.isEmpty ? nil : (owner, seq)
    }
}

/// Who cares for a patient and who decides (care-circle.md rules 3, 6–13). One signed value per
/// change; a change counts when `CareRules.allows` says so against the one before it.
public struct CareState: Sendable, Equatable, Codable {
    public struct Cosign: Sendable, Equatable, Codable {
        public var by: String
        public var signature: Data
    }

    public var patientId: String
    public var seq: Int
    public var canConsent: Bool
    /// Linked caregivers (person ids), sorted.
    public var caregivers: [String]
    /// Set when a caregiver switched a consenting patient to "can't consent": the patient may undo.
    public var undoable: Bool
    /// "Caregivers May Share Reports" (rule 10).
    public var sharesReports: Bool
    /// Confirmed by the patient's own device or in person (rule 13).
    public var confirmed: Bool
    /// Made on a caregiver's device with the patient's agreement in person (rule 13).
    public var inPerson: Bool
    public var signedBy: String
    public var signedAtMs: Int64
    public var cosign: Cosign?
    public var signature: Data

    public static let field = "state"

    public init(
        patientId: String, seq: Int, canConsent: Bool, caregivers: [String], undoable: Bool = false,
        sharesReports: Bool = false, confirmed: Bool = false, inPerson: Bool = false,
        signedBy: String = "", signedAtMs: Int64 = 0, cosign: Cosign? = nil,
        signature: Data = Data()
    ) {
        self.patientId = patientId
        self.seq = seq
        self.canConsent = canConsent
        self.caregivers = Array(Set(caregivers)).sorted()
        self.undoable = undoable
        self.sharesReports = sharesReports
        self.confirmed = confirmed
        self.inPerson = inPerson
        self.signedBy = signedBy
        self.signedAtMs = signedAtMs
        self.cosign = cosign
        self.signature = signature
    }

    var body: AuraJSON {
        .object([
            "seq": .int(seq), "canConsent": .bool(canConsent),
            "caregivers": .array(caregivers.map(AuraJSON.string)), "undoable": .bool(undoable),
            "sharesReports": .bool(sharesReports), "confirmed": .bool(confirmed),
            "inPerson": .bool(inPerson), "signedBy": .string(signedBy),
            "signedAt": .int(Int(signedAtMs)),
        ])
    }

    /// The text signed by the maker and, for a cosign, by the second caregiver.
    public var message: Data {
        Data("auratrack care v1|\(patientId)|\(body.stableText)".utf8)
    }

    /// Signs this state as `signer` at `nowMs`.
    public func signed(by signer: String, signingPrivate: Data, nowMs: Int64) throws -> CareState {
        var copy = self
        copy.signedBy = signer
        copy.signedAtMs = nowMs
        copy.cosign = nil
        copy.signature = try SyncCrypto.sign(copy.message, privateKey: signingPrivate)
        return copy
    }

    /// The same state agreed by a second caregiver's device (rule 11).
    public func cosigned(by device: String, signingPrivate: Data) throws -> CareState {
        var copy = self
        copy.cosign = Cosign(
            by: device, signature: try SyncCrypto.sign(message, privateKey: signingPrivate))
        return copy
    }

    public var recordId: String { CareTypes.id(patientId, seq) }
    public var fields: [String: AuraJSON] { [Self.field: json] }

    public var json: AuraJSON {
        guard case .object(var o) = body else { return body }
        o["signature"] = .string(Base64URL.encode(signature))
        o["cosign"] =
            cosign.map {
                .object([
                    "by": .string($0.by), "signature": .string(Base64URL.encode($0.signature)),
                ])
            } ?? .null
        return .object(o)
    }

    public init?(record: VersionedRecord) {
        guard record.type == CareTypes.careState, !record.isDeleted,
            let parsed = CareTypes.parse(record.id)
        else { return nil }
        self.init(patientId: parsed.owner, json: record.fields[Self.field]?.value)
        guard seq == parsed.seq else { return nil }
    }

    public init?(patientId: String, json: AuraJSON?) {
        guard let o = json?.objectValue, let seq = o["seq"]?.intValue,
            case .bool(let canConsent)? = o["canConsent"],
            let caregivers = o["caregivers"]?.arrayValue?.compactMap(\.stringValue),
            let by = o["signedBy"]?.stringValue, let at = o["signedAt"]?.intValue,
            let sig = o["signature"]?.stringValue.flatMap(Base64URL.decode)
        else { return nil }
        func flag(_ name: String) -> Bool { o[name] == .bool(true) }
        var cosign: Cosign?
        if let c = o["cosign"]?.objectValue, let cBy = c["by"]?.stringValue,
            let cSig = c["signature"]?.stringValue.flatMap(Base64URL.decode)
        {
            cosign = Cosign(by: cBy, signature: cSig)
        }
        self.init(
            patientId: patientId, seq: seq, canConsent: canConsent, caregivers: caregivers,
            undoable: flag("undoable"), sharesReports: flag("sharesReports"),
            confirmed: flag("confirmed"), inPerson: flag("inPerson"), signedBy: by,
            signedAtMs: Int64(at), cosign: cosign, signature: sig)
    }
}

/// The devices a person uses (care-circle.md rules 15–18). One signed value per change.
public struct PersonDevices: Sendable, Equatable, Codable {
    public var personId: String
    public var seq: Int
    public var devices: [String]
    /// Of `devices`, those that are this patient's emergency phones (rule 18).
    public var emergency: [String]
    public var signedBy: String
    public var signedAtMs: Int64
    public var signature: Data

    public static let field = "state"

    public init(
        personId: String, seq: Int, devices: [String], emergency: [String] = [],
        signedBy: String = "", signedAtMs: Int64 = 0, signature: Data = Data()
    ) {
        self.personId = personId
        self.seq = seq
        self.devices = Array(Set(devices)).sorted()
        self.emergency = Array(Set(emergency).intersection(devices)).sorted()
        self.signedBy = signedBy
        self.signedAtMs = signedAtMs
        self.signature = signature
    }

    var body: AuraJSON {
        .object([
            "seq": .int(seq), "devices": .array(devices.map(AuraJSON.string)),
            "emergency": .array(emergency.map(AuraJSON.string)), "signedBy": .string(signedBy),
            "signedAt": .int(Int(signedAtMs)),
        ])
    }

    public var message: Data {
        Data("auratrack devices v1|\(personId)|\(body.stableText)".utf8)
    }

    public func signed(by signer: String, signingPrivate: Data, nowMs: Int64) throws
        -> PersonDevices
    {
        var copy = self
        copy.signedBy = signer
        copy.signedAtMs = nowMs
        copy.signature = try SyncCrypto.sign(copy.message, privateKey: signingPrivate)
        return copy
    }

    public var recordId: String { CareTypes.id(personId, seq) }
    public var fields: [String: AuraJSON] { [Self.field: json] }

    public var json: AuraJSON {
        guard case .object(var o) = body else { return body }
        o["signature"] = .string(Base64URL.encode(signature))
        return .object(o)
    }

    public init?(record: VersionedRecord) {
        guard record.type == CareTypes.personDevices, !record.isDeleted,
            let parsed = CareTypes.parse(record.id)
        else { return nil }
        self.init(personId: parsed.owner, json: record.fields[Self.field]?.value)
        guard seq == parsed.seq else { return nil }
    }

    public init?(personId: String, json: AuraJSON?) {
        guard let o = json?.objectValue, let seq = o["seq"]?.intValue,
            let devices = o["devices"]?.arrayValue?.compactMap(\.stringValue),
            let by = o["signedBy"]?.stringValue, let at = o["signedAt"]?.intValue,
            let sig = o["signature"]?.stringValue.flatMap(Base64URL.decode)
        else { return nil }
        self.init(
            personId: personId, seq: seq, devices: devices,
            emergency: o["emergency"]?.arrayValue?.compactMap(\.stringValue) ?? [],
            signedBy: by, signedAtMs: Int64(at), signature: sig)
    }
}

/// The states this device has accepted (trust on first use, rule 14): kept on this device only.
public struct CarePins: Sendable, Equatable, Codable {
    public var care: [String: CareState]
    public var devices: [String: PersonDevices]

    public init(care: [String: CareState] = [:], devices: [String: PersonDevices] = [:]) {
        self.care = care
        self.devices = devices
    }

    enum CodingKeys: String, CodingKey { case care, devices }

    /// Tolerant: pins written before N16c (another shape) read as none.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        care = (try? c.decodeIfPresent([String: CareState].self, forKey: .care)) ?? [:]
        devices = (try? c.decodeIfPresent([String: PersonDevices].self, forKey: .devices)) ?? [:]
    }
}

/// The transition rules of care-circle.md rules 6–13, without signatures (checked apart).
public enum CareRules {
    /// Whether `new` may follow `old` (nil: the first state of a patient).
    /// - Parameters:
    ///   - signer: the people using the device that signed `new`.
    ///   - cosigner: the people using the device that cosigned `new` (empty when none).
    ///   - patientHasDevice: whether the patient uses an active device.
    public static func allows(
        _ new: CareState, after old: CareState?, signer: Set<String>, cosigner: Set<String>,
        patientHasDevice: Bool
    ) -> Bool {
        let patient = new.patientId
        let newCare = Set(new.caregivers)
        // A patient who can't consent always has someone (rule 11); never their own caregiver.
        guard new.canConsent || !newCare.isEmpty, !newCare.contains(patient) else { return false }
        guard let old else {
            return new.seq == 1 && (signer.contains(patient) || !signer.isDisjoint(with: newCare))
        }
        guard new.seq == old.seq + 1, new.patientId == old.patientId,
            new.signedAtMs >= old.signedAtMs
        else { return false }
        let oldCare = Set(old.caregivers)
        let signerCares = signer.intersection(oldCare)
        let signerIsPatient = signer.contains(patient)
        let removed = oldCare.subtracting(newCare)

        if old.canConsent {
            // The patient decides alone (rule 6).
            if signerIsPatient { return true }
            guard !signerCares.isEmpty else { return false }
            // A patient with no device agrees in person on a caregiver's device (rule 13).
            if new.inPerson && !patientHasDevice { return true }
            // A caregiver switches the patient to "can't consent": nothing else changes, Undo
            // stays possible (rule 8).
            if !new.canConsent {
                return newCare == oldCare && new.undoable
                    && new.sharesReports == old.sharesReports
            }
            // A caregiver steps down (rule 11).
            return new.canConsent && newCare.isSubset(of: oldCare)
                && removed.isSubset(of: signerCares) && !removed.isEmpty
                && new.sharesReports == old.sharesReports && new.undoable == old.undoable
        }

        // The patient can't consent.
        if signerIsPatient && signerCares.isEmpty {
            // Undo (rule 8): back to "can consent", nothing else changed.
            return old.undoable && new.canConsent && newCare == oldCare
                && new.sharesReports == old.sharesReports
        }
        guard !signerCares.isEmpty else { return false }
        // Undo stays possible until the patient decides again (rule 8).
        if old.undoable && !new.canConsent && !new.undoable { return false }
        // Removing another caregiver needs a third one's agreement (rule 11).
        let others = removed.subtracting(signerCares)
        if !others.isEmpty {
            let agreeing = cosigner.intersection(oldCare).subtracting(signerCares)
                .subtracting(removed)
            guard !agreeing.isEmpty else { return false }
        }
        return true
    }

    /// Whether a device-list change may follow (rules 16, 17), without signatures.
    /// - Parameters:
    ///   - signerDevice: the device that signed `new`.
    ///   - signerDecides: it decides for this person (a patient).
    ///   - signerDecidesForLinked: it decides for a patient this person cares for.
    ///   - signerDecidesForAny: it decides for any patient in the circle.
    ///   - oldDevicesGone: every device in `old` is removed.
    public static func allowsDevices(
        _ new: PersonDevices, after old: PersonDevices?, signerDevice: String, signerDecides: Bool,
        signerDecidesForLinked: Bool, signerDecidesForAny: Bool, oldDevicesGone: Bool
    ) -> Bool {
        guard let old else { return new.seq == 1 && signerDecidesForAny }
        guard new.seq == old.seq + 1, new.personId == old.personId,
            new.signedAtMs >= old.signedAtMs
        else { return false }
        if old.devices.contains(signerDevice) && !oldDevicesGone { return true }
        if signerDecides { return true }
        return oldDevicesGone && signerDecidesForLinked
    }
}

/// The rules over one device's view of the circle: accepted states, devices, people; and so which
/// records each device may hold. Made from the store's records and this device's pins.
public struct SharingPolicy: Sendable {
    /// Accepted care states, by patient.
    public private(set) var care: [String: CareState] = [:]
    /// Accepted device lists, by person.
    public private(set) var personDevices: [String: PersonDevices] = [:]
    public private(set) var devices: [String: CareCircleDevice] = [:]
    /// Patients (people with a `patient` record or a care state).
    public private(set) var patients: Set<String> = []
    /// People with a `caregiver` record.
    public private(set) var caregiverPeople: Set<String> = []
    /// Patients with no accepted care state: shared as before N16c (rule 24).
    public private(set) var undecided: Set<String> = []
    public private(set) var pins: CarePins
    /// Plain notices: a change that does not count (type and owner id only).
    public private(set) var notices: [String] = []
    /// When each removed device was removed (the stamp of its `state` field).
    private var removedAtMs: [String: Int64] = [:]
    /// While a change is checked: when it was signed. A device removed later still counted then,
    /// so a chain replayed from the start (a device that joined after a removal) reads the same.
    private var checkingAtMs: Int64?
    public let nowMs: Int64

    public init(records: [VersionedRecord], pins: CarePins, nowMs: Int64) {
        self.pins = pins
        self.nowMs = nowMs
        care = pins.care
        personDevices = pins.devices
        var careChains: [String: [Int: CareState]] = [:]
        var deviceChains: [String: [Int: PersonDevices]] = [:]
        for record in records {
            switch record.type {
            case CareCircleTypes.device:
                if let device = CareCircleDevice(record: record) {
                    devices[device.id] = device
                    if device.removed, let stamp = record.fields["state"]?.stamp {
                        removedAtMs[device.id] = stamp.wall
                    }
                }
            case CareTypes.careState:
                if let state = CareState(record: record) {
                    careChains[state.patientId, default: [:]][state.seq] = state
                }
            case CareTypes.personDevices:
                if let state = PersonDevices(record: record) {
                    deviceChains[state.personId, default: [:]][state.seq] = state
                }
            case "patient" where !record.isDeleted:
                patients.insert(record.id)
            case CareTypes.caregiver where !record.isDeleted:
                caregiverPeople.insert(record.id)
            default: break
            }
        }
        patients.formUnion(careChains.keys)
        patients.formUnion(care.keys)
        // Chains depend on each other (who signed depends on device lists, which depend on who
        // decides). One change is taken at a time, the earliest signed first, so a chain is never
        // read ahead of a change the others made before it (a device list moving on while the
        // patient's care state, signed earlier, has not counted yet). At the same moment, device
        // lists go first: a care state's signer is known by them.
        enum Next {
            case care(CareState)
            case devices(PersonDevices)
            var signedAtMs: Int64 {
                switch self {
                case .care(let state): state.signedAtMs
                case .devices(let state): state.signedAtMs
                }
            }
            var key: String {
                switch self {
                case .care(let state): "b|\(state.patientId)"
                case .devices(let state): "a|\(state.personId)"
                }
            }
        }
        while true {
            var waiting: [Next] = []
            for (patient, chain) in careChains {
                if let next = chain[(care[patient]?.seq ?? 0) + 1] { waiting.append(.care(next)) }
            }
            for (person, chain) in deviceChains {
                if let next = chain[(personDevices[person]?.seq ?? 0) + 1] {
                    waiting.append(.devices(next))
                }
            }
            waiting.sort {
                $0.signedAtMs != $1.signedAtMs ? $0.signedAtMs < $1.signedAtMs : $0.key < $1.key
            }
            var took = false
            for next in waiting {
                switch next {
                case .care(let state) where accepts(state):
                    care[state.patientId] = state
                    took = true
                case .devices(let state) where accepts(state):
                    personDevices[state.personId] = state
                    took = true
                default: continue
                }
                break
            }
            if !took { break }
        }
        for (patient, chain) in careChains
        where chain.keys.contains(where: { $0 > (care[patient]?.seq ?? 0) }) {
            notices.append("careState:\(patient)")
        }
        for (person, chain) in deviceChains
        where chain.keys.contains(where: { $0 > (personDevices[person]?.seq ?? 0) }) {
            notices.append("personDevices:\(person)")
        }
        notices.sort()
        undecided = patients.subtracting(care.keys)
        self.pins = CarePins(care: care, devices: personDevices)
    }

    private func verify(_ signature: Data, _ message: Data, by device: String) -> Bool {
        guard let key = devices[device]?.signingKey else { return false }
        return SyncCrypto.verify(signature, message: message, publicKey: key)
    }

    private mutating func accepts(_ state: CareState) -> Bool {
        checkingAtMs = state.signedAtMs
        defer { checkingAtMs = nil }
        guard verify(state.signature, state.message, by: state.signedBy) else { return false }
        var cosigner: Set<String> = []
        if let cosign = state.cosign {
            guard verify(cosign.signature, state.message, by: cosign.by) else { return false }
            cosigner = people(of: cosign.by)
        }
        return CareRules.allows(
            state, after: care[state.patientId], signer: people(of: state.signedBy),
            cosigner: cosigner, patientHasDevice: !activeDevices(of: state.patientId).isEmpty)
    }

    private mutating func accepts(_ state: PersonDevices) -> Bool {
        checkingAtMs = state.signedAtMs
        defer { checkingAtMs = nil }
        guard verify(state.signature, state.message, by: state.signedBy) else { return false }
        let old = personDevices[state.personId]
        let gone = old.map { $0.devices.allSatisfy { devices[$0] == nil || isRemoved($0) } } ?? true
        let linked = care.filter { $0.value.caregivers.contains(state.personId) }.keys
        return CareRules.allowsDevices(
            state, after: old, signerDevice: state.signedBy,
            signerDecides: decidesDevices(state.signedBy, of: state.personId),
            signerDecidesForLinked: linked.contains { decides(state.signedBy, for: $0) },
            signerDecidesForAny: decidesForAny(state.signedBy), oldDevicesGone: gone)
    }

    // MARK: People and devices

    /// The people who use a device (rule 15).
    public func people(of deviceId: String) -> Set<String> {
        Set(personDevices.values.filter { $0.devices.contains(deviceId) }.map(\.personId))
    }

    /// The devices a person uses that are not removed.
    public func activeDevices(of person: String) -> [String] {
        (personDevices[person]?.devices ?? []).filter { devices[$0] != nil && !isRemoved($0) }
    }

    public func isEmergencyPhone(_ deviceId: String, of patient: String) -> Bool {
        personDevices[patient]?.emergency.contains(deviceId) ?? false
    }

    public func caregivers(of patient: String) -> [String] { care[patient]?.caregivers ?? [] }

    /// The patients a person cares for.
    public func patients(caredForBy person: String) -> [String] {
        care.filter { $0.value.caregivers.contains(person) }.keys.sorted()
    }

    // MARK: Belongs To (D-35)

    /// The patient a device is the own device of (care-circle.md rule 15): it is in that patient's
    /// device list and in no one else's. Nil for a Caregiver device, a shared device, or a device
    /// no one uses.
    public func ownPatient(of deviceId: String) -> String? {
        if isRemoved(deviceId) { return nil }
        let mine = people(of: deviceId)
        guard mine.count == 1, let only = mine.first, patients.contains(only) else { return nil }
        return only
    }

    /// A device in use that is not a patient's own (rule 15): never reads Health, never measures.
    public func isCaregiverDevice(_ deviceId: String) -> Bool {
        ownPatient(of: deviceId) == nil
    }

    /// The people a device may start a recording for, its own patient first, then the patients
    /// its people care for, by id (rule 15; a watch gets this list from its iPhone, rule 19).
    public func recordsFor(_ deviceId: String) -> [String] {
        if isRemoved(deviceId) { return [] }
        let mine = people(of: deviceId)
        var result: [String] = []
        if let own = ownPatient(of: deviceId) { result.append(own) }
        let cared = mine.flatMap { patients(caredForBy: $0) }
        for patient in Set(cared).sorted() where !result.contains(patient) {
            result.append(patient)
        }
        return result
    }

    /// Why a received record is refused (rule 19a), or nil: heart rate on a seizure is set only by
    /// the patient's own device. A device not yet in any list (a circle before its device lists
    /// were signed) is not refused, so nothing from set-up is lost.
    public func refusal(of record: VersionedRecord) -> String? {
        guard record.type == "seizure", let field = record.fields["heartRate"],
            field.value != .null, let patient = Self.person(of: record)
        else { return nil }
        let node = field.stamp.node
        if people(of: node).isEmpty { return nil }
        if ownPatient(of: node) == patient { return nil }
        return "\(record.type)/\(record.id): heart rate from a Caregiver device"
    }

    /// Removed now; or, while a change is checked, removed before it was signed.
    private func isRemoved(_ deviceId: String) -> Bool {
        guard devices[deviceId]?.removed == true else { return false }
        if let at = checkingAtMs, let gone = removedAtMs[deviceId], at < gone { return false }
        return true
    }

    // MARK: Who decides, who holds what

    /// A device holds a patient: one of its people is the patient or a linked caregiver; before
    /// anyone set up the patient's care, every device does (rules 3, 24).
    public func holds(_ deviceId: String, _ patient: String) -> Bool {
        if isRemoved(deviceId) { return false }
        guard let state = care[patient] else { return true }
        let mine = people(of: deviceId)
        return mine.contains(patient) || !mine.isDisjoint(with: state.caregivers)
    }

    /// A device decides for a patient (rules 6, 7).
    public func decides(_ deviceId: String, for patient: String) -> Bool {
        if isRemoved(deviceId) { return false }
        guard let state = care[patient] else { return true }
        let mine = people(of: deviceId)
        if state.canConsent {
            if mine.contains(patient) { return true }
            // A patient with no device: caregivers act with the patient in person (rule 13).
            return activeDevices(of: patient).isEmpty && !mine.isDisjoint(with: state.caregivers)
        }
        return !mine.isDisjoint(with: state.caregivers)
    }

    /// The device decides for at least one patient (circle admin, rules 9, 16); in a circle with
    /// no care state yet, every device does.
    public func decidesForAny(_ deviceId: String) -> Bool {
        if isRemoved(deviceId) { return false }
        if care.isEmpty { return true }
        return care.keys.contains { decides(deviceId, for: $0) }
    }

    /// Where a patient's records are at home: the devices that decide, or, for a patient with no
    /// device who decides, the caregivers' (N16b's confirmed-home rule).
    public func isHome(_ deviceId: String, of patient: String) -> Bool {
        decides(deviceId, for: patient)
    }

    /// May export the patient's reports, CSV or backup (rule 10).
    /// A device may change a patient's device list (rules 16, 17): one that decides for them; for
    /// a patient who can consent, only their own (a caregiver acting in person may not, so a
    /// patient who lost every device comes back with the recovery kit, never through a caregiver).
    public func decidesDevices(_ deviceId: String, of person: String) -> Bool {
        guard patients.contains(person), decides(deviceId, for: person) else { return false }
        if care[person]?.canConsent == true { return people(of: deviceId).contains(person) }
        return true
    }

    /// Deleting a patient from this device (rule 12): a patient who can consent, alone; else one
    /// linked caregiver when there is only one, otherwise a second must agree. Never a caregiver
    /// of a patient who can consent. A patient no one has set up yet is deleted as before.
    public func removal(of patient: String, by deviceId: String) -> CareRemoval {
        guard let state = care[patient] else { return .allowed }
        let mine = people(of: deviceId)
        if state.canConsent { return mine.contains(patient) ? .allowed : .notAllowed }
        guard !mine.isDisjoint(with: state.caregivers) else { return .notAllowed }
        return state.caregivers.count == 1 ? .allowed : .needsAgreement
    }

    public func mayExport(_ deviceId: String, _ patient: String) -> Bool {
        if decides(deviceId, for: patient) { return true }
        return holds(deviceId, patient) && (care[patient]?.sharesReports ?? false)
    }

    /// The person a record belongs to, or nil when it is circle-wide (or a caregiver's name).
    public static func person(of record: VersionedRecord) -> String? {
        if record.type == "patient" { return record.id }
        if careCircleTypes.contains(record.type) || record.type == CareTypes.caregiver {
            return nil
        }
        if record.type == "setting",
            record.fields["scope"]?.value.stringValue != "patient"
        {
            return nil
        }
        guard let id = record.fields["patientId"]?.value.stringValue, !id.isEmpty else {
            return nil
        }
        return id
    }

    static let careCircleTypes: Set<String> = [
        CareCircleTypes.careCircle, CareCircleTypes.device, CareCircleTypes.key,
        CareTypes.careState,
        CareTypes.personDevices,
    ]

    /// The device that made a record: the node of its `dataVersion` stamp, set at creation.
    public static func maker(of record: VersionedRecord) -> String? {
        record.fields["dataVersion"]?.stamp.node
    }

    /// Circle-wide: goes to every device in the first part of a session (sharing.md rule 19).
    public static func isCareCircleWide(_ record: VersionedRecord) -> Bool {
        record.type != CareTypes.caregiver && person(of: record) == nil
    }

    /// Whether a device may hold a record (care-circle.md rules 3, 5, 24).
    public func mayHold(_ record: VersionedRecord, device deviceId: String) -> Bool {
        if record.type == CareTypes.caregiver {
            return mayHoldCaregiver(record.id, device: deviceId)
        }
        guard let person = Self.person(of: record) else { return true }
        return holds(deviceId, person)
    }

    /// A caregiver's name (rule 5): their own devices, devices holding a patient they care for,
    /// and devices that decide for anyone (so they can link them).
    func mayHoldCaregiver(_ person: String, device deviceId: String) -> Bool {
        if isRemoved(deviceId) { return false }
        if people(of: deviceId).contains(person) { return true }
        if patients(caredForBy: person).contains(where: { holds(deviceId, $0) }) { return true }
        return decidesForAny(deviceId)
    }

    /// The copy a device may hold: whole (no categories since N16c).
    public func projected(_ record: VersionedRecord, for deviceId: String) -> VersionedRecord {
        record
    }

    /// The subset of records a device may hold.
    public func subset(_ records: [VersionedRecord], for deviceId: String) -> [VersionedRecord] {
        records.filter { mayHold($0, device: deviceId) }
    }

    /// Alerts about a patient go to the devices that hold them (rule 23).
    public func receivesAlerts(_ deviceId: String, about patient: String) -> Bool {
        holds(deviceId, patient)
    }
}

/// What deleting a patient takes on a device (care-circle.md rule 12).
public enum CareRemoval: Equatable, Sendable {
    case allowed, needsAgreement, notAllowed
}
