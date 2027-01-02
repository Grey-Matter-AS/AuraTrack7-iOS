// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import ContactsUI
    import SwiftUI

    /// The person's emergency plan as the emergency screen shows it (N12.13): what to do, the
    /// rescue medication, when to call, then Call buttons for the number and each contact. Only
    /// what the family typed; empty parts are left out. Call buttons are on the emergency screen
    /// only, never on the recording screen (your decision, 2026-12-28); iOS asks before calling.
    struct AuraEmergencyPlanCard: View {
        let model: AuraAppModel
        /// False beside the recording screen's timer on iPad (N19): the plan to read, no buttons.
        var showsCalls = true

        var body: some View {
            let content = model.planContent
            VStack(alignment: .leading, spacing: 16) {
                part("What to Do", content.firstAid, id: "firstAid")
                if !model.emergencyMedications.isEmpty || !blank(content.rescueInstructions) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Rescue Medication").font(.headline)
                            .accessibilityAddTraits(.isHeader)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(model.emergencyMedications) { medication in
                            Text(verbatim: medication.name).bold()
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !blank(content.rescueInstructions) {
                            Text(verbatim: content.rescueInstructions)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.plan.rescue")
                }
                part("When to Call an Ambulance", content.callWhen, id: "callWhen")
                if showsCalls { calls }
                if let day = reviewedDay(content.reviewedOn) {
                    Text("Checked with the doctor on \(day).")
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("aura.plan.reviewedOn")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        @ViewBuilder
        private func part(_ title: LocalizedStringKey, _ text: String, id: String) -> some View {
            if !blank(text) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aura.plan.\(id)")
            }
        }

        private var calls: some View {
            let number = model.emergencyNumber.number
            let people = model.planContacts
            let abroad = model.emergencyAbroad
            return VStack(alignment: .leading, spacing: 10) {
                // During a trip, the local number with the country's name (rules.md#trips 8).
                callButton(
                    abroad.map { Text("Call \(number) (\($0.country))") } ?? Text("Call \(number)"),
                    number: number, prominent: true, id: "aura.plan.callNumber")
                if let abroad {
                    Group {
                        if !abroad.listed {
                            Text(
                                "This country is not in the app's list. 112 reaches emergency services from most mobile phones, but check the local number."
                            )
                        } else if abroad.also112 {
                            Text("112 also works.")
                        }
                    }
                    .font(.footnote)
                    .accessibilityIdentifier("aura.plan.abroadNote")
                }
                ForEach(Array(people.enumerated()), id: \.offset) { index, contact in
                    callButton(
                        Text("Call \(contact.name)"), number: contact.phone, prominent: false,
                        id: "aura.plan.callContact.\(index)")
                }
                // One message to every contact (N17): works without the relay or a Care Circle.
                if let url = textURL(people.map(\.phone)) {
                    Link(destination: url) {
                        Label("Text Your Contacts", systemImage: "message")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.plan.textContacts")
                }
            }
        }

        /// Messages with every contact's number and a short text; the person sends it themselves.
        private func textURL(_ numbers: [String]) -> URL? {
            let clean = numbers.map { $0.filter { $0.isNumber || $0 == "+" } }.filter {
                !$0.isEmpty
            }
            guard !clean.isEmpty else { return nil }
            let body: String
            if let start = model.controller?.session?.startMs {
                let time = Date(timeIntervalSince1970: Double(start) / 1000)
                    .formatted(date: .omitted, time: .shortened)
                body = String(
                    localized: "A seizure started at \(time). I am recording it in AuraTrack7.")
            } else {
                body = String(localized: "I may need help with a seizure.")
            }
            var parts = URLComponents()
            parts.scheme = "sms"
            parts.path = "/open"
            parts.queryItems = [
                URLQueryItem(name: "addresses", value: clean.joined(separator: ",")),
                URLQueryItem(name: "body", value: body),
            ]
            return parts.url
        }

        @ViewBuilder
        private func callButton(_ title: Text, number: String, prominent: Bool, id: String)
            -> some View
        {
            let digits = number.filter { $0.isNumber || $0 == "+" }
            if let url = URL(string: "tel:\(digits)"), !digits.isEmpty {
                Group {
                    if prominent {
                        Link(destination: url) {
                            Label {
                                title
                            } icon: {
                                Image(systemName: "phone.fill")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.auraDanger)
                    } else {
                        Link(destination: url) {
                            Label {
                                title
                            } icon: {
                                Image(systemName: "phone")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .controlSize(.large)
                .accessibilityIdentifier(id)
            }
        }

        private func blank(_ text: String) -> Bool {
            text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        private func reviewedDay(_ text: String) -> String? {
            guard !text.isEmpty,
                let ms = LocalDates.parseDate(text, zone: .current)
            else { return nil }
            return Date(timeIntervalSince1970: Double(ms) / 1000)
                .formatted(date: .long, time: .omitted)
        }
    }

    /// Settings → Emergency Plan → the person's part: the doctor's instructions, the number, the
    /// contacts from iPhone Contacts, the review day and this device's Lock Screen switch.
    struct AuraEmergencyPlanSections: View {
        let model: AuraAppModel
        @State private var picking = false

        private var name: String { auraDisplayName(model.patient) }

        var body: some View {
            Section {
                Label {
                    Text(
                        "This is what anyone helping \(name) sees on the emergency screen during a recording. Write it with \(name)'s doctor or epilepsy nurse, using their advice. Any part can be left empty and added later."
                    )
                } icon: {
                    Image(systemName: "info.circle").foregroundStyle(Color.accentColor)
                }
                .accessibilityIdentifier("aura.plan.help")
            }
            Section {
                AuraPlanTextRow(
                    model: model, key: "planFirstAid", title: "What to Do During a Seizure",
                    max: 1000,
                    help:
                        "Write the steps the doctor or epilepsy nurse gave you, in order. Keep it short: it is read during a seizure.",
                    offersGeneralFirstAid: true)
            } header: {
                AuraSectionHeader("During a Seizure")
            }
            Section {
                AuraPlanTextRow(
                    model: model, key: "planRescueInstructions", title: "When and How to Give It",
                    max: 500,
                    help:
                        "Copy this exactly from the written plan the doctor gave you: which medication, how much, and when."
                )
            } header: {
                AuraSectionHeader("Rescue Medication")
            } footer: {
                Text(
                    "Rescue medications on the Medications list that are set to show on the emergency screen appear with this text."
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                AuraPlanTextRow(
                    model: model, key: "planCallWhen", title: "When to Call for Help", max: 500,
                    help: "When to call the emergency number or the doctor, as the doctor advised.")
                LabeledContent {
                    AuraSettingTextField(
                        model: model, key: "planEmergencyNumber",
                        title: "\(model.emergencyNumber.number)", phone: true
                    )
                    .multilineTextAlignment(.trailing)
                } label: {
                    Text("Emergency Number")
                }
            } header: {
                AuraSectionHeader("Calling for Help")
            } footer: {
                if model.emergencyNumber.fromRegion {
                    Text(
                        "Leave the number empty to use your region's emergency number, \(model.emergencyNumber.number)."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            Section {
                ForEach(Array(model.planContent.contacts.enumerated()), id: \.offset) {
                    index, stored in
                    let contact = model.resolved(stored)
                    VStack(alignment: .leading, spacing: 2) {
                        LabeledContent {
                            Text(verbatim: contact.phone)
                        } label: {
                            Text(verbatim: contact.name)
                        }
                        Text(noteText(model.note(for: stored))).font(.footnote)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.plan.contact.\(index)")
                }
                .onDelete(perform: removeContacts)
                if model.planContent.contacts.count < EmergencyPlanContent.maxContacts {
                    Button {
                        picking = true
                    } label: {
                        AuraRowLabel(
                            title: "Choose From Contacts",
                            systemImage: "person.crop.circle.badge.plus")
                    }
                    .accessibilityIdentifier("aura.plan.addContact")
                    .background(AuraContactPicker(isPresented: $picking, onPick: addContact))
                    let circle = model.circleContactChoices
                    if !circle.isEmpty {
                        Menu {
                            ForEach(circle, id: \.caregiverId) { choice in
                                Button(choice.name) { addContact(choice) }
                            }
                        } label: {
                            AuraRowLabel(
                                title: "Choose From Care Circle", systemImage: "person.2")
                        }
                        .accessibilityIdentifier("aura.plan.addCircleContact")
                    }
                }
            } header: {
                AuraSectionHeader("Contacts")
            } footer: {
                Text(contactsFooter).foregroundStyle(Color.primary)
            }
            Section {
                AuraReviewedOnRow(model: model)
            } header: {
                AuraSectionHeader("Checked With the Doctor")
            } footer: {
                Text("When the doctor or epilepsy nurse last went through this plan with you.")
                    .foregroundStyle(Color.primary)
            }
            Section {
                LabeledContent(
                    "Show on the Lock Screen",
                    value: model.settings.bool("planOnLockScreen")
                        ? String(localized: "On") : String(localized: "Off"))
                if model.settings.bool("planOnLockScreen"), let text = model.lockScreenText {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Anyone holding this device will see:").bold()
                        Text(verbatim: text).font(.callout)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.plan.lockScreenPreview")
                }
            } footer: {
                Text(
                    "During a recording, the plan appears on the Lock Screen and in the alert, so someone can help without unlocking the device. Off by default. Turned on or off for each device on the Care Circle page."
                )
                .foregroundStyle(Color.primary)
            }
            Section {
                NavigationLink {
                    ScrollView {
                        VStack(spacing: 24) {
                            AuraEmergencyBanner(
                                title: "Long Seizure",
                                message:
                                    "\(model.plan.alertMinutes) minutes have passed since Start. Follow the emergency plan and consider calling for help."
                            )
                            AuraEmergencyPlanCard(model: model)
                        }
                        .padding()
                    }
                    .navigationTitle("Preview")
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    AuraRowLabel(title: "Preview the Emergency Screen", systemImage: "eye")
                }
                .accessibilityIdentifier("aura.plan.preview")
                NavigationLink {
                    AuraTravelCardView(model: model)
                } label: {
                    AuraRowLabel(title: "Travel Card", systemImage: "globe")
                }
                .accessibilityIdentifier("aura.plan.travelCard")
                NavigationLink {
                    AuraTripsView(model: model)
                } label: {
                    AuraRowLabel(title: "Trips", systemImage: "airplane")
                }
                .accessibilityIdentifier("aura.plan.trips")
            } footer: {
                Text(
                    "The travel card shows this plan in the language of the country you are visiting, with the local emergency number. It is translated on this device."
                )
                .foregroundStyle(Color.primary)
            }
        }

        private var contactsFooter: LocalizedStringKey {
            "Up to 3 people to call, from Contacts or from the Care Circle. Anyone with a phone number can be a contact. A Caregiver chosen from the Care Circle keeps their current number."
        }

        private func noteText(_ note: AuraAppModel.PlanContactNote) -> LocalizedStringKey {
            switch note {
            case .alerted: "In the Care Circle: alerted automatically."
            case .noApp: "No app: no automatic alerts."
            case .leftCircle:
                "No longer in the Care Circle: the last name and number are kept. No automatic alerts."
            }
        }

        private func addContact(_ contact: EmergencyPlanContent.Contact) {
            var contacts = model.planContent.contacts
            guard contacts.count < EmergencyPlanContent.maxContacts, !contacts.contains(contact),
                contact.caregiverId == nil
                    || !contacts.contains(where: { $0.caregiverId == contact.caregiverId })
            else { return }
            contacts.append(contact)
            model.set("planContacts", .array(contacts.map(\.json)))
        }

        private func removeContacts(_ offsets: IndexSet) {
            var contacts = model.planContent.contacts
            contacts.remove(atOffsets: offsets)
            model.set("planContacts", .array(contacts.map(\.json)))
        }
    }

    /// "Checked With the Doctor": a switch, then the date.
    private struct AuraReviewedOnRow: View {
        let model: AuraAppModel

        var body: some View {
            let stored = model.settings.string("planReviewedOn")
            Toggle(
                "Checked With the Doctor",
                isOn: Binding(
                    get: { !stored.isEmpty },
                    set: { on in
                        model.set(
                            "planReviewedOn",
                            .string(on ? model.todayKey : ""))
                    })
            )
            .accessibilityIdentifier("aura.plan.reviewed")
            if !stored.isEmpty {
                DatePicker(
                    "Date", selection: binding(stored), in: ...Date(), displayedComponents: .date
                )
                .accessibilityIdentifier("aura.plan.reviewedOn")
            }
        }

        private func binding(_ stored: String) -> Binding<Date> {
            Binding(
                get: {
                    LocalDates.parseDate(stored, zone: .current)
                        .map { Date(timeIntervalSince1970: Double($0) / 1000) } ?? Date()
                },
                set: { date in
                    let ms = Int64(date.timeIntervalSince1970 * 1000)
                    model.set("planReviewedOn", .string(LocalDates.dateKey(ms: ms, zone: .current)))
                })
        }
    }

    /// One written part of the plan: its title and what is written, or "Not written yet", opening
    /// its own page to write it (so it is plainly something to fill in, not text to read).
    struct AuraPlanTextRow: View {
        let model: AuraAppModel
        let key: String
        let title: LocalizedStringKey
        let max: Int
        let help: LocalizedStringKey
        var offersGeneralFirstAid = false

        var body: some View {
            let text = model.settings.string(key)
            NavigationLink {
                AuraPlanTextEditor(
                    model: model, key: key, title: title, max: max, help: help,
                    offersGeneralFirstAid: offersGeneralFirstAid)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Label(title, systemImage: "square.and.pencil").font(.headline)
                    if text.isEmpty {
                        Text("Not written yet. Tap to write it.").italic()
                    } else {
                        Text(verbatim: text).lineLimit(4)
                    }
                }
                .padding(.vertical, 4)
            }
            .accessibilityIdentifier("aura.settings.\(key)")
        }
    }

    /// Writing one part of the plan: a framed box to type in, what to write, and how much is left.
    /// Saved when leaving the page.
    struct AuraPlanTextEditor: View {
        let model: AuraAppModel
        let key: String
        let title: LocalizedStringKey
        let max: Int
        let help: LocalizedStringKey
        var offersGeneralFirstAid = false
        @State private var text = ""
        @State private var loaded = false
        @State private var confirmGeneral = false
        @FocusState private var focused: Bool
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .focused($focused)
                        .accessibilityLabel(Text(title))
                        .accessibilityIdentifier("aura.plan.editor")
                        .onChange(of: text) { _, now in
                            if now.count > max { text = String(now.prefix(max)) }
                        }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(help)
                        Text("\(text.count) of \(max) characters")
                    }
                    .foregroundStyle(Color.primary)
                }
                if offersGeneralFirstAid {
                    Section {
                        Button {
                            // Nothing to replace: no question (2027-01-02).
                            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                text = AuraGeneralFirstAid.text
                            } else {
                                confirmGeneral = true
                            }
                        } label: {
                            AuraRowLabel(
                                title: "Start From General First Aid", systemImage: "cross.case")
                        }
                        .accessibilityIdentifier("aura.plan.useGeneral")
                        .confirmationDialog(
                            "Start from general first aid?", isPresented: $confirmGeneral,
                            titleVisibility: .visible
                        ) {
                            Button("Replace With General First Aid") {
                                text = AuraGeneralFirstAid.text
                            }
                            .accessibilityIdentifier("aura.plan.useGeneralConfirm")
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text(
                                "This replaces what is written now. Check it with the doctor and change it to match their advice."
                            )
                        }
                    } footer: {
                        Text(
                            "General first aid is only a starting point until the doctor has checked it."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // Saves and goes back (2027-01-02: it only closed the keyboard).
                    Button("Done") {
                        focused = false
                        save()
                        dismiss()
                    }
                    .accessibilityIdentifier("aura.plan.editorDone")
                    .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                if !loaded {
                    text = model.settings.string(key)
                    loaded = true
                    focused = text.isEmpty
                }
            }
            .onChange(of: focused) { _, now in if !now { save() } }
            .onDisappear(perform: save)
        }

        private func save() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed != model.settings.string(key) else { return }
            model.set(key, .string(trimmed))
        }
    }

    /// General first aid to start from. **A draft** until the approved source text and its terms
    /// of use are confirmed in the clinical review (N12b answer 2, N23); the family changes it to
    /// what the doctor said.
    enum AuraGeneralFirstAid {
        static var text: String {
            String(
                localized:
                    "Stay calm and stay with them. Note the time. Move hard or sharp things away and cushion the head. Do not hold them down or put anything in their mouth. When the jerking stops, turn them onto their side. Stay until they are back to their usual self."
            )
        }
    }

    /// The system contact picker (no Contacts permission: only the chosen contact and number are
    /// passed to the app). Presented from a hidden controller, as the picker must be presented
    /// modally by UIKit.
    struct AuraContactPicker: UIViewControllerRepresentable {
        @Binding var isPresented: Bool
        let onPick: (EmergencyPlanContent.Contact) -> Void

        func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

        func updateUIViewController(_ host: UIViewController, context: Context) {
            context.coordinator.parent = self
            guard isPresented, host.presentedViewController == nil else { return }
            let picker = CNContactPickerViewController()
            picker.delegate = context.coordinator
            picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
            picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
            // A contact with one number is chosen at once; with several, the number is chosen.
            picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
            DispatchQueue.main.async { host.present(picker, animated: true) }
        }

        func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

        @MainActor final class Coordinator: NSObject, @MainActor CNContactPickerDelegate {
            var parent: AuraContactPicker

            init(parent: AuraContactPicker) { self.parent = parent }

            func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
                parent.isPresented = false
            }

            func contactPicker(
                _ picker: CNContactPickerViewController, didSelect contact: CNContact
            ) {
                if let number = contact.phoneNumbers.first?.value.stringValue {
                    pick(contact, number)
                }
                parent.isPresented = false
            }

            func contactPicker(
                _ picker: CNContactPickerViewController, didSelect property: CNContactProperty
            ) {
                if let number = (property.value as? CNPhoneNumber)?.stringValue {
                    pick(property.contact, number)
                }
                parent.isPresented = false
            }

            private func pick(_ contact: CNContact, _ number: String) {
                let formatted = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
                let name = String((formatted.isEmpty ? number : formatted).prefix(120))
                parent.onPick(.init(name: name, phone: String(number.prefix(40))))
            }
        }
    }
#endif
