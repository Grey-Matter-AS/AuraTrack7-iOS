// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraSync
    import SwiftUI

    // The Care Circle's screens (D-33, docs/spec/care-circle.md; N16c): Care on a patient's page,
    // setting it up, linking caregivers, requests, who uses this device, and Home's notices.

    extension AuraHouseholdModel {
        /// A person's name: a patient this device holds, else a caregiver's name.
        func personName(_ id: String, patients: [Patient]) -> String {
            if let patient = patients.first(where: { $0.id == id }) {
                return auraDisplayName(patient)
            }
            return caregiverName(id)
        }
    }

    /// Care on a patient's page: who decides, the linked caregivers, requests and the log.
    struct AuraCareSection: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        let person: Patient
        @State private var problem: String?

        private var name: String { auraDisplayName(person) }
        private var decides: Bool { household.decidesHere(for: person.id) }

        var body: some View {
            Section {
                if let state = household.care(of: person.id) {
                    content(state)
                } else {
                    Text(
                        "No one has set up who cares for \(name) yet. Until then, every device in the Care Circle holds \(name)'s records."
                    )
                    NavigationLink {
                        AuraCareSetUpView(model: model, household: household, person: person)
                    } label: {
                        AuraRowLabel(title: "Set Up Care", systemImage: "person.2")
                    }
                    .accessibilityIdentifier("aura.care.setUp")
                }
                if let problem {
                    Text(problem).accessibilityIdentifier("aura.care.problem")
                }
            } header: {
                AuraSectionHeader("Care")
            }
        }

        @ViewBuilder private func content(_ state: CareState) -> some View {
            if household.myPeople.contains(person.id)
                || !household.myPeople.isDisjoint(with: state.caregivers)
            {
                Toggle(
                    "\(name) Can Consent",
                    isOn: Binding(
                        get: { state.canConsent },
                        set: { value in
                            Task { problem = await household.setConsent(value, for: person.id) }
                        })
                )
                .disabled(!mayChangeConsent(state))
                .accessibilityIdentifier("aura.care.canConsent")
            } else {
                LabeledContent(
                    "\(name) Can Consent",
                    value: state.canConsent ? String(localized: "Yes") : String(localized: "No"))
            }
            Text(
                state.canConsent
                    ? "\(name) decides who is linked and what happens to \(name)'s information."
                    : "Every linked caregiver has an equal say about \(name)'s information."
            )
            .font(.footnote)
            if household.notConfirmed(person.id) {
                Text("Not yet confirmed by \(name).").accessibilityIdentifier(
                    "aura.care.notConfirmed")
                if household.myPeople.contains(person.id) {
                    Button("Confirm") {
                        Task { problem = await household.confirmCare(of: person.id) }
                    }
                } else if !household.patientHasDevice(person.id)
                    && !household.myPeople.isDisjoint(with: state.caregivers)
                {
                    Button("\(name) Agreed in Person") {
                        Task { problem = await household.confirmCare(of: person.id) }
                    }
                    .accessibilityIdentifier("aura.care.inPerson")
                }
            }
            ForEach(state.caregivers, id: \.self) { caregiver in
                let isMe = household.myPeople.contains(caregiver)
                HStack {
                    Text(
                        household.caregiverName(caregiver)
                            + (isMe ? String(localized: " (You)") : ""))
                    Spacer()
                    if isMe || decides {
                        Button(isMe ? "Step Down" : "Unlink", role: .destructive) {
                            Task { problem = await household.unlink(caregiver, from: person.id) }
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("aura.care.unlink")
                    }
                }
            }
            if decides {
                NavigationLink {
                    AuraLinkCaregiverView(household: household, patient: person.id, name: name)
                } label: {
                    AuraRowLabel(title: "Link a Caregiver", systemImage: "person.badge.plus")
                }
                .accessibilityIdentifier("aura.care.link")
                if state.canConsent {
                    Toggle(
                        "Caregivers May Share Reports",
                        isOn: Binding(
                            get: { state.sharesReports },
                            set: { value in
                                Task {
                                    problem = await household.setSharesReports(
                                        value, for: person.id)
                                }
                            }))
                }
            }
            ForEach(household.requestsToAgree(for: person.id)) { request in
                VStack(alignment: .leading, spacing: 8) {
                    Text(requestText(request))
                    HStack {
                        Button("Agree") {
                            Task {
                                let done = await household.agree(request)
                                problem = done.problem
                                if let patient = done.deletes {
                                    _ = await model.removePatient(id: patient)
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Decline") { Task { await household.decline(request) } }
                            .buttonStyle(.bordered)
                    }
                }
                .accessibilityIdentifier("aura.care.request")
            }
            NavigationLink {
                AuraCareLogView(model: model, household: household, patient: person.id)
            } label: {
                AuraRowLabel(title: "Care Log", systemImage: "list.bullet.rectangle")
            }
        }

        /// The patient decides; a caregiver may switch an adult to "can't consent" or hand over.
        private func mayChangeConsent(_ state: CareState) -> Bool {
            if household.myPeople.contains(person.id) { return state.canConsent || state.undoable }
            return !household.myPeople.isDisjoint(with: state.caregivers)
        }

        private func requestText(_ request: CareRequest) -> String {
            let by = household.caregiverName(request.by)
            if request.kind == "deletePatient" {
                return String(
                    localized: "\(by) asks to remove \(name) and all of \(name)'s records.")
            }
            return String(
                localized: "\(by) asks to unlink \(household.caregiverName(request.target)).")
        }
    }

    /// Setting up care for a patient no one has set up yet (rules 6, 24).
    struct AuraCareSetUpView: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        let person: Patient
        @Environment(\.dismiss) private var dismiss
        /// No default: Yes or No must be chosen (first-launch review).
        @State private var canConsent: Bool?
        @State private var chosen: Set<String> = []
        @State private var problem: String?

        private var name: String { auraDisplayName(person) }

        /// The first care state is signed by the patient's device or a listed caregiver's (rule 14).
        private var maySign: Bool {
            household.myPeople.contains(person.id) || !household.myPeople.isDisjoint(with: chosen)
        }

        var body: some View {
            Form {
                if household.myPeople.isEmpty {
                    Section {
                        Text("First choose who uses this device: \(name) or a caregiver.")
                        NavigationLink {
                            AuraWhoUsesView(model: model, household: household)
                        } label: {
                            AuraRowLabel(title: "Who Uses This Device?", systemImage: "iphone")
                        }
                        .accessibilityIdentifier("aura.care.setUp.whoUses")
                    }
                }
                Section {
                    Picker("\(name) Can Consent", selection: $canConsent) {
                        Text("Yes").tag(Bool?.some(true))
                        Text("No").tag(Bool?.some(false))
                    }
                    .pickerStyle(.inline)
                    .accessibilityIdentifier("aura.care.setUp.canConsent")
                } footer: {
                    Text(
                        "Choose Yes if \(name) can decide who is linked. Choose No for a child, or for an adult who cannot decide: every linked caregiver then decides."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    ForEach(household.knownCaregivers, id: \.id) { caregiver in
                        Toggle(
                            caregiver.name,
                            isOn: Binding(
                                get: { chosen.contains(caregiver.id) },
                                set: {
                                    if $0 {
                                        chosen.insert(caregiver.id)
                                    } else {
                                        chosen.remove(caregiver.id)
                                    }
                                }))
                    }
                    if household.knownCaregivers.isEmpty {
                        Text("No caregivers in the Care Circle yet. Add one in People.")
                    }
                } header: {
                    AuraSectionHeader("Caregivers")
                } footer: {
                    Text(
                        "Each linked caregiver sees all of \(name)'s records, receives the alerts and can record for them."
                    )
                    .foregroundStyle(Color.primary)
                }
                if let problem { Section { Text(problem) } }
                Section {
                    Button("Save") {
                        Task {
                            guard let canConsent else { return }
                            problem = await household.setUpCare(
                                for: person.id, canConsent: canConsent, caregivers: Array(chosen))
                            if problem == nil { dismiss() }
                        }
                    }
                    .disabled(
                        canConsent == nil || (canConsent == false && chosen.isEmpty) || !maySign
                    )
                    .accessibilityIdentifier("aura.care.setUp.save")
                }
            }
            // Who uses this device is linked by default when they are a caregiver.
            .onAppear {
                let caregivers = Set(household.knownCaregivers.map(\.id))
                chosen.formUnion(
                    household.myPeople.intersection(caregivers).subtracting([person.id]))
            }
            .navigationTitle("Set Up Care")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Links a caregiver of the circle to a patient (rule 3).
    struct AuraLinkCaregiverView: View {
        @Bindable var household: AuraHouseholdModel
        let patient: String
        let name: String
        @Environment(\.dismiss) private var dismiss
        @State private var problem: String?

        private var candidates: [(id: String, name: String)] {
            let linked = Set(household.care(of: patient)?.caregivers ?? [])
            return household.knownCaregivers.filter { !linked.contains($0.id) && $0.id != patient }
        }

        var body: some View {
            Form {
                Section {
                    ForEach(candidates, id: \.id) { caregiver in
                        Button(caregiver.name) {
                            Task {
                                problem = await household.link([caregiver.id], to: patient)
                                if problem == nil { dismiss() }
                            }
                        }
                    }
                    if candidates.isEmpty {
                        Text("Every caregiver in the Care Circle is linked. Add another in People.")
                    }
                } footer: {
                    Text(
                        "A linked caregiver sees all of \(name)'s records, receives the alerts and can record for them."
                    )
                    .foregroundStyle(Color.primary)
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle("Link a Caregiver")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// A new caregiver: name, patients, and whether they use this device.
    struct AuraAddCaregiverView: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        @Environment(\.dismiss) private var dismiss
        @State private var name = ""
        @State private var chosen: Set<String> = []
        @State private var usesThisDevice: Bool
        @State private var problem: String?

        /// `usesThisDevice` starts on when opened from "Who uses this device?".
        init(
            model: AuraAppModel, household: AuraHouseholdModel, usesThisDevice: Bool = false,
            name: String = ""
        ) {
            self.model = model
            self.household = household
            _usesThisDevice = State(initialValue: usesThisDevice)
            _name = State(initialValue: name)
        }

        private var patients: [Patient] {
            model.patients.filter {
                household.decidesHere(for: $0.id) && !household.isUndecided($0.id)
            }
        }

        var body: some View {
            Form {
                Section {
                    TextField("Name", text: $name).textContentType(.name)
                        .accessibilityIdentifier("aura.caregiver.name")
                }
                if !patients.isEmpty {
                    Section {
                        ForEach(patients) { patient in
                            Toggle(
                                auraDisplayName(patient),
                                isOn: Binding(
                                    get: { chosen.contains(patient.id) },
                                    set: {
                                        if $0 {
                                            chosen.insert(patient.id)
                                        } else {
                                            chosen.remove(patient.id)
                                        }
                                    }))
                        }
                    } header: {
                        AuraSectionHeader("Cares For")
                    }
                }
                if household.myPeople.isEmpty {
                    Section {
                        Toggle("Uses This Device", isOn: $usesThisDevice)
                    }
                }
                if let problem { Section { Text(problem) } }
                Section {
                    Button("Add") {
                        Task {
                            problem = await household.addCaregiver(
                                name: name, caringFor: Array(chosen), usesThisDevice: usesThisDevice
                            )
                            if problem == nil { dismiss() }
                        }
                    }
                    .disabled(AuraPersonForm.oneLine(name).isEmpty)
                    .accessibilityIdentifier("aura.caregiver.add")
                }
            }
            .navigationTitle("Add a Caregiver")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Who uses this device (rule 15): asked once the device is in a circle without a person.
    struct AuraWhoUsesView: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        @Environment(\.dismiss) private var dismiss
        @State private var problem: String?
        @State private var adding = false

        var body: some View {
            Form {
                if !model.patients.isEmpty {
                    Section {
                        ForEach(model.patients) { patient in
                            Button("Yes, \(auraDisplayName(patient))'s Own") { choose(patient.id) }
                        }
                    } header: {
                        AuraSectionHeader("Is This the Own Device of Someone With Seizures?")
                    } footer: {
                        Text(
                            "Choose this only if that person uses it themselves, or it is their emergency phone. A parent's or partner's phone counts as a caregiver's."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
                Section {
                    ForEach(household.knownCaregivers, id: \.id) { caregiver in
                        Button("I Am \(caregiver.name)") { choose(caregiver.id) }
                    }
                    Button("I Am a Caregiver Not Listed Yet") { adding = true }
                        .accessibilityIdentifier("aura.whoUses.newCaregiver")
                } header: {
                    AuraSectionHeader("Or a Caregiver's Device?")
                } footer: {
                    Text(
                        "This device then holds the records that person may see. A device used by several people holds everything any of them may see."
                    )
                    .foregroundStyle(Color.primary)
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle("Who Uses This Device?")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) {
                NavigationStack {
                    // The wizard's main caregiver is offered as the name; it can be changed.
                    AuraAddCaregiverView(
                        model: model, household: household, usesThisDevice: true,
                        name: model.settings.string("carerName"))
                }
            }
        }

        private func choose(_ person: String) {
            Task {
                problem = await household.useThisDevice(for: person)
                if problem == nil { dismiss() }
            }
        }
    }

    /// The patient's care log (rule 8).
    struct AuraCareLogView: View {
        let model: AuraAppModel
        let household: AuraHouseholdModel
        let patient: String
        @State private var entries: [CareLogEntry] = []

        var body: some View {
            List {
                ForEach(entries) { entry in
                    VStack(alignment: .leading) {
                        Text(text(entry))
                        Text(
                            Date(timeIntervalSince1970: Double(entry.atMs) / 1000).formatted(
                                date: .abbreviated, time: .shortened)
                        )
                        .font(.footnote)
                    }
                }
                if entries.isEmpty { Text("Nothing has changed yet.") }
            }
            .navigationTitle("Care Log")
            .navigationBarTitleDisplayMode(.inline)
            .task { entries = await household.household?.careLog(of: patient) ?? [] }
        }

        private func text(_ entry: CareLogEntry) -> String {
            let by = household.personName(entry.by, patients: model.patients)
            let names = entry.detail.split(separator: ",").map {
                household.personName(String($0), patients: model.patients)
            }.joined(separator: ", ")
            switch entry.kind {
            case "link": return String(localized: "\(by) linked \(names).")
            case "unlink": return String(localized: "\(by) unlinked \(names).")
            case "consent": return String(localized: "\(by) changed who decides.")
            case "undo": return String(localized: "\(by) undid a change of who decides.")
            case "export": return String(localized: "\(by) shared a report or file.")
            case "inPerson": return String(localized: "\(by) recorded an agreement in person.")
            case "deletePatient": return String(localized: "\(by) agreed to remove all records.")
            default: return String(localized: "\(by) changed the care settings.")
            }
        }
    }

    /// Home's Care Circle notices, one line each, opening the page that answers it.
    struct AuraCareNotices: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        @State private var problem: String?

        var body: some View {
            if household.sharesInHousehold {
                if household.myPeople.isEmpty {
                    NavigationLink {
                        AuraWhoUsesView(model: model, household: household)
                    } label: {
                        AuraRowLabel(
                            title: "Who Uses This Device?",
                            systemImage: "person.crop.circle.badge.questionmark")
                    }
                    .accessibilityIdentifier("aura.home.care.whoUses")
                }
                ForEach(household.undoable, id: \.self) { patient in
                    let who =
                        household.care(of: patient)?.caregivers.map(household.caregiverName).joined(
                            separator: ", ") ?? ""
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(who) now decides about your information.")
                        Button("Not Right? Undo") {
                            Task { problem = await household.setConsent(true, for: patient) }
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("aura.home.care.undo")
                    }
                }
                ForEach(model.patients) { patient in
                    if household.isUndecided(patient.id) {
                        NavigationLink {
                            AuraCareSetUpView(model: model, household: household, person: patient)
                        } label: {
                            AuraRowLabel(
                                title: "Set up who cares for \(auraDisplayName(patient))",
                                systemImage: "person.2")
                        }
                        .accessibilityIdentifier("aura.home.care.setUp")
                    }
                }
                let asks = household.requestsToAgree()
                if !asks.isEmpty {
                    Text(
                        asks.count == 1
                            ? "1 change is waiting for your agreement, in People."
                            : "\(asks.count) changes are waiting for your agreement, in People."
                    )
                    .accessibilityIdentifier("aura.home.care.requests")
                }
                let waitingHome = household.waitingToGoHome.values.reduce(0, +)
                if waitingHome > 0 {
                    Text(
                        "\(waitingHome) records made here have not yet reached the devices of those who decide. They are kept here until then."
                    )
                    .font(.footnote)
                    .accessibilityIdentifier("aura.home.care.waitingHome")
                }
                if let problem { Text(problem) }
            }
        }
    }
#endif
