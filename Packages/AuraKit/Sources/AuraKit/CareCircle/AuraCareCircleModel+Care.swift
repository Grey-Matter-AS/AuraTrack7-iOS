// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraStore
    import AuraSync
    import Foundation

    /// The Care Circle as the screens read and change it (D-33, docs/spec/care-circle.md; N16c).
    /// Every change asks for the app lock first.
    extension AuraCareCircleModel {
        /// Whether the Care Circle applies: this device is an active member.
        public var sharesInCareCircle: Bool { phase == .member && sharing != nil }

        public func care(of patient: String) -> CareState? { sharing?.care[patient] }

        /// No one has set up who cares for this patient yet (rule 24).
        public func isUndecided(_ patient: String) -> Bool {
            sharesInCareCircle && care(of: patient) == nil
        }

        /// This device decides for the patient (rules 6, 7).
        public func decidesHere(for patient: String) -> Bool {
            sharing?.decides(deviceId, for: patient) ?? true
        }

        /// This device decides for at least one patient (circle admin, rules 9, 16).
        public var decidesForAnyone: Bool { sharing?.decidesForAny(deviceId) ?? true }

        /// The people who use this device.
        public var myPeople: Set<String> { sharing?.people(of: deviceId) ?? [] }

        public func peopleUsing(_ device: String) -> [String] {
            (sharing?.people(of: device) ?? []).sorted()
        }

        /// A caregiver's name, as far as this device may know it (rule 5).
        public func caregiverName(_ id: String) -> String {
            let name = caregiverNames[id] ?? ""
            return name.isEmpty ? String(localized: "A Caregiver") : name
        }

        /// Caregivers this device knows, by name.
        public var knownCaregivers: [(id: String, name: String)] {
            caregiverNames.map { (id: $0.key, name: $0.value) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }

        /// Patients whose switch to "can't consent" this device's person may undo (rule 8).
        public var undoable: [String] {
            myPeople.filter { person in
                guard let state = care(of: person) else { return false }
                return !state.canConsent && state.undoable
            }.sorted()
        }

        /// Not yet confirmed by the patient (rule 13).
        public func notConfirmed(_ patient: String) -> Bool {
            guard let state = care(of: patient) else { return false }
            return state.canConsent && !state.confirmed
        }

        public func patientHasDevice(_ patient: String) -> Bool {
            !(sharing?.activeDevices(of: patient).isEmpty ?? true)
        }

        /// Requests about a patient that this device's people may agree to (rules 11, 12).
        public func requestsToAgree(for patient: String? = nil) -> [CareRequest] {
            careRequests.filter { request in
                (patient == nil || request.patientId == patient)
                    && !myPeople.contains(request.by) && !myPeople.contains(request.target)
                    && !myPeople.isDisjoint(with: care(of: request.patientId)?.caregivers ?? [])
            }
        }

        /// What removing a patient takes here (rule 12).
        public func removal(of patient: String) -> CareRemoval {
            guard sharesInCareCircle, let sharing else { return .allowed }
            return sharing.removal(of: patient, by: deviceId)
        }

        // MARK: Changes (app lock first)

        /// The device passcode or Face ID before a change. A device with neither, and the UI
        /// tests, go on (the app lock itself does the same).
        func confirmChange(_ reason: String) async -> Bool {
            if inMemory { return true }
            #if DEBUG
                // The unit tests' host app; a release build always asks.
                if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
                    return true
                }
            #endif
            // One confirmation covers the changes of the next minute: the wizard's one Next
            // made two changes and asked twice (2027-01-02).
            let now = Date()
            if let last = Self.lastConfirmed, now.timeIntervalSince(last) < 60 { return true }
            switch await SystemAuthenticator().authenticate(reason: reason) {
            case .success, .unavailable:
                Self.lastConfirmed = Date()
                return true
            case .failed: return false
            }
        }

        /// When this device last confirmed a change, for the minute above.
        private static var lastConfirmed: Date?

        private static var notConfirmedText: String {
            String(localized: "Nothing was changed. This device could not confirm it is you.")
        }

        /// Runs a change after the app lock; returns a problem, or nil.
        private func change(
            _ reason: String, log: (kind: String, patient: String, detail: String)? = nil,
            _ work: (CareCircle) async throws -> Void
        ) async -> String? {
            guard let careCircle else { return nil }
            guard await confirmChange(reason) else { return Self.notConfirmedText }
            do {
                try await work(careCircle)
            } catch SyncError.notAllowed {
                return String(
                    localized: "The Care Circle does not allow this change from this device.")
            } catch {
                return String(localized: "This could not be saved. Nothing was changed. Try again.")
            }
            if let log {
                await careCircle.logCare(log.kind, patient: log.patient, detail: log.detail)
            }
            await changed()
            return nil
        }

        /// The wizard's care step (D-35, rule 6), also run by Home's "Finish Setting Up Care":
        /// at first launch this device becomes the person's own, or a Caregiver's linked to them;
        /// a person added later is linked to this device's people. Returns the first problem.
        public func setUpFromWizard(
            patient id: String, firstLaunch: Bool, forSelf: Bool?, ownName: String,
            canConsent: Bool?
        ) async -> String? {
            guard phase == .member else { return nil }
            if firstLaunch && forSelf == true {
                if let problem = await useThisDevice(for: id) { return problem }
                return await setUpCare(for: id, canConsent: true, caregivers: [])
            }
            if firstLaunch && forSelf == false && myPeople.isEmpty {
                if let problem = await addCaregiver(
                    name: ownName, caringFor: [], usesThisDevice: true)
                {
                    return problem
                }
            }
            let caregivers = myPeople.subtracting([id]).sorted()
            guard !caregivers.isEmpty, let canConsent else { return nil }
            return await setUpCare(for: id, canConsent: canConsent, caregivers: caregivers)
        }

        /// Who cares for a patient no one has set up yet (rules 6, 24).
        public func setUpCare(for patient: String, canConsent: Bool, caregivers: [String]) async
            -> String?
        {
            let confirmed = myPeople.contains(patient)
            return await change(
                String(localized: "Set up care"),
                log: ("link", patient, caregivers.sorted().joined(separator: ","))
            ) { careCircle in
                try await careCircle.changeCare(of: patient) { state in
                    state.canConsent = canConsent
                    state.caregivers = caregivers
                    state.confirmed = confirmed
                }
            }
        }

        public func link(_ caregivers: [String], to patient: String) async -> String? {
            await change(
                String(localized: "Link a caregiver"),
                log: ("link", patient, caregivers.sorted().joined(separator: ","))
            ) { try await $0.link(caregivers, to: patient) }
        }

        /// Unlinks a caregiver, or asks a second caregiver to agree (rule 11). Returns a problem or
        /// a note.
        public func unlink(_ caregiver: String, from patient: String) async -> String? {
            var asked = false
            let problem = await change(
                String(localized: "Unlink a caregiver"), log: ("unlink", patient, caregiver)
            ) { careCircle in
                asked = try await careCircle.unlink(caregiver, from: patient) != nil
            }
            if problem == nil && asked {
                return String(localized: "Another caregiver needs to agree before this counts.")
            }
            return problem
        }

        /// Agrees to a request. For a deletion, the app then removes the patient here.
        public func agree(_ request: CareRequest) async -> (problem: String?, deletes: String?) {
            var done: CareRequest?
            let problem = await change(
                String(localized: "Agree"), log: (request.kind, request.patientId, request.target)
            ) { careCircle in
                done = try await careCircle.agree(toRequest: request.id)
            }
            return (problem, done?.kind == "deletePatient" ? done?.patientId : nil)
        }

        public func decline(_ request: CareRequest) async {
            try? await careCircle?.decline(request: request.id)
            await changed()
        }

        public func requestRemoval(of patient: String) async -> String? {
            await change(String(localized: "Ask to remove")) { careCircle in
                _ = try await careCircle.requestDelete(patient)
            }
        }

        /// "Can [name] consent?" (rules 8, 9).
        public func setConsent(_ canConsent: Bool, for patient: String) async -> String? {
            let undo = canConsent && myPeople.contains(patient)
            return await change(
                String(localized: "Change who decides"),
                log: (undo ? "undo" : "consent", patient, canConsent ? "yes" : "no")
            ) { try await $0.setConsent(canConsent, for: patient) }
        }

        public func setSharesReports(_ on: Bool, for patient: String) async -> String? {
            await change(String(localized: "Change who may share reports")) {
                try await $0.setSharesReports(on, for: patient)
            }
        }

        /// The patient confirms on their own device, or agreed in person (rule 13).
        public func confirmCare(of patient: String) async -> String? {
            let inPerson = !myPeople.contains(patient)
            return await change(
                String(localized: "Confirm care"),
                log: inPerson ? ("inPerson", patient, "") : nil
            ) { try await $0.confirmCare(of: patient, inPerson: inPerson) }
        }

        /// This device is used by a person (rule 15).
        public func useThisDevice(for person: String) async -> String? {
            let id = deviceId
            return await change(String(localized: "Who uses this device")) {
                try await $0.addDevice(id, to: person)
            }
        }

        // MARK: Belongs To (D-35)

        /// The patient a device is the own device of, or nil for a Caregiver device.
        public func ownPatient(of device: String) -> String? { sharing?.ownPatient(of: device) }

        /// The people a device may record for, its own patient first.
        public func recordsFor(_ device: String) -> [String] { sharing?.recordsFor(device) ?? [] }

        public func isEmergencyPhone(_ device: String) -> Bool {
            guard let patient = ownPatient(of: device) else { return false }
            return sharing?.isEmergencyPhone(device, of: patient) ?? false
        }

        /// Whether this device may change who a device belongs to: it decides for someone in
        /// the circle (the signed lists check each person, rules 16, 17).
        public var mayChangeBelongsTo: Bool { decidesForAnyone }

        /// Belongs To (care-circle.md rule 15): the people a device belongs to, written as their
        /// signed device lists. Added first, then taken out of the others, so the device is never
        /// without a person in between.
        public func setBelongsTo(_ device: String, to people: Set<String>) async -> String? {
            let before = Set(sharing?.people(of: device) ?? [])
            guard people != before, !people.isEmpty else { return nil }
            return await change(String(localized: "Change who this device belongs to")) {
                careCircle in
                for person in people.subtracting(before).sorted() {
                    try await careCircle.addDevice(device, to: person)
                }
                for person in before.subtracting(people).sorted() {
                    try await careCircle.removeDevice(device, from: person)
                }
            }
        }

        /// A patient's own phone kept for others to use (D-33's Emergency Phone).
        public func setEmergencyPhone(_ device: String, _ on: Bool) async -> String? {
            guard let patient = ownPatient(of: device) else { return nil }
            return await change(String(localized: "Change the emergency phone")) { careCircle in
                try await careCircle.setEmergencyPhone(device, of: patient, on)
            }
        }

        /// A Caregiver's name and phone (D-35): their own device, or one that decides for anyone.
        public func mayEditCaregiver(_ id: String) -> Bool {
            myPeople.contains(id) || decidesForAnyone
        }

        public func updateCaregiver(_ id: String, name: String, phone: String) async -> String? {
            await change(String(localized: "Change a Caregiver's details")) { careCircle in
                try await careCircle.updateCaregiver(
                    id, name: Self.clean(name), phone: Self.cleanPhone(phone))
            }
        }

        /// Whether a Caregiver has a device in the circle (so they can receive its alerts).
        public func hasDevice(_ person: String) -> Bool {
            !(sharing?.activeDevices(of: person).isEmpty ?? true)
        }

        /// A new caregiver: their name, the patients they are linked to, and whether they use
        /// this device. Returns a problem, or nil.
        public func addCaregiver(
            name: String, phone: String = "", caringFor patients: [String], usesThisDevice: Bool
        ) async -> String? {
            let id = deviceId
            return await change(String(localized: "Add a caregiver")) { careCircle in
                let person = try await careCircle.addCaregiver(
                    name: Self.clean(name), phone: Self.cleanPhone(phone))
                if usesThisDevice { try await careCircle.addDevice(id, to: person) }
                for patient in patients {
                    try await careCircle.link([person], to: patient)
                    await careCircle.logCare("link", patient: patient, detail: person)
                }
            }
        }
    }
#endif
