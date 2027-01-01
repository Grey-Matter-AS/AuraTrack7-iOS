// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// A person's colour, from the stored hex code.
    extension PatientColor {
        var color: Color {
            let digits = hex.dropFirst()
            let value = UInt32(digits, radix: 16) ?? 0
            return Color(
                red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255,
                blue: Double(value & 0xff) / 255)
        }

        /// The colour's name (screen strings stay English for now, N12 decision 8).
        var name: String {
            switch code {
            case "blue": String(localized: "Blue")
            case "teal": String(localized: "Teal")
            case "green": String(localized: "Green")
            case "amber": String(localized: "Amber")
            case "red": String(localized: "Red")
            case "pink": String(localized: "Pink")
            case "purple": String(localized: "Purple")
            default: String(localized: "Slate")
            }
        }
    }

    /// A person's name as shown; one without a name yet is "Unnamed Person".
    func auraDisplayName(_ person: Patient?) -> String {
        guard let person, !person.name.trimmingCharacters(in: .whitespaces).isEmpty else {
            return String(localized: "The Person")
        }
        return person.name
    }

    /// The person's colour dot and name, shown from two people on (F-111).
    /// The person as the one who records: their name, or "The Person" before they have one.
    func auraRecorderName(_ person: Patient?) -> String {
        let name = person?.name.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? String(localized: "The Person") : name
    }

    struct AuraPersonBadge: View {
        let person: Patient?

        var body: some View {
            HStack(spacing: 8) {
                Image(systemName: "circle.fill")
                    .foregroundStyle(PatientColor.of(hex: person?.color ?? "").color)
                    .accessibilityHidden(true)
                Text(verbatim: auraDisplayName(person))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "Recording for": a menu of the people on Home, from two people on. Not during a recording.
    struct AuraPersonSwitcher: View {
        let model: AuraAppModel

        var body: some View {
            Menu {
                ForEach(model.patients) { person in
                    Button {
                        Task { await model.switchPatient(to: person.id) }
                    } label: {
                        if person.id == model.patientId {
                            Label(auraDisplayName(person), systemImage: "checkmark")
                        } else {
                            Text(verbatim: auraDisplayName(person))
                        }
                    }
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recording For").font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    AuraPersonBadge(person: model.patient).font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .foregroundStyle(.primary)
            .disabled(model.isRecording)
            .accessibilityLabel(Text("Recording for \(auraDisplayName(model.patient))"))
            .accessibilityHint(Text("Chooses another person."))
            .accessibilityIdentifier("aura.home.person")
        }
    }

    /// More → People (F-601): everyone recorded here, with their colour. Add, change, record for,
    /// remove (from two people on, never during a recording, after a question).
    struct AuraPeopleView: View {
        let model: AuraAppModel
        @State private var editing: Patient?
        @State private var adding = false
        @State private var removing: Patient?
        @State private var removingCounts: (total: Int, seizures: Int) = (0, 0)
        @State private var failed = false
        @State private var addingCaregiver = false

        /// The Care Circle's caregivers this device may know (D-33, care-circle.md rule 5).
        @ViewBuilder private var caregiversSection: some View {
            if let household = model.household, household.sharesInHousehold {
                Section {
                    ForEach(household.knownCaregivers, id: \.id) { caregiver in
                        Text(
                            caregiver.name
                                + (household.myPeople.contains(caregiver.id)
                                    ? String(localized: " (You)") : ""))
                    }
                    if household.decidesForAnyone || household.myPeople.isEmpty {
                        Button {
                            addingCaregiver = true
                        } label: {
                            AuraRowLabel(title: "Add a Caregiver", systemImage: "person.badge.plus")
                        }
                        .accessibilityIdentifier("aura.people.addCaregiver")
                    }
                } header: {
                    AuraSectionHeader("Caregivers")
                } footer: {
                    Text(
                        "A caregiver sees all the records of the people they are linked to, receives their alerts and can record for them. Link caregivers on each person's page."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }

        var body: some View {
            List {
                Section {
                    ForEach(model.patients) { person in
                        row(person)
                    }
                } footer: {
                    Text(
                        "Each person's seizures, medications and notes are kept separate. Their colour tells them apart on Home, in History and while recording."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Button {
                        adding = true
                    } label: {
                        AuraRowLabel(title: "Add a Person", systemImage: "person.badge.plus")
                    }
                    .accessibilityIdentifier("aura.people.add")
                }
                caregiversSection
            }
            .navigationTitle("People")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) {
                NavigationStack { AuraPersonForm(model: model, person: nil) }
            }
            .sheet(isPresented: $addingCaregiver) {
                if let household = model.household {
                    NavigationStack { AuraAddCaregiverView(model: model, household: household) }
                }
            }
            .sheet(item: $editing) { person in
                NavigationStack { AuraPersonForm(model: model, person: person) }
            }
            .alert(
                removing.map { "Remove \(auraDisplayName($0))?" } ?? "",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                presenting: removing
            ) { person in
                Button("Remove for Good", role: .destructive) {
                    Task {
                        if !(await model.removeOrAsk(id: person.id)) { failed = true }
                        removing = nil
                    }
                }
                .accessibilityIdentifier("aura.people.removeConfirm")
                Button("Cancel", role: .cancel) { removing = nil }
            } message: { _ in
                Text(
                    "\(removingCounts.seizures) seizures and \(removingCounts.total - removingCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone."
                )
            }
            .alert("This could not be done. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private func row(_ person: Patient) -> some View {
            HStack {
                Button {
                    editing = person
                } label: {
                    HStack(spacing: 12) {
                        AuraPersonBadge(person: person)
                        Spacer()
                        if person.id == model.patientId {
                            Text("Recording For").font(.callout)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Changes this person."))
                .accessibilityIdentifier("aura.people.person.\(auraDisplayName(person))")
            }
            .swipeActions(edge: .trailing) {
                if model.patients.count >= 2 && !model.isRecording {
                    Button("Remove", systemImage: "trash", role: .destructive) {
                        Task { await askToRemove(person) }
                    }
                }
            }
            .contextMenu {
                if person.id != model.patientId && !model.isRecording {
                    Button(
                        "Record for This Person", systemImage: "person.crop.circle.badge.checkmark"
                    ) {
                        Task { await model.switchPatient(to: person.id) }
                    }
                }
                Button("Edit", systemImage: "square.and.pencil") { editing = person }
                if model.patients.count >= 2 && !model.isRecording {
                    Button("Remove", systemImage: "trash", role: .destructive) {
                        Task { await askToRemove(person) }
                    }
                }
            }
        }

        private func askToRemove(_ person: Patient) async {
            removingCounts = await model.recordsOwned(by: person.id)
            removing = person
        }
    }

    /// Adds or changes a person: name, date of birth, emergency contact and phone, colour.
    struct AuraPersonForm: View {
        let model: AuraAppModel
        let person: Patient?
        @Environment(\.dismiss) private var dismiss
        @State private var name = ""
        @State private var hasBirthDate = false
        @State private var birthDate = Date()
        @State private var contact = ""
        @State private var phone = ""
        @State private var color = PatientColor.all[0].hex
        @State private var bodyFigure = Patient.figures[0]
        @State private var caregiverName = ""
        @State private var caregiverPhone = ""
        @State private var caregiverIsContact = false
        /// The caregiver's details as stored, so only a change is written.
        @State private var storedCaregiver: [String: AuraJSON] = [:]
        @State private var askRemove = false
        @State private var removeCounts: (total: Int, seizures: Int) = (0, 0)
        @State private var failed = false

        /// Care in the Care Circle (D-33, N16c): who decides, the linked caregivers.
        @ViewBuilder private var sharingSection: some View {
            if let person, let household = model.household, household.sharesInHousehold {
                AuraCareSection(model: model, household: household, person: person)
            }
        }

        var body: some View {
            Form {
                sharingSection
                Section {
                    TextField("Name", text: $name, axis: .vertical)
                        .textContentType(.name)
                        .accessibilityIdentifier("aura.person.name")
                    Toggle("Date of Birth", isOn: $hasBirthDate.animation())
                        .accessibilityIdentifier("aura.person.hasBirthDate")
                    if hasBirthDate {
                        DatePicker(
                            "Date", selection: $birthDate, in: ...Date(),
                            displayedComponents: .date)
                    }
                }
                Section {
                    TextField("Name", text: $caregiverName, axis: .vertical)
                        .textContentType(.name)
                        .accessibilityIdentifier("aura.person.caregiverName")
                    TextField("Phone", text: $caregiverPhone, axis: .vertical)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .accessibilityIdentifier("aura.person.caregiverPhone")
                    Toggle("Also the Emergency Contact", isOn: $caregiverIsContact.animation())
                        .accessibilityIdentifier("aura.person.caregiverIsContact")
                } header: {
                    AuraSectionHeader("Main Caregiver")
                } footer: {
                    Text(
                        "Shown with the contacts on the emergency screen. Caregivers who share the records in a Care Circle are added in People."
                    )
                    .foregroundStyle(Color.primary)
                }
                // The caregiver can be the emergency contact; otherwise someone else is named.
                if !caregiverIsContact {
                    Section {
                        TextField("Name", text: $contact, axis: .vertical)
                            .accessibilityIdentifier("aura.person.contact")
                        TextField("Phone", text: $phone, axis: .vertical)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .accessibilityIdentifier("aura.person.phone")
                    } header: {
                        AuraSectionHeader("Emergency Contact")
                    }
                }
                Section {
                    AuraChoiceRow(
                        title: "Colour", selection: $color,
                        options: PatientColor.all.map { ($0.hex, $0.name) }
                    )
                    .accessibilityIdentifier("aura.person.color")
                }
                AuraFigureChoice(selection: $bodyFigure)
                if let person, model.patients.count >= 2, !model.isRecording {
                    Section {
                        if person.id != model.patientId {
                            Button {
                                Task {
                                    await model.switchPatient(to: person.id)
                                    dismiss()
                                }
                            } label: {
                                AuraRowLabel(
                                    title: "Record for This Person",
                                    systemImage: "person.crop.circle.badge.checkmark")
                            }
                        }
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
            .navigationTitle(person == nil ? "Add a Person" : "Edit Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(Self.oneLine(name).isEmpty)
                        .accessibilityIdentifier("aura.person.save")
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear(perform: fill)
            .task { await fillCaregiver() }
            .alert("Remove \(auraDisplayName(person))?", isPresented: $askRemove) {
                Button("Remove for Good", role: .destructive) {
                    Task {
                        if let person, await model.removeOrAsk(id: person.id) {
                            dismiss()
                        } else {
                            failed = true
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "\(removeCounts.seizures) seizures and \(removeCounts.total - removeCounts.seizures) other records of this person will be deleted from this device and will not be in the next backup. This cannot be undone."
                )
            }
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
        }

        private func fill() {
            guard let person else { return }
            name = person.name
            contact = person.emergencyContact
            phone = person.emergencyPhone
            color = PatientColor.of(hex: person.color).hex
            bodyFigure = person.bodyFigure
            if let day = person.dateOfBirth, let date = Self.dayFormatter.date(from: day) {
                hasBirthDate = true
                birthDate = date
            }
        }

        private func fillCaregiver() async {
            guard let person else { return }
            let theirs = await model.settings(of: person.id)
            caregiverName = theirs.string("carerName")
            caregiverPhone = theirs.string("carerPhone")
            caregiverIsContact = theirs.bool("carerIsContact")
            storedCaregiver = [
                "carerName": .string(caregiverName), "carerPhone": .string(caregiverPhone),
                "carerIsContact": .bool(caregiverIsContact),
            ]
        }

        /// The caregiver's details before any are given.
        private static let unset: [String: AuraJSON] = [
            "carerName": .string(""), "carerPhone": .string(""), "carerIsContact": .bool(false),
        ]

        private static var dayFormatter: DateFormatter {
            let formatter = DateFormatter()
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter
        }

        /// The fields wrap so long text is never clipped; a line break typed in one becomes a space.
        static func oneLine(_ text: String) -> String {
            text.split(whereSeparator: \.isNewline).joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
        }

        private func save() async {
            var changed = person ?? Patient(name: "")
            changed.name = Self.oneLine(name)
            changed.emergencyContact = Self.oneLine(contact)
            changed.emergencyPhone = Self.oneLine(phone)
            // An unknown colour the record held stays unless another was picked.
            if person == nil || PatientColor.of(hex: person?.color ?? "").hex != color {
                changed.color = color
            }
            changed.dateOfBirth = hasBirthDate ? Self.dayFormatter.string(from: birthDate) : nil
            changed.bodyFigure = bodyFigure
            let savedId: String? =
                person == nil
                ? await model.addPatient(changed)
                : (await model.updatePatient(changed) ? changed.id : nil)
            var ok = savedId != nil
            if let savedId {
                // The caregiver's details are this person's settings.
                for (key, value) in [
                    ("carerName", AuraJSON.string(Self.oneLine(caregiverName))),
                    ("carerPhone", .string(Self.oneLine(caregiverPhone))),
                    ("carerIsContact", .bool(caregiverIsContact)),
                ] where value != (storedCaregiver[key] ?? Self.unset[key]) {
                    ok = await model.setSetting(key, value, for: savedId) && ok
                }
            }
            if ok {
                AccessibilityNotification.Announcement(String(localized: "Saved")).post()
                dismiss()
            } else {
                failed = true
            }
        }
    }
#endif
