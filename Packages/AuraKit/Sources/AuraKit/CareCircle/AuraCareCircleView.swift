// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraSync
    import SwiftUI

    /// The Care Circle page (D-35, N16d): the one place for the circle's people, their roles and
    /// links, every device with who it belongs to, what it measures and where its data goes, and
    /// the circle's own settings. Grouped by person: each patient with their own devices, each
    /// Caregiver with theirs, then shared devices.
    struct AuraCareCircleView: View {
        @Bindable var model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        @State private var sheet: Sheet?
        @State private var addingPerson = false
        @State private var askLeave = false

        enum Sheet: String, Identifiable {
            case join, add, update, caregiver
            var id: String { rawValue }
        }

        var body: some View {
            List {
                switch careCircle.phase {
                case .loading:
                    ProgressView()
                case .none:
                    if let note = careCircle.note { Section { Text(note) } }
                case .removed:
                    removed
                case .member:
                    summary
                    people
                    circle
                }
                howSyncingWorks
            }
            .navigationTitle("Care Circle")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { which in
                NavigationStack {
                    switch which {
                    case .join: AuraCareCircleJoinView(model: model, careCircle: careCircle)
                    case .add: AuraAddDeviceView(model: model, careCircle: careCircle)
                    case .update: AuraCareCircleUpdateView(careCircle: careCircle)
                    case .caregiver: AuraAddCaregiverView(model: model, careCircle: careCircle)
                    }
                }
            }
            .sheet(isPresented: $addingPerson) {
                // The set-up wizard for a new person: details, Can Consent, their plan (12.9).
                AuraSetUpWizard(model: model, mode: .add) { addingPerson = false }
            }
            .confirmationDialog(
                "Leave the Care Circle on This Device?", isPresented: $askLeave,
                titleVisibility: .visible
            ) {
                Button("Leave the Care Circle", role: .destructive) {
                    Task { await model.leaveCareCircle() }
                }
                .accessibilityIdentifier("aura.careCircle.leaveConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "This device forgets the Care Circle's keys and stops syncing. Every record on it stays, and it starts a Care Circle of its own. The other devices still list it until one of them removes it."
                )
            }
        }

        // MARK: Sections

        @ViewBuilder private var removed: some View {
            Section {
                Label(
                    "This device was removed from the Care Circle. It keeps what it had but receives nothing new.",
                    systemImage: "person.crop.circle.badge.xmark")
                Button("Start Again") { Task { await careCircle.startOwnCircle() } }
                    .accessibilityIdentifier("aura.circle.startAgain")
            } footer: {
                Text("Starts a Care Circle of this device alone, with every record it has.")
                    .foregroundStyle(Color.primary)
            }
        }

        /// One sentence saying who has seizures and who cares for whom.
        private var summary: some View {
            Section {
                Text(verbatim: summaryText).accessibilityIdentifier("aura.circle.summary")
            }
        }

        private var summaryText: String {
            let names = model.patients.map { auraDisplayName($0) }
            guard !names.isEmpty else {
                return String(
                    localized: "No one with seizures is in the Care Circle on this device yet.")
            }
            var parts = model.patients.map {
                String(localized: "\(auraDisplayName($0)) has seizures.")
            }
            for patient in model.patients {
                let caregivers = (careCircle.care(of: patient.id)?.caregivers ?? []).map {
                    careCircle.personName($0, patients: model.patients)
                }
                guard !caregivers.isEmpty else { continue }
                parts.append(
                    String(
                        localized:
                            "\(caregivers.formatted(.list(type: .and))) care for \(auraDisplayName(patient))."
                    ))
            }
            return parts.joined(separator: " ")
        }

        @ViewBuilder private var people: some View {
            ForEach(model.patients) { patient in
                Section {
                    NavigationLink {
                        AuraCirclePersonView(model: model, careCircle: careCircle, person: patient)
                    } label: {
                        AuraPersonBadge(person: patient)
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("aura.circle.person.\(auraDisplayName(patient))")
                    ForEach(devices { careCircle.ownPatient(of: $0.id) == patient.id }) { device in
                        deviceLink(device)
                    }
                } header: {
                    AuraSectionHeader(verbatim: patientHeader(patient))
                }
            }
            ForEach(careCircle.knownCaregivers, id: \.id) { caregiver in
                Section {
                    NavigationLink {
                        AuraCircleCaregiverView(careCircle: careCircle, caregiverId: caregiver.id)
                    } label: {
                        LabeledContent(
                            caregiver.name,
                            value: careCircle.caregiverPhones[caregiver.id].flatMap {
                                $0.isEmpty ? nil : $0
                            } ?? String(localized: "No phone"))
                    }
                    .accessibilityIdentifier("aura.circle.caregiver.\(caregiver.name)")
                    ForEach(devices { onlyPerson(of: $0.id) == caregiver.id }) { device in
                        deviceLink(device)
                    }
                    if devices({ onlyPerson(of: $0.id) == caregiver.id }).isEmpty {
                        Text("No device of their own.")
                    }
                } header: {
                    AuraSectionHeader(verbatim: caregiverHeader(caregiver))
                }
            }
            let shared = devices {
                careCircle.peopleUsing($0.id).count > 1 && careCircle.ownPatient(of: $0.id) == nil
            }
            if !shared.isEmpty {
                Section {
                    ForEach(shared) { deviceLink($0) }
                } header: {
                    AuraSectionHeader("Shared")
                }
            }
            let notSet = devices { careCircle.peopleUsing($0.id).isEmpty }
            if !notSet.isEmpty {
                Section {
                    ForEach(notSet) { deviceLink($0) }
                } header: {
                    AuraSectionHeader("Belongs To Not Set")
                } footer: {
                    Text(
                        "Until someone chooses who it belongs to, a device gets only what is not anyone's own: who is in the Care Circle."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }

        @ViewBuilder private var circle: some View {
            Section {
                Button {
                    Task { await careCircle.search(for: 60) }
                } label: {
                    HStack {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if careCircle.searching {
                            ProgressView()
                                .accessibilityLabel(Text("Looking for other devices"))
                        }
                    }
                }
                .disabled(careCircle.searching)
                .accessibilityIdentifier("aura.careCircle.sync")
                if careCircle.searching {
                    Text("Looking for the Care Circle's other devices on this network…")
                        .accessibilityIdentifier("aura.careCircle.searching")
                } else if let note = careCircle.note {
                    Text(note).accessibilityIdentifier("aura.careCircle.note")
                }
                NavigationLink {
                    AuraCareCircleStatusView(careCircle: careCircle)
                } label: {
                    Label("Care Circle Up to Date?", systemImage: "checklist")
                }
                .accessibilityIdentifier("aura.careCircle.status")
                Button {
                    sheet = .update
                } label: {
                    Label("Update by QR Code or File", systemImage: "qrcode")
                }
                .accessibilityIdentifier("aura.careCircle.update")
            } header: {
                AuraSectionHeader("Syncing")
            }
            Section {
                Button {
                    addingPerson = true
                } label: {
                    AuraRowLabel(
                        title: "Add a Person With Seizures", systemImage: "person.badge.plus")
                }
                .disabled(model.isRecording)
                .accessibilityIdentifier("aura.people.add")
                if careCircle.decidesForAnyone || careCircle.myPeople.isEmpty {
                    Button {
                        sheet = .caregiver
                    } label: {
                        AuraRowLabel(title: "Add a Caregiver", systemImage: "person.2")
                    }
                    .accessibilityIdentifier("aura.people.addCaregiver")
                }
                Button {
                    sheet = .add
                } label: {
                    AuraRowLabel(title: "Add a Device", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("aura.careCircle.add")
                if careCircle.isAlone {
                    Button {
                        sheet = .join
                    } label: {
                        AuraRowLabel(title: "Join a Care Circle", systemImage: "person.3")
                    }
                    .accessibilityIdentifier("aura.careCircle.join")
                }
            } header: {
                AuraSectionHeader("Add")
            }
            Section {
                AuraCareCircleChoicesView(model: model, careCircle: careCircle)
            } header: {
                AuraSectionHeader("Alerts to Other Devices")
            }
            if !careCircle.removedDevices.isEmpty {
                Section {
                    ForEach(careCircle.removedDevices) { device in
                        AuraCareCircleDeviceRow(device: device, isThis: false)
                    }
                } header: {
                    AuraSectionHeader("Removed")
                }
            }
            if !careCircle.isAlone {
                Section {
                    Button("Leave the Care Circle", role: .destructive) { askLeave = true }
                        .accessibilityIdentifier("aura.careCircle.leave")
                }
            }
        }

        private var howSyncingWorks: some View {
            Section {
                Text(
                    "Your Care Circle's devices share their records directly when they are on the same Wi-Fi, sealed with keys only your Care Circle has. Nothing goes to a server. AuraTrack7 looks for them for about a minute when you open it, and after a recording is saved."
                )
                Text(
                    "A closed app cannot be woken to sync. Devices that have been apart catch up when they meet again, or with an update by QR code or file."
                )
                Text(
                    "This device asks once for permission to find devices on your local network. AuraTrack7 uses it only to reach your Care Circle's devices. Without it, use QR codes and files."
                )
            } header: {
                AuraSectionHeader("How Syncing Works")
            }
            .font(.callout)
        }

        // MARK: Rows

        private func devices(_ include: (CareCircleDevice) -> Bool) -> [CareCircleDevice] {
            careCircle.devices.filter { !$0.removed && include($0) }
                .sorted {
                    ($0.id != careCircle.deviceId ? 1 : 0, $0.name)
                        < ($1.id != careCircle.deviceId ? 1 : 0, $1.name)
                }
        }

        /// The single person a device belongs to, when there is exactly one.
        private func onlyPerson(of device: String) -> String? {
            let people = careCircle.peopleUsing(device)
            return people.count == 1 ? people.first : nil
        }

        private func patientHeader(_ patient: Patient) -> String {
            let name = auraDisplayName(patient)
            guard let state = careCircle.care(of: patient.id) else {
                return String(localized: "\(name) · Has Seizures · Care not set up")
            }
            if state.canConsent {
                return String(localized: "\(name) · Has Seizures · Decides")
            }
            return String(localized: "\(name) · Has Seizures · Caregivers decide")
        }

        private func caregiverHeader(_ caregiver: (id: String, name: String)) -> String {
            let cares = careCircle.sharing?.patients(caredForBy: caregiver.id) ?? []
            let names = cares.map { careCircle.personName($0, patients: model.patients) }
            if names.isEmpty { return String(localized: "\(caregiver.name) · Caregiver") }
            return String(
                localized: "\(caregiver.name) · Caregiver of \(names.formatted(.list(type: .and)))")
        }

        private func deviceLink(_ device: CareCircleDevice) -> some View {
            NavigationLink {
                AuraCareCircleDeviceView(model: model, careCircle: careCircle, deviceId: device.id)
            } label: {
                AuraCircleDeviceRow(model: model, careCircle: careCircle, device: device)
            }
            .accessibilityIdentifier("aura.careCircle.device")
        }
    }

    /// A device on the Care Circle page: its name, then what it does and where its data goes.
    /// This iPhone's paired Apple Watch is listed under it (it belongs to the same person).
    struct AuraCircleDeviceRow: View {
        let model: AuraAppModel
        let careCircle: AuraCareCircleModel
        let device: CareCircleDevice

        private var isThis: Bool { device.id == careCircle.deviceId }

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Image(systemName: AuraCareCircleDeviceRow.symbol(device.platform))
                        .font(.title2)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name)
                        Text(
                            verbatim: AuraCircleWording.doing(
                                device.id, model: model, careCircle: careCircle)
                        )
                        .font(.footnote)
                    }
                }
                if isThis, model.hasPairedWatch {
                    HStack(spacing: 12) {
                        Image(systemName: "applewatch")
                            .font(.title2)
                            .frame(width: 32)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Paired Apple Watch")
                            Text(
                                verbatim: AuraCircleWording.watch(
                                    model: model, careCircle: careCircle)
                            )
                            .font(.footnote)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(minHeight: 44)
        }

        private var name: String {
            let shown = device.name.isEmpty ? String(localized: "Device") : device.name
            return isThis ? String(localized: "\(shown) (This Device)") : shown
        }
    }

    /// The plain lines the page shows for a device (D-35).
    enum AuraCircleWording {
        @MainActor
        static func names(_ ids: [String], model: AuraAppModel, careCircle: AuraCareCircleModel)
            -> String
        {
            ids.map { careCircle.personName($0, patients: model.patients) }
                .formatted(.list(type: .and))
        }

        /// What a device does: whom it records for, whether it reads Health, the Emergency Phone
        /// and that it syncs with the circle.
        @MainActor
        static func doing(_ device: String, model: AuraAppModel, careCircle: AuraCareCircleModel)
            -> String
        {
            var parts: [String] = []
            let records = careCircle.recordsFor(device)
            if careCircle.peopleUsing(device).isEmpty {
                parts.append(String(localized: "Belongs To Not Set"))
            } else if records.isEmpty {
                // Records kept here whose care is not set up yet: say so, not "no one"
                // (2027-01-02, a parent read it as their child's records being gone).
                parts.append(
                    device == careCircle.deviceId && !model.patients.isEmpty
                        ? String(localized: "Care not set up yet")
                        : String(localized: "Records for no one yet"))
            } else {
                let shown = names(records, model: model, careCircle: careCircle)
                parts.append(String(localized: "Records for \(shown)"))
            }
            if let own = careCircle.ownPatient(of: device) {
                if device == careCircle.deviceId, model.settings.bool("readsHealth") {
                    parts.append(
                        String(
                            localized:
                                "Reads \(careCircle.personName(own, patients: model.patients))'s Apple Health"
                        ))
                }
                if careCircle.isEmergencyPhone(device) {
                    parts.append(String(localized: "Emergency Phone"))
                }
            } else {
                parts.append(String(localized: "No health data"))
            }
            parts.append(String(localized: "Care Circle sync"))
            return parts.joined(separator: " · ")
        }

        /// What this iPhone's paired watch does: an own watch measures its owner; a Caregiver
        /// watch starts recordings without heart rate (care-circle.md rule 19).
        @MainActor
        static func watch(model: AuraAppModel, careCircle: AuraCareCircleModel) -> String {
            let records = careCircle.recordsFor(careCircle.deviceId)
            if let own = careCircle.ownPatient(of: careCircle.deviceId) {
                let name = careCircle.personName(own, patients: model.patients)
                return String(
                    localized: "Heart rate in \(name)'s recordings · Sends to this iPhone")
            }
            if records.isEmpty {
                return String(localized: "Starts recordings once this iPhone belongs to someone")
            }
            let shown = names(records, model: model, careCircle: careCircle)
            return String(
                localized: "Starts recordings for \(shown) · No heart rate · Sends to this iPhone")
        }
    }

    /// A person with seizures on the Care Circle page: their details, care (who decides, links,
    /// requests, the Care Log), recording for them, and removing them.
    struct AuraCirclePersonView: View {
        let model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        let person: Patient
        @Environment(\.dismiss) private var dismiss
        @State private var editing = false
        @State private var askRemove = false
        @State private var removeCounts: (total: Int, seizures: Int) = (0, 0)
        @State private var failed = false

        var body: some View {
            List {
                Section {
                    AuraPersonBadge(person: person).frame(minHeight: 44)
                    Button {
                        editing = true
                    } label: {
                        AuraRowLabel(title: "Edit Details", systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("aura.circle.editPerson")
                    if person.id != model.patientId && !model.isRecording {
                        Button {
                            Task { await model.switchPatient(to: person.id) }
                        } label: {
                            AuraRowLabel(
                                title: "Record for This Person",
                                systemImage: "person.crop.circle.badge.checkmark")
                        }
                    }
                }
                AuraCareSection(model: model, careCircle: careCircle, person: person)
                if model.patients.count >= 2 && !model.isRecording {
                    Section {
                        Button {
                            Task {
                                removeCounts = await model.recordsOwned(by: person.id)
                                askRemove = true
                            }
                        } label: {
                            AuraRowLabel(
                                title: "Remove This Person", systemImage: "trash", iconTint: .red)
                        }
                        .accessibilityIdentifier("aura.person.remove")
                    }
                }
            }
            .navigationTitle(auraDisplayName(person))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $editing) {
                NavigationStack { AuraPersonForm(model: model, person: person) }
            }
            .alert("Remove \(auraDisplayName(person))?", isPresented: $askRemove) {
                Button("Remove for Good", role: .destructive) {
                    Task {
                        if await model.removeOrAsk(id: person.id) {
                            dismiss()
                        } else {
                            failed = true
                        }
                    }
                }
                .accessibilityIdentifier("aura.people.removeConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "\(removeCounts.seizures) seizures and \(removeCounts.total - removeCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone."
                )
            }
            .alert("This could not be done. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }
    }

    /// Belongs To (D-35): the one answer per device. A person with seizures' own device, or a
    /// Caregiver device of one or more Caregivers. A shared iPad is always a Caregiver device.
    struct AuraBelongsToView: View {
        let model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        let deviceId: String
        @Environment(\.dismiss) private var dismiss
        @State private var own: String?
        @State private var caregivers: Set<String> = []
        @State private var problem: String?
        @State private var adding = false

        private var device: CareCircleDevice? { careCircle.devices.first { $0.id == deviceId } }
        private var isPad: Bool { device?.platform == "ipad" }

        var body: some View {
            Form {
                if !isPad {
                    Section {
                        ForEach(model.patients) { patient in
                            Button {
                                own = patient.id
                                caregivers = []
                            } label: {
                                HStack {
                                    Text("\(auraDisplayName(patient))'s Own")
                                        .foregroundStyle(Color.primary)
                                    Spacer()
                                    if own == patient.id {
                                        Image(systemName: "checkmark")
                                            .accessibilityLabel(Text("Chosen"))
                                    }
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .accessibilityAddTraits(own == patient.id ? .isSelected : [])
                        }
                    } header: {
                        AuraSectionHeader("Own Device of Someone With Seizures")
                    } footer: {
                        Text(
                            "Only if that person uses it themselves, or it is their emergency phone. It may read their Apple Health, and its paired watch measures them. A parent's or partner's phone is a Caregiver device."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
                Section {
                    ForEach(careCircle.knownCaregivers, id: \.id) { caregiver in
                        Toggle(
                            caregiver.name,
                            isOn: Binding(
                                get: { own == nil && caregivers.contains(caregiver.id) },
                                set: { on in
                                    own = nil
                                    if on {
                                        caregivers.insert(caregiver.id)
                                    } else {
                                        caregivers.remove(caregiver.id)
                                    }
                                }))
                    }
                    Button {
                        adding = true
                    } label: {
                        AuraRowLabel(title: "Add a Caregiver", systemImage: "person.badge.plus")
                    }
                } header: {
                    AuraSectionHeader("Caregiver Device")
                } footer: {
                    Text(
                        "Records for the people these Caregivers care for. Never reads health data, and its watch takes no heart rate. A device of several Caregivers holds everything any of them may see."
                    )
                    .foregroundStyle(Color.primary)
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle("Belongs To")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let people = own.map { Set([$0]) } ?? caregivers
                            problem = await careCircle.setBelongsTo(deviceId, to: people)
                            if problem == nil { dismiss() }
                        }
                    }
                    .disabled(own == nil && caregivers.isEmpty)
                    .accessibilityIdentifier("aura.belongsTo.save")
                    .keyboardShortcut(.defaultAction)
                }
            }
            .sheet(isPresented: $adding) {
                NavigationStack { AuraAddCaregiverView(model: model, careCircle: careCircle) }
            }
            .onAppear {
                let people = Set(careCircle.peopleUsing(deviceId))
                if let patient = careCircle.ownPatient(of: deviceId) {
                    own = patient
                } else {
                    caregivers = people
                }
            }
        }
    }

    /// A Caregiver on the Care Circle page: their name and phone (D-35). The phone is what an
    /// emergency plan that chose them from the Care Circle calls.
    struct AuraCircleCaregiverView: View {
        @Bindable var careCircle: AuraCareCircleModel
        let caregiverId: String
        @Environment(\.dismiss) private var dismiss
        @State private var name = ""
        @State private var phone = ""
        @State private var problem: String?

        private var mayEdit: Bool { careCircle.mayEditCaregiver(caregiverId) }

        /// A name, and a phone that is empty or a number.
        private var isValid: Bool {
            let phone = AuraCareCircleModel.cleanPhone(phone)
            return !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && (phone.isEmpty || EmergencyPlanContent.isNumber(phone))
        }

        var body: some View {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textContentType(.name)
                        .disabled(!mayEdit)
                        .accessibilityIdentifier("aura.caregiver.name")
                    TextField("Phone", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .disabled(!mayEdit)
                        .accessibilityIdentifier("aura.caregiver.phone")
                } footer: {
                    Text(
                        "Emergency plans that chose this Caregiver from the Care Circle call this number."
                    )
                    .foregroundStyle(Color.primary)
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle(careCircle.caregiverName(caregiverId))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mayEdit {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            Task {
                                problem = await careCircle.updateCaregiver(
                                    caregiverId, name: name, phone: phone)
                                if problem == nil { dismiss() }
                            }
                        }
                        .disabled(!mayEdit || !isValid)
                        .accessibilityIdentifier("aura.caregiver.save")
                    }
                }
            }
            .onAppear {
                name = careCircle.caregiverNames[caregiverId] ?? ""
                phone = careCircle.caregiverPhones[caregiverId] ?? ""
            }
        }
    }
#endif
