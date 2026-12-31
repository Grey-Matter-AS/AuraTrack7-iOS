// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// How the set-up wizard was opened (12.9).
    public enum AuraSetUpMode: Sendable, Equatable {
        /// First launch: starts with the welcome.
        case first
        /// Settings → Set Up Again → change this person's set-up: details and settings only.
        case change
        /// Settings → Set Up Again → add a new person, who is recorded for from then on.
        case add
    }

    /// The set-up wizard (an iOS extra, 12.9). One step a page, each filled with what is stored now;
    /// Next saves that step, so leaving half-way keeps what was done. It writes only the person's
    /// details and settings: never a seizure, medicine, dose, check-in or diary entry (the
    /// Medications step only adds). Close is always there: a seizure can come at any time.
    struct AuraSetUpWizard: View {
        let model: AuraAppModel
        let mode: AuraSetUpMode
        let onFinish: () -> Void

        enum Step: Hashable {
            case person, recorder, plan, modules, doctorPlan, permissions, safety, done
        }

        @State private var path: [Step] = []
        @State private var personId: String?
        @State private var failed = false
        @State private var addingMedicine = false

        // The person.
        @State private var name = ""
        @State private var color = PatientColor.all[0].hex
        @State private var bodyFigure = Patient.figures[0]
        @State private var hasBirthDate = false
        @State private var birthDate = Date()
        // Who records, the caregiver and the emergency contact.
        @State private var recordedBy = "carer"
        @State private var caregiverName = ""
        @State private var caregiverPhone = ""
        @State private var caregiverIsContact = false
        @State private var contact = ""
        @State private var phone = ""
        // The emergency plan.
        @State private var alertMinutes = 5
        @State private var clusterCount = 3
        @State private var clusterWindow = 8
        // What to use, the backup reminder and the app lock.
        @State private var wellbeing = false
        /// Asked of each person, never sex or gender (N12d D4).
        @State private var menstrual = false
        @State private var eeg = false
        @State private var backupReminder = true
        @State private var backupDays = 30
        @State private var appLock = true
        /// The stored details are on the pages. Get Started waits for it: a page pushed before
        /// keeps its first toolbar (Next stayed disabled although the name was then filled).
        @State private var filled = false

        var body: some View {
            NavigationStack(path: $path) {
                Group {
                    if mode == .first { welcome } else { personPage }
                }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .person: personPage
                    case .recorder: recorderPage
                    case .plan: planPage
                    case .modules: modulesPage
                    case .doctorPlan: doctorPlanPage
                    case .permissions: permissionsPage
                    case .safety: safetyPage
                    case .done: donePage
                    }
                }
            }
            .task { await fill() }
            .alert("It could not be saved. Nothing was changed.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
            .sheet(isPresented: $addingMedicine) {
                NavigationStack { AuraMedicationForm(model: model, before: nil) }
            }
        }

        // MARK: Pages

        private var welcome: some View {
            ScrollView {
                VStack(spacing: 24) {
                    AuraWordmark()
                        .padding(.top, 32)
                    Text(
                        "Time seizures as they happen, keep a diary of them, and keep track of medications."
                    )
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    Label {
                        Text(
                            "Everything stays on this iPhone, encrypted. Nothing is sent anywhere unless you choose to."
                        )
                    } icon: {
                        Image(systemName: "lock.shield").foregroundStyle(Color.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(
                        "A few questions to set it up. Each can be skipped and changed later in Settings."
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        path.append(.person)
                    } label: {
                        Text("Get Started").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!filled)
                    .accessibilityIdentifier("aura.setUp.start")
                }
                .padding()
            }
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { closeButton("Not Now") }
        }

        private var personPage: some View {
            Form {
                Section {
                    TextField("Name", text: $name, axis: .vertical)
                        .textContentType(.name)
                        .accessibilityIdentifier("aura.setUp.name")
                    Toggle("Date of Birth", isOn: $hasBirthDate.animation())
                    if hasBirthDate {
                        DatePicker(
                            "Born", selection: $birthDate, in: ...Date(),
                            displayedComponents: .date)
                    }
                    AuraChoiceRow(
                        title: "Colour", selection: $color,
                        options: PatientColor.all.map { ($0.hex, $0.name) })
                } header: {
                    AuraSectionHeader(mode == .add ? "The New Person" : "Whose Seizures")
                } footer: {
                    Text("The person whose seizures are recorded. More people can be added later.")
                        .foregroundStyle(Color.primary)
                }
                AuraFigureChoice(selection: $bodyFigure, identifier: "aura.setUp.figure")
            }
            .navigationTitle(mode == .add ? "Add a Person" : "The Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mode != .first { closeButton("Close") }
                nextButton(disabled: AuraPersonForm.oneLine(name).isEmpty) {
                    await savePerson() ? .recorder : nil
                }
            }
        }

        private var recorderPage: some View {
            Form {
                Section {
                    Picker("Who Records", selection: $recordedBy) {
                        Text("A Caregiver").tag("carer")
                        Text(verbatim: shownName).tag("self")
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("aura.setUp.recordedBy")
                } header: {
                    AuraSectionHeader("Who Records")
                } footer: {
                    Text(
                        "When \(shownName) records, the recording screen has one Stop."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    TextField("Name", text: $caregiverName, axis: .vertical)
                        .textContentType(.name)
                    TextField("Phone", text: $caregiverPhone, axis: .vertical)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    Toggle("Also the Emergency Contact", isOn: $caregiverIsContact.animation())
                } header: {
                    AuraSectionHeader("Caregiver")
                }
                if !caregiverIsContact {
                    Section {
                        TextField("Name", text: $contact, axis: .vertical)
                        TextField("Phone", text: $phone, axis: .vertical)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                    } header: {
                        AuraSectionHeader("Emergency Contact")
                    }
                }
            }
            .navigationTitle("Who Records")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                closeButton("Close")
                nextButton { await saveRecorder() ? .plan : nil }
            }
        }

        private var planPage: some View {
            Form {
                Section {
                    Stepper(
                        "Alert After \(alertMinutes) Minutes", value: $alertMinutes, in: 1...11)
                    Stepper("\(clusterCount) Seizures", value: $clusterCount, in: 2...20)
                    Stepper("Within \(clusterWindow) Minutes", value: $clusterWindow, in: 1...240)
                } header: {
                    AuraSectionHeader("Emergency Plan")
                } footer: {
                    Text(
                        "The alert counts from Start, aura included. A cluster is that many seizures within that time. The same plan for everyone on this device. Ask the person's doctor before changing it."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Button("Use the Usual Plan") {
                        alertMinutes = 5
                        clusterCount = 3
                        clusterWindow = 8
                    }
                    .accessibilityIdentifier("aura.setUp.usualPlan")
                } footer: {
                    Text("Alert after 5 minutes; a cluster is 3 seizures within 8 minutes.")
                        .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Emergency Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                closeButton("Close")
                nextButton { await savePlan() ? .modules : nil }
            }
        }

        /// The doctor's written instructions, the number and the contacts (N12.13). Each part is
        /// saved as it is typed; every part may be left empty and filled in later in Settings.
        private var doctorPlanPage: some View {
            Form {
                Section {
                    Text(
                        "What the doctor or epilepsy nurse said to do. It is shown on the emergency screen. Leave anything empty to add later in Settings."
                    )
                }
                AuraEmergencyPlanSections(model: model)
            }
            .navigationTitle("What the Doctor Said")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                closeButton("Close")
                nextButton { .permissions }
            }
        }

        private var modulesPage: some View {
            Form {
                Section {
                    Button {
                        addingMedicine = true
                    } label: {
                        AuraRowLabel(title: "Add a Medication", systemImage: "pills")
                    }
                    .accessibilityIdentifier("aura.setUp.addMedicine")
                    if !model.medications.isEmpty {
                        Text(
                            "^[\(model.medications.count) medication](inflect: true) on the list."
                        )
                    }
                } header: {
                    AuraSectionHeader("Medications")
                } footer: {
                    Text("Today's doses on Home, and reminders if you want them.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("Wellbeing", isOn: $wellbeing)
                        .accessibilityIdentifier("aura.setUp.wellbeing")
                    Toggle("EEG Diary", isOn: $eeg)
                        .accessibilityIdentifier("aura.setUp.eeg")
                } header: {
                    AuraSectionHeader("Also Use")
                } footer: {
                    Text(
                        "Wellbeing: a short daily check-in of how they feel, sleep and other factors. EEG Diary: a timeline of what happened during an EEG recording."
                    )
                    .foregroundStyle(Color.primary)
                }
                if wellbeing {
                    Section {
                        Toggle("Track Menstrual Cycle?", isOn: $menstrual)
                            .accessibilityIdentifier("aura.setUp.menstrual")
                    } footer: {
                        Text(
                            "For this person only: the check-in then asks Period Today and Premenstrual Symptoms. Anyone who has periods can turn it on. The app never asks for sex or gender. Change it later in Settings, Wellbeing."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle("What to Use")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                closeButton("Close")
                nextButton { await saveModules() ? .doctorPlan : nil }
            }
        }

        /// Every permission the app asks for (`AuraPermission`): the same page as Settings → Permissions.
        private var permissionsPage: some View {
            AuraPermissionsView(model: model)
                .navigationTitle("Permissions")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    closeButton("Close")
                    nextButton { .safety }
                }
        }

        private var safetyPage: some View {
            Form {
                Section {
                    Toggle("Remind Me to Back Up", isOn: $backupReminder.animation())
                    if backupReminder {
                        Picker("Every", selection: $backupDays) {
                            ForEach([7, 14, 30, 90], id: \.self) { days in
                                Text("^[\(days) day](inflect: true)").tag(days)
                            }
                        }
                    }
                } header: {
                    AuraSectionHeader("Backup")
                } footer: {
                    Text(
                        "A backup is one encrypted file to keep somewhere other than this iPhone. Make one any time in Settings."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("App Lock", isOn: $appLock)
                        .accessibilityIdentifier("aura.setUp.lock")
                } header: {
                    AuraSectionHeader("Privacy")
                } footer: {
                    Text(
                        "Opens with Face ID, Touch ID or the passcode. Never during a recording: starting one never needs it."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Backup and Lock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                closeButton("Close")
                nextButton { await saveSafety() ? .done : nil }
            }
        }

        private var donePage: some View {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text("All Set")
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(
                        "Tap Start Timer on Home when a seizure begins. Everything here can be changed in Settings, and Set Up Again runs these steps once more."
                    )
                    .multilineTextAlignment(.center)
                    Button {
                        finish()
                    } label: {
                        Text("Done").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.setUp.done")
                }
                .padding()
            }
            .navigationBarBackButtonHidden()
        }

        // MARK: Toolbar

        @ToolbarContentBuilder
        private func closeButton(_ title: LocalizedStringKey) -> some ToolbarContent {
            ToolbarItem(placement: .cancellationAction) {
                Button(title) { finish() }
                    .accessibilityIdentifier("aura.setUp.close")
            }
        }

        /// Next saves the page; the page says where to go, or nil when saving failed.
        @ToolbarContentBuilder
        private func nextButton(
            disabled: Bool = false, _ save: @escaping @MainActor () async -> Step?
        ) -> some ToolbarContent {
            ToolbarItem(placement: .confirmationAction) {
                Button("Next") {
                    Task {
                        if let next = await save() {
                            path.append(next)
                        } else {
                            failed = true
                        }
                    }
                }
                .disabled(disabled)
                .accessibilityIdentifier("aura.setUp.next")
            }
        }

        private func finish() {
            if model.usesDevicePreferences { AuraDevicePreferences.setUpDone = true }
            onFinish()
        }

        // MARK: Filling and saving

        private var shownName: String {
            let typed = AuraPersonForm.oneLine(name)
            return typed.isEmpty ? String(localized: "The Person") : typed
        }

        /// Every page starts with what is stored now; a new person starts empty.
        private func fill() async {
            defer { filled = true }
            let settings = model.settings
            alertMinutes = settings.plan.alertMinutes
            clusterCount = settings.plan.clusterMinCount
            clusterWindow = settings.plan.clusterWindowMinutes
            backupReminder = settings.bool("backupReminderEnabled")
            backupDays = settings.int("backupReminderIntervalDays")
            appLock = settings.bool("appLockEnabled")
            guard mode != .add, let person = model.patient else { return }
            personId = person.id
            name = person.name
            color = PatientColor.of(hex: person.color).hex
            bodyFigure = person.bodyFigure
            if let day = person.dateOfBirth,
                let ms = LocalDates.parseDate(day, zone: .current)
            {
                hasBirthDate = true
                birthDate = auraDate(ms)
            }
            contact = person.emergencyContact
            phone = person.emergencyPhone
            recordedBy = settings.string("recordedBy")
            caregiverName = settings.string("carerName")
            caregiverPhone = settings.string("carerPhone")
            caregiverIsContact = settings.bool("carerIsContact")
            wellbeing = settings.bool("wellbeingEnabled")
            menstrual = settings.bool("trackMenstrualCycle")
            eeg = settings.bool("eegEnabled")
        }

        /// The person's details; a new person is made once and recorded for from then on.
        private func savePerson() async -> Bool {
            let birthDay =
                hasBirthDate
                ? LocalDates.dateKey(
                    ms: Int64(birthDate.timeIntervalSince1970 * 1000), zone: .current) : nil
            if let personId, var person = model.patients.first(where: { $0.id == personId }) {
                person.name = AuraPersonForm.oneLine(name)
                person.dateOfBirth = birthDay
                if PatientColor.of(hex: person.color).hex != color { person.color = color }
                person.bodyFigure = bodyFigure
                return await model.updatePatient(person)
            }
            let new = Patient(
                name: AuraPersonForm.oneLine(name), dateOfBirth: birthDay, color: color,
                bodyFigure: bodyFigure)
            guard let id = await model.addPatient(new) else { return false }
            personId = id
            await model.switchPatient(to: id)
            // A new person starts with the usual settings of their own.
            recordedBy = model.settings.string("recordedBy")
            wellbeing = false
            menstrual = false
            eeg = false
            return model.patientId == id
        }

        private func saveRecorder() async -> Bool {
            var ok = await set("recordedBy", .string(recordedBy))
            ok = await set("carerName", .string(AuraPersonForm.oneLine(caregiverName))) && ok
            ok = await set("carerPhone", .string(AuraPersonForm.oneLine(caregiverPhone))) && ok
            ok = await set("carerIsContact", .bool(caregiverIsContact)) && ok
            if let personId, var person = model.patients.first(where: { $0.id == personId }) {
                let newContact = AuraPersonForm.oneLine(contact)
                let newPhone = AuraPersonForm.oneLine(phone)
                if person.emergencyContact != newContact || person.emergencyPhone != newPhone {
                    person.emergencyContact = newContact
                    person.emergencyPhone = newPhone
                    ok = await model.updatePatient(person) && ok
                }
            }
            return ok
        }

        private func savePlan() async -> Bool {
            var ok = await set("emergencyAlertMinutes", .int(alertMinutes))
            ok = await set("clusterMinCount", .int(clusterCount)) && ok
            ok = await set("clusterWindowMinutes", .int(clusterWindow)) && ok
            return ok
        }

        private func saveModules() async -> Bool {
            var ok = await set("wellbeingEnabled", .bool(wellbeing))
            ok = await set("trackMenstrualCycle", .bool(wellbeing && menstrual)) && ok
            ok = await set("eegEnabled", .bool(eeg)) && ok
            return ok
        }

        private func saveSafety() async -> Bool {
            var ok = await set("backupReminderEnabled", .bool(backupReminder))
            ok = await set("backupReminderIntervalDays", .int(backupDays)) && ok
            if appLock != model.settings.bool("appLockEnabled") {
                await model.setAppLock(enabled: appLock)
            }
            return ok
        }

        /// Writes a setting only when it changes, so stepping through writes nothing new.
        private func set(_ key: String, _ value: AuraJSON) async -> Bool {
            guard model.settings.values[key] != value else { return true }
            return await model.setSetting(key, value)
        }
    }
#endif
