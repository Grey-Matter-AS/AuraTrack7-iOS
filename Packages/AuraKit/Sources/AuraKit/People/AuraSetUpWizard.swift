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
            case who, person, plan, modules, doctorPlan, permissions, safety, done
        }

        @State private var path: [Step] = []
        @State private var personId: String?
        @State private var failed = false
        /// The new person is saved but their care is not set up yet.
        @State private var carePending = false
        @State private var careProblem: String?
        /// Skip for Now was chosen: All Set says care is still to set up.
        @State private var careSkipped = false
        @State private var addingMedicine = false
        /// Join a Care Circle from the welcome (N16c): the circle's people come with the sync.
        @State private var joining = false
        /// "Can [name] consent?" (care-circle.md rule 6), asked for a new person in a Care Circle:
        /// no default, it must be answered.
        @State private var canConsent: Bool?
        /// Who this device belongs to (D-35), asked at first launch, nothing chosen: the person
        /// with seizures themselves (their own device), or a Caregiver (a Caregiver device).
        @State private var forSelf: Bool?
        /// The Caregiver's own name, when this device is a Caregiver's.
        @State private var ownName = ""

        // The person.
        @State private var name = ""
        @State private var color = PatientColor.all[0].hex
        @State private var bodyFigure = Patient.figures[0]
        @State private var hasBirthDate = false
        @State private var birthDate = Date()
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
                    switch mode {
                    case .first: welcome
                    case .add, .change: personPage
                    }
                }
                .navigationDestination(for: Step.self) { step in
                    switch step {
                    case .who: whoPage
                    case .person: personPage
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
            .alert("This could not be saved. Nothing was changed. Try again.", isPresented: $failed)
            {
                Button("OK", role: .cancel) {}
            }
            .alert(
                "Care Is Not Set Up Yet",
                isPresented: Binding(
                    get: { careProblem != nil }, set: { if !$0 { careProblem = nil } })
            ) {
                Button("Try Again") {
                    careProblem = nil
                    Task { if await setUpPendingCare() { path.append(.plan) } }
                }
                Button("Skip for Now", role: .cancel) {
                    careProblem = nil
                    careSkipped = true
                    path.append(.plan)
                }
            } message: {
                Text(
                    "\(careProblem ?? "") Who cares for \(shownName) can be set up later on the Care Circle page."
                )
            }
            .sheet(isPresented: $addingMedicine) {
                NavigationStack { AuraMedicationForm(model: model, before: nil, showsCancel: true) }
            }
            .sheet(isPresented: $joining, onDismiss: joined) {
                if let careCircle = model.careCircle {
                    NavigationStack { AuraCareCircleJoinView(model: model, careCircle: careCircle) }
                }
            }
        }

        // MARK: Pages

        private var welcome: some View {
            ScrollView {
                VStack(spacing: 24) {
                    AuraWordmark()
                        .padding(.top, 32)
                    Text(
                        "Time seizures as they happen, keep a seizure diary and keep track of medications."
                    )
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    Label {
                        Text(
                            "Everything stays on this device, encrypted. Nothing is sent anywhere unless you choose to."
                        )
                    } icon: {
                        Image(systemName: "lock.shield").foregroundStyle(Color.accentColor)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(
                        "A few short questions set up the app. You can skip any of them and change your answers later in Settings."
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        path.append(.who)
                    } label: {
                        Text("Get Started").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!filled)
                    .accessibilityIdentifier("aura.setUp.start")
                    if model.careCircle?.isAlone ?? false {
                        Button {
                            joining = true
                        } label: {
                            Text("Join a Care Circle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.setUp.join")
                        Text(
                            "If another device already records seizures for the same people, join its Care Circle to see and add to their records here."
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .navigationTitle("Welcome")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { closeButton("Not Now") }
        }

        private var isPad: Bool { AuraCareCircleModel.platform == "ipad" }

        /// Who this device belongs to (D-35): the one question about devices at first launch. A
        /// shared iPad is always a Caregiver device. Changed later on the Care Circle page only.
        private var whoPage: some View {
            Form {
                Section {
                    Picker(
                        isPad ? "This iPad Belongs To" : "This iPhone Belongs To",
                        selection: $forSelf
                    ) {
                        if !isPad {
                            Text("Me: I Have Seizures").tag(Bool?.some(true))
                        }
                        Text("A Caregiver").tag(Bool?.some(false))
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("aura.setUp.forSelf")
                } header: {
                    AuraSectionHeader(isPad ? "This iPad Belongs To" : "This iPhone Belongs To")
                } footer: {
                    Text(
                        "A person's own device may read their Apple Health, and their paired Apple Watch measures heart rate while recording. A Caregiver's device records for the people they care for and never reads health data."
                    )
                    .foregroundStyle(Color.primary)
                }
                if forSelf == false {
                    Section {
                        TextField("Your Name", text: $ownName, axis: .vertical)
                            .textContentType(.name)
                            .accessibilityIdentifier("aura.setUp.ownName")
                    } header: {
                        AuraSectionHeader("Caregiver")
                    } footer: {
                        Text("Shown to the Care Circle, so others know who recorded.")
                            .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle("Set Up")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                nextButton(
                    disabled: forSelf == nil
                        || (forSelf == false && AuraPersonForm.oneLine(ownName).isEmpty)
                ) { .person }
            }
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
                            "Date", selection: $birthDate, in: ...Date(),
                            displayedComponents: .date)
                    }
                    AuraChoiceRow(
                        title: "Colour", selection: $color,
                        options: PatientColor.all.map { ($0.hex, $0.name) })
                } header: {
                    AuraSectionHeader(
                        forSelf == true
                            ? "About You"
                            : mode == .add ? "The New Person" : "Whose Seizures Are We Recording?")
                } footer: {
                    Text(
                        forSelf == true
                            ? "Your name tells people apart in the app. You can add more people later."
                            : "The person whose seizures you will record. You can add more people later."
                    )
                    .foregroundStyle(Color.primary)
                }
                AuraFigureChoice(selection: $bodyFigure, identifier: "aura.setUp.figure")
                if asksConsent {
                    Section {
                        Picker("\(shownName) Can Consent", selection: $canConsent) {
                            Text("Yes").tag(Bool?.some(true))
                            Text("No").tag(Bool?.some(false))
                        }
                        .pickerStyle(.inline)
                        .accessibilityIdentifier("aura.setUp.canConsent")
                    } header: {
                        AuraSectionHeader("Who Decides")
                    } footer: {
                        Text(
                            "Choose Yes if \(shownName) can decide who sees their records. Choose No for a child, or for an adult who cannot decide: their caregivers then decide for them. You can change this later on the Care Circle page."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle(mode == .add ? "Add a Person" : "The Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if mode != .first { closeButton("Close") }
                nextButton(
                    disabled: AuraPersonForm.oneLine(name).isEmpty
                        || (asksConsent && canConsent == nil)
                ) {
                    await savePerson() ? .plan : nil
                }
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
                        "The alert time counts from Start, including any aura. A cluster is that many seizures within that time. This plan applies to \(shownName) only. Change it only on their doctor's advice."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Button("Use the Standard Plan") {
                        alertMinutes = 5
                        clusterCount = 3
                        clusterWindow = 8
                    }
                    .accessibilityIdentifier("aura.setUp.usualPlan")
                } footer: {
                    Text("Alert after 5 minutes. A cluster is 3 seizures within 8 minutes.")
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

        /// The emergency plan (N12.13): the same sections as Settings, with their own help. Every
        /// part may be left empty and written later in Settings.
        private var doctorPlanPage: some View {
            Form {
                AuraEmergencyPlanSections(model: model)
            }
            // Not "Emergency Plan" twice in a row (2027-01-02).
            .navigationTitle("Written Plan")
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
                    Text("Shows today's doses on Home, with reminders if you want them.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("Wellbeing", isOn: $wellbeing)
                        .accessibilityIdentifier("aura.setUp.wellbeing")
                    Toggle("EEG Diary", isOn: $eeg)
                        .accessibilityIdentifier("aura.setUp.eeg")
                } header: {
                    AuraSectionHeader("Optional Features")
                } footer: {
                    Text(
                        "Wellbeing is a short daily check-in on mood, sleep and other factors. EEG Diary is a timeline of events during an EEG recording."
                    )
                    .foregroundStyle(Color.primary)
                }
                if wellbeing {
                    Section {
                        Toggle("Track Menstrual Cycle", isOn: $menstrual)
                            .accessibilityIdentifier("aura.setUp.menstrual")
                    } footer: {
                        Text(
                            "Applies to this person only. The daily check-in then also asks about periods and premenstrual symptoms. The app never asks for sex or gender. You can change this later in Settings > Wellbeing."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle("Features")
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
                        "A backup is a single encrypted file. Keep it somewhere other than this device. You can make one at any time in Settings."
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
                        "The app opens with Face ID, Touch ID or your passcode. Starting a recording never needs it."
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
                        "When a seizure starts, tap Start Timer on Home. You can change all of this in Settings, or go through these steps again with Set Up Again."
                    )
                    .multilineTextAlignment(.center)
                    if careSkipped || carePending {
                        Label(
                            "Who cares for \(shownName) is not set up yet. Set it up on the Care Circle page.",
                            systemImage: "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(Color.primary)
                        .accessibilityIdentifier("aura.setUp.careNotSetUp")
                    }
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
                    .keyboardShortcut(.cancelAction)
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
                        } else if careProblem == nil {
                            failed = true
                        }
                    }
                }
                .disabled(disabled)
                .accessibilityIdentifier("aura.setUp.next")
                .keyboardShortcut(.defaultAction)
            }
        }

        /// The wizard asks "Can [name] consent?" for a new person a Caregiver records for: at
        /// first launch on a Caregiver's device, and for a person added later. A person's own
        /// device at first launch: they decide for themselves.
        private var asksConsent: Bool {
            guard let careCircle = model.careCircle, careCircle.phase == .member else {
                return false
            }
            if let personId, careCircle.care(of: personId) != nil { return false }
            return mode == .add || (mode == .first && forSelf == false)
        }

        /// After Join: the people and their plans come from the Care Circle, so the wizard goes on
        /// with what is this device's own: permissions, backup and the app lock.
        private func joined() {
            guard model.careCircle?.phase == .member else { return }
            path.append(.permissions)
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
            // A shared iPad is always a Caregiver device.
            if isPad { forSelf = false }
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
                guard await model.updatePatient(person) else { return false }
                return await setUpPendingCare()
            }
            let new = Patient(
                name: AuraPersonForm.oneLine(name), dateOfBirth: birthDay, color: color,
                bodyFigure: bodyFigure)
            guard let id = await model.addPatient(new) else { return false }
            personId = id
            await model.switchPatient(to: id)
            carePending = true
            // A new person starts with the usual settings of their own, the usual plan included.
            alertMinutes = model.plan.alertMinutes
            clusterCount = model.plan.clusterMinCount
            clusterWindow = model.plan.clusterWindowMinutes
            wellbeing = false
            menstrual = false
            eeg = false
            guard model.patientId == id else { return false }
            return await setUpPendingCare()
        }

        /// Care for the new person. When it fails (the passcode cancelled, say) the page says so and
        /// offers Try Again or Skip for Now; the wizard never ends on "All Set" as if care were set
        /// up (2027-01-02).
        private func setUpPendingCare() async -> Bool {
            guard carePending, let personId else { return true }
            if let problem = await setUpCare(for: personId) {
                careProblem = problem
                if model.usesDevicePreferences {
                    let name = AuraPersonForm.oneLine(ownName)
                    AuraDevicePreferences.setCareDraft(
                        for: personId, canConsent: canConsent, ownName: name)
                    // Kept for Home's Finish Setting Up Care, first launch only.
                    if mode == .first {
                        model.pendingCare = .init(
                            patient: personId, forSelf: forSelf, ownName: name,
                            canConsent: canConsent)
                    }
                }
                return false
            }
            if model.usesDevicePreferences {
                AuraDevicePreferences.clearCareDraft(for: personId)
                model.pendingCare = nil
            }
            carePending = false
            careSkipped = false
            return true
        }

        /// A new person: Belongs To and care are set up at once (D-35, rule 6). At first launch
        /// this device becomes the person's own, or a Caregiver's, linked to them. A person added
        /// later is linked to this device's people as caregivers (the first state must be signed
        /// by a listed caregiver, rule 14); with no one on this device yet, it waits for the Care
        /// Circle page, and Home's notice says so.
        /// Returns the first problem, or nil.
        private func setUpCare(for id: String) async -> String? {
            guard let careCircle = model.careCircle else { return nil }
            return await careCircle.setUpFromWizard(
                patient: id, firstLaunch: mode == .first, forSelf: forSelf,
                ownName: AuraPersonForm.oneLine(ownName), canConsent: canConsent)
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
            // Always kept on this device too: before set-up is done, nothing stored means off.
            let changed = appLock != model.settings.bool("appLockEnabled")
            await model.setAppLock(enabled: changed ? appLock : nil)
            return ok
        }

        /// Writes a setting only when it changes, so stepping through writes nothing new.
        private func set(_ key: String, _ value: AuraJSON) async -> Bool {
            guard model.settings.values[key] != value else { return true }
            return await model.setSetting(key, value)
        }
    }
#endif
