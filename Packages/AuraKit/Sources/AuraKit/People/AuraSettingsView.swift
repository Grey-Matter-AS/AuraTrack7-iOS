// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI

    /// More → Settings (F-602 to F-607), laid out as the Settings app: a short list of areas with
    /// their icons and current values, each opening its own page. Every value is a setting
    /// record (docs/spec/rules.md#settings); a device setting is this device's only.
    struct AuraSettingsView: View {
        @Bindable var model: AuraAppModel
        @Environment(\.openURL) private var openURL
        @State private var askSetUp = false

        var body: some View {
            List {
                Section {
                    NavigationLink {
                        AuraPeopleView(model: model)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle.fill")
                                .font(.largeTitle)
                                .foregroundStyle(
                                    PatientColor.of(hex: model.patient?.color ?? "").color
                                )
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: auraDisplayName(model.patient)).font(.headline)
                                Text(
                                    model.patients.count > 1
                                        ? "People: \(model.patients.count)" : "People")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    }
                    .accessibilityIdentifier("aura.settings.people")
                }
                Section {
                    page(
                        "Appearance", "circle.lefthalf.filled", .blue, value: themeName,
                        id: "appearance"
                    ) {
                        AuraAppearanceSettings(model: model)
                    }
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        AuraSettingsRow(
                            title: "Language", systemImage: "globe", tint: .blue,
                            value: Self.languageName, opensElsewhere: true)
                    }
                    .accessibilityIdentifier("aura.settings.language")
                }
                Section {
                    page("Recording", "record.circle", .red, value: recordingName, id: "recording")
                    {
                        AuraRecordingSettings(model: model)
                    }
                    page("Emergency Plan", "cross.case", .red, value: planSummary, id: "plan") {
                        AuraPlanSettings(model: model)
                    }
                    page("Medications", "pills", .orange, id: "medications") {
                        AuraMedicationSettings(model: model)
                    }
                    page(
                        "Wellbeing", "heart.text.square", .pink, value: onOff(model.wellbeingOn),
                        id: "wellbeing"
                    ) {
                        AuraWellbeingSettings(model: model)
                    }
                    page(
                        "EEG Diary", "waveform.path.ecg", .purple, value: onOff(model.eegOn),
                        id: "eeg"
                    ) {
                        AuraEegSettings(model: model)
                    }
                    page("History and Widgets", "chart.bar.xaxis", .teal, id: "history") {
                        AuraHistorySettings(model: model)
                    }
                }
                Section {
                    page("Care Team and Reports", "stethoscope", .blue, id: "clinician") {
                        AuraClinicianSettings(model: model)
                    }
                    page("Seizure Profiles", "square.stack", .indigo, id: "profiles") {
                        AuraProfilesView(model: model)
                    }
                    page("Saved Symptom Sets", "list.bullet.rectangle", .indigo, id: "sets") {
                        AuraSymptomSetsView(model: model)
                    }
                }
                Section {
                    if let household = model.household {
                        page(
                            "Care Circle", "house", .green, value: householdValue(household),
                            id: "household"
                        ) {
                            AuraHouseholdView(model: model, household: household)
                        }
                    }
                    page("Backup", "externaldrive", .gray, value: backupValue, id: "backup") {
                        AuraBackupSettings(model: model)
                    }
                    page(
                        "App Lock", "lock", .gray,
                        value: onOff(model.settings.bool("appLockEnabled")), id: "lock"
                    ) {
                        AuraLockSettings(model: model)
                    }
                    page("Permissions", "hand.raised", .blue, id: "permissions") {
                        AuraPermissionsView(model: model)
                    }
                }
                // The set-up wizard again (12.9): this person's set-up, or a new person.
                Section {
                    Button {
                        askSetUp = true
                    } label: {
                        AuraSettingsRow(
                            title: "Set Up Again", systemImage: "wand.and.stars", tint: .purple)
                    }
                    .disabled(model.isRecording)
                    .accessibilityIdentifier("aura.settings.setUp")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Set Up Again", isPresented: $askSetUp, titleVisibility: .visible) {
                Button("Change \(auraRecorderName(model.patient))'s Set-Up") {
                    model.setUp = .change
                }
                .accessibilityIdentifier("aura.settings.setUpChange")
                Button("Add a New Person") { model.setUp = .add }
                    .accessibilityIdentifier("aura.settings.setUpAdd")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "Changing the set-up changes details and settings only. Seizures, medications and other records stay as they are."
                )
            }
        }

        private func page<Destination: View>(
            _ title: LocalizedStringKey, _ image: String, _ tint: Color, value: String? = nil,
            id: String, @ViewBuilder destination: @escaping () -> Destination
        ) -> some View {
            NavigationLink(destination: destination) {
                AuraSettingsRow(title: title, systemImage: image, tint: tint, value: value)
            }
            .accessibilityIdentifier("aura.settings.\(id)")
        }

        private func onOff(_ on: Bool) -> String {
            on ? String(localized: "On") : String(localized: "Off")
        }

        private var themeName: String {
            switch model.settings.string("theme") {
            case "light": String(localized: "Light")
            case "dark": String(localized: "Dark")
            default: String(localized: "Automatic")
            }
        }

        private var recordingName: String {
            model.simpleRecording(for: model.patientId)
                ? String(localized: "Simple") : String(localized: "Advanced")
        }

        private var planSummary: String {
            String(localized: "\(model.plan.alertMinutes) min")
        }

        private var backupValue: String? {
            let last = model.settings.int("lastBackupAt")
            guard last > 0 else { return String(localized: "Never") }
            return Date(timeIntervalSince1970: Double(last) / 1000).formatted(
                date: .abbreviated, time: .omitted)
        }

        private func householdValue(_ household: AuraHouseholdModel) -> String? {
            switch household.phase {
            case .member:
                let count = household.devices.filter { !$0.removed }.count
                return String(localized: "\(count) devices")
            case .removed: return String(localized: "Removed")
            case .none, .loading: return String(localized: "Off")
            }
        }

        /// The app's language, in itself (as the Settings app names it).
        static var languageName: String {
            let code = Bundle.main.preferredLocalizations.first ?? "en"
            return Locale(identifier: code).localizedString(forLanguageCode: code)?.capitalized
                ?? code
        }
    }

    /// A row of the Settings list: a coloured icon tile, the title, the current value.
    struct AuraSettingsRow: View {
        let title: LocalizedStringKey
        let systemImage: String
        let tint: Color
        var value: String?
        var opensElsewhere = false

        var body: some View {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(tint, in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)
                Text(title).foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                if let value {
                    Text(verbatim: value).foregroundStyle(Color.primary).lineLimit(1)
                }
                if opensElsewhere {
                    Image(systemName: "arrow.up.forward.app")
                        .foregroundStyle(Color.primary)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }

    /// A Settings page: its own list, an inline title.
    private struct AuraSettingsPage<Content: View>: View {
        let title: LocalizedStringKey
        @ViewBuilder let content: Content

        var body: some View {
            List { content }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    /// Bindings to settings, shared by the pages.
    @MainActor private func boolSetting(_ model: AuraAppModel, _ key: String) -> Binding<Bool> {
        Binding(get: { model.settings.bool(key) }, set: { model.set(key, .bool($0)) })
    }

    @MainActor private func stringSetting(_ model: AuraAppModel, _ key: String) -> Binding<String> {
        Binding(get: { model.settings.string(key) }, set: { model.set(key, .string($0)) })
    }

    struct AuraAppearanceSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "Appearance") {
                Section {
                    Picker("Appearance", selection: stringSetting(model, "theme")) {
                        Text("Automatic").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("aura.settings.theme")
                } footer: {
                    Text(
                        "Automatic follows the iPhone. Text size follows Display & Brightness → Text Size."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }
    }

    struct AuraRecordingSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "Recording") {
                Section {
                    Picker("Recording Screen", selection: stringSetting(model, "recordingMode")) {
                        Text("Automatic").tag("automatic")
                        Text("Simple").tag("simple")
                        Text("Advanced").tag("advanced")
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("aura.settings.recordingMode")
                } header: {
                    AuraSectionHeader("Recording Screen")
                } footer: {
                    Text(
                        "Simple has one Stop. Advanced has a button for each phase, better suited to caregivers. Automatic is Simple when the person recorded for uses this device and can consent. For this device only."
                    )
                    .foregroundStyle(Color.primary)
                }
                if !(model.household?.sharesInHousehold ?? false) {
                    Section {
                        Picker(
                            "Who Uses This Device", selection: stringSetting(model, "selfPatient")
                        ) {
                            ForEach(model.patients) { person in
                                Text(verbatim: auraRecorderName(person)).tag(person.id)
                            }
                            Text("A Caregiver").tag("")
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        .accessibilityIdentifier("aura.settings.selfPatient")
                    } header: {
                        AuraSectionHeader("Who Uses This Device")
                    } footer: {
                        Text(
                            "A seizure recorded here by the person themselves is marked as recorded by them; otherwise by a caregiver. In a Care Circle, this comes from Who Uses This Device."
                        )
                        .foregroundStyle(Color.primary)
                    }
                }
                Section {
                    NavigationLink {
                        AuraQuickNotesView(model: model)
                    } label: {
                        AuraTimeRowLabel(
                            title: "Quick-Note Labels", value: "\(model.quickNoteLabels.count)")
                    }
                    .accessibilityIdentifier("aura.settings.quickNotes")
                    Toggle("Haptics", isOn: boolSetting(model, "recordingHaptics"))
                } footer: {
                    Text("A short vibration with each tap on the recording screen.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("Video While Locked", isOn: boolSetting(model, "lockedVideo"))
                        .accessibilityIdentifier("aura.settings.lockedVideo")
                } header: {
                    AuraSectionHeader("Video")
                } footer: {
                    Text(
                        "Shows Video on a recording started from the Lock Screen. Videos stay on this iPhone and are never in a backup."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }
    }

    struct AuraPlanSettings: View {
        let model: AuraAppModel
        @State private var confirmReset = false

        var body: some View {
            AuraSettingsPage(title: "Emergency Plan") {
                Section {
                    Stepper(
                        "Alert After \(model.plan.alertMinutes) Minutes",
                        value: binding("emergencyAlertMinutes", model.plan.alertMinutes), in: 1...11
                    )
                    .accessibilityIdentifier("aura.settings.alertMinutes")
                } header: {
                    AuraSectionHeader("Alert")
                } footer: {
                    Text("Counted from Start, aura included.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    Stepper(
                        "\(model.plan.clusterMinCount) Seizures",
                        value: binding("clusterMinCount", model.plan.clusterMinCount), in: 2...20
                    )
                    .accessibilityIdentifier("aura.settings.clusterCount")
                    Stepper(
                        "Within \(model.plan.clusterWindowMinutes) Minutes",
                        value: binding("clusterWindowMinutes", model.plan.clusterWindowMinutes),
                        in: 1...240
                    )
                    .accessibilityIdentifier("aura.settings.clusterWindow")
                } header: {
                    AuraSectionHeader("Cluster")
                }
                Section {
                    // A row label in the text colour: the tint on a row fails contrast in dark.
                    Button {
                        confirmReset = true
                    } label: {
                        AuraRowLabel(
                            title: "Use the Usual Plan", systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("aura.settings.resetPlan")
                } footer: {
                    Text(
                        "This plan is \(auraDisplayName(model.patient))'s own, the same on every device that holds \(auraDisplayName(model.patient))'s records. Ask their doctor before changing it."
                    )
                    .foregroundStyle(Color.primary)
                }
                AuraEmergencyPlanSections(model: model)
            }
            .confirmationDialog(
                "Use the usual plan?", isPresented: $confirmReset, titleVisibility: .visible
            ) {
                Button("Use the Usual Plan") { Task { await model.resetPlan() } }
                    .accessibilityIdentifier("aura.settings.resetPlanConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Alert after 5 minutes; a cluster is 3 seizures within 8 minutes.")
            }
        }

        private func binding(_ key: String, _ shown: Int) -> Binding<Int> {
            Binding(get: { shown }, set: { model.set(key, .int($0)) })
        }
    }

    struct AuraMedicationSettings: View {
        @Bindable var model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "Medications") {
                Section {
                    Toggle("Dose Reminders on This iPhone", isOn: $model.doseReminders)
                        .accessibilityIdentifier("aura.settings.doseReminders")
                    if model.doseReminders {
                        Picker("Remind With", selection: $model.reminderStyle) {
                            Text("A Notification").tag(AuraReminderStyle.notification)
                            Text("An Alarm").tag(AuraReminderStyle.alarm)
                        }
                        .accessibilityIdentifier("aura.settings.reminderStyle")
                        if model.permissions.notificationsAllowed != true {
                            Button("Allow Notifications") {
                                Task { await model.requestNotifications() }
                            }
                        }
                        if model.reminderStyle == .alarm
                            && AuraDoseReminderScheduler.alarmsAllowed() != true
                        {
                            Button("Allow Alarms") {
                                Task {
                                    await AuraDoseReminderScheduler.requestAlarms()
                                    await model.rescheduleReminders()
                                }
                            }
                        }
                    }
                } header: {
                    AuraSectionHeader("Reminders")
                } footer: {
                    Text(
                        "For the medications set to Remind at Dose Times. No medication is named. An alarm rings even when the iPhone is silent or in a Focus."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    let days = model.settings.int("supplyReminderDays")
                    Stepper(
                        days == 0 ? "Running Low: Off" : "Running Low at \(days) Days Left",
                        value: Binding(
                            get: { model.settings.int("supplyReminderDays") },
                            set: { value in
                                Task {
                                    if value > 0 { await model.requestNotifications() }
                                    await model.setSetting("supplyReminderDays", .int(value))
                                    await model.rescheduleSupplyReminder()
                                }
                            }), in: 0...60
                    )
                    .accessibilityIdentifier("aura.settings.supplyReminderDays")
                } header: {
                    AuraSectionHeader("Supply")
                } footer: {
                    Text(
                        "For \(auraDisplayName(model.patient)). Home and the medication say when it is running low, and a notification comes that morning. No medication is named in the notification."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("Assume Doses Taken", isOn: $model.assumeDosesTaken)
                        .accessibilityIdentifier("aura.settings.assume")
                } footer: {
                    Text(
                        "A dose not marked within 90 minutes counts as taken, not missed, from today on."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }
    }

    struct AuraWellbeingSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "Wellbeing") {
                Section {
                    Toggle("Wellbeing Check-Ins", isOn: boolSetting(model, "wellbeingEnabled"))
                        .accessibilityIdentifier("aura.settings.wellbeingOn")
                } footer: {
                    Text(
                        "For \(auraDisplayName(model.patient)). A card on Home and a place in More."
                    )
                    .foregroundStyle(Color.primary)
                }
                if model.wellbeingOn {
                    Section {
                        Toggle(
                            "Daily Reminder",
                            isOn: Binding(
                                get: { model.settings.bool("wellbeingDailyReminderEnabled") },
                                set: { on in
                                    Task {
                                        if on { await model.requestNotifications() }
                                        await model.setSetting(
                                            "wellbeingDailyReminderEnabled", .bool(on))
                                        await model.rescheduleWellbeingReminders()
                                    }
                                }))
                        if model.settings.bool("wellbeingDailyReminderEnabled") {
                            DatePicker(
                                "Time", selection: reminderTime, displayedComponents: .hourAndMinute
                            )
                        }
                    } footer: {
                        Text("Only on days without a check-in.")
                            .foregroundStyle(Color.primary)
                    }
                    Section {
                        Toggle(
                            "Track Menstrual Cycle",
                            isOn: boolSetting(model, "trackMenstrualCycle")
                        )
                        .accessibilityIdentifier("aura.settings.menstrual")
                    } footer: {
                        Text(
                            "Asks Period Today and Premenstrual Symptoms in \(auraDisplayName(model.patient))'s check-ins. Nobody else is asked. The app never asks for sex or gender."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    Section {
                        Toggle(
                            "Read From Apple Health",
                            isOn: Binding(
                                get: { model.readsHealthForThisPerson },
                                set: { on in
                                    Task {
                                        if on { await AuraHealthReader.request() }
                                        await model.setSetting(
                                            "healthPersonId",
                                            .string(on ? model.patientId : ""))
                                    }
                                })
                        )
                        .disabled(!AuraHealthReader.isAvailable)
                        .accessibilityIdentifier("aura.settings.health")
                    } footer: {
                        Text(
                            "Only when this iPhone's Health data is \(auraDisplayName(model.patient))'s own. Fills in the check-in from State of Mind and, when tracked, Cycle Tracking. Read only: nothing is written to Health. Change it at any time before saving."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    Section {
                        NavigationLink("Factors") { AuraFactorsView(model: model) }
                    }
                }
            }
        }

        private var reminderTime: Binding<Date> {
            Binding(
                get: {
                    let minutes =
                        LocalTime.minutes(model.settings.string("wellbeingReminderTime")) ?? 1200
                    return Calendar.current.date(
                        bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date())
                        ?? Date()
                },
                set: { date in
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                    let text = String(format: "%02d:%02d", parts.hour ?? 20, parts.minute ?? 0)
                    Task {
                        await model.setSetting("wellbeingReminderTime", .string(text))
                        await model.rescheduleWellbeingReminders()
                    }
                })
        }
    }

    struct AuraEegSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "EEG Diary") {
                Section {
                    Toggle("EEG Diary", isOn: boolSetting(model, "eegEnabled"))
                        .accessibilityIdentifier("aura.settings.eegOn")
                } footer: {
                    Text(
                        "For \(auraDisplayName(model.patient)). A card on Home and a place in More."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }
    }

    struct AuraHistorySettings: View {
        @Bindable var model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "History and Widgets") {
                Section {
                    Stepper(
                        "\(model.pageSize) Seizures per Page", value: $model.pageSize,
                        in: History.pageSizes, step: 5
                    )
                    .accessibilityIdentifier("aura.settings.pageSize")
                }
                Section {
                    Toggle("Show the Last Entry in Widgets", isOn: $model.showInWidgets)
                        .accessibilityIdentifier("aura.settings.widgets")
                } footer: {
                    Text(
                        "Only how long ago, when, and how long it lasted. Hidden while the iPhone is locked."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
        }
    }

    struct AuraClinicianSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "Care Team and Reports") {
                Section {
                    AuraSettingTextField(model: model, key: "neurologistName", title: "Doctor")
                    AuraSettingTextField(
                        model: model, key: "neurologistInstitution", title: "Hospital or Clinic")
                    AuraSettingTextField(model: model, key: "neurologistContact", title: "Contact")
                } header: {
                    AuraSectionHeader("Doctor")
                }
                Section {
                    Toggle("Date of Birth", isOn: boolSetting(model, "reportIncludeDateOfBirth"))
                    AuraSettingTextField(
                        model: model, key: "reportNotes", title: "Notes", long: true)
                } header: {
                    AuraSectionHeader("Reports")
                }
            }
        }
    }

    struct AuraBackupSettings: View {
        let model: AuraAppModel
        @State private var makingBackup = false
        @State private var restoring = false
        @State private var importing = false

        var body: some View {
            AuraSettingsPage(title: "Backup") {
                Section {
                    Button("Make a Backup") { makingBackup = true }
                        .accessibilityIdentifier("aura.settings.backup")
                    LabeledContent("Last Backup") {
                        Text(lastBackup).foregroundStyle(Color.primary)
                    }
                } footer: {
                    Text("One encrypted file with every person and record on this iPhone.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle("Remind Me", isOn: boolSetting(model, "backupReminderEnabled"))
                    if model.settings.bool("backupReminderEnabled") {
                        Stepper(
                            "Every \(model.settings.int("backupReminderIntervalDays")) Days",
                            value: Binding(
                                get: { model.settings.int("backupReminderIntervalDays") },
                                set: { model.set("backupReminderIntervalDays", .int($0)) }),
                            in: 1...365)
                    }
                } header: {
                    AuraSectionHeader("Reminder")
                }
                Section {
                    NavigationLink {
                        AuraAutoBackupView(model: model)
                    } label: {
                        LabeledContent("Automatic Backup") {
                            Text(
                                model.settings.bool("autoBackupEnabled")
                                    ? String(localized: "On") : String(localized: "Off")
                            )
                            .foregroundStyle(Color.primary)
                        }
                    }
                    .accessibilityIdentifier("aura.settings.autoBackup")
                }
                Section {
                    Button("Restore a Backup") { restoring = true }
                        .disabled(model.isRecording)
                        .accessibilityIdentifier("aura.settings.restore")
                    Button("Import a CSV File") { importing = true }
                        .disabled(model.isRecording)
                        .accessibilityIdentifier("aura.settings.import")
                } footer: {
                    Text(
                        "A restore adds the backup's records to this iPhone; to move to a new iPhone, restore there. Nothing here is deleted."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    NavigationLink {
                        AuraClearAllView(model: model)
                    } label: {
                        Text("Clear All Data")
                    }
                    .accessibilityIdentifier("aura.settings.clearAll")
                }
            }
            .sheet(isPresented: $restoring) {
                NavigationStack { AuraRestoreView(model: model) }
            }
            .sheet(isPresented: $importing) {
                NavigationStack { AuraImportView(model: model) }
            }
            .sheet(isPresented: $makingBackup) {
                NavigationStack { AuraBackupView(model: model) }
            }
        }

        private var lastBackup: String {
            let last = model.settings.int("lastBackupAt")
            guard last > 0 else { return String(localized: "Never") }
            return Date(timeIntervalSince1970: Double(last) / 1000).formatted(
                date: .abbreviated, time: .shortened)
        }
    }

    struct AuraLockSettings: View {
        let model: AuraAppModel

        var body: some View {
            AuraSettingsPage(title: "App Lock") {
                Section {
                    Toggle(
                        "Lock with Face ID or Passcode",
                        isOn: Binding(
                            get: { model.settings.bool("appLockEnabled") },
                            set: { on in Task { await model.setAppLock(enabled: on) } })
                    )
                    .accessibilityIdentifier("aura.settings.lock")
                } footer: {
                    Text("Never during a recording. Starting a recording never needs it.")
                        .foregroundStyle(Color.primary)
                }
                if model.settings.bool("appLockEnabled") {
                    Section {
                        Picker(
                            "Require",
                            selection: Binding(
                                get: { model.settings.int("autoLockSeconds") },
                                set: { seconds in Task { await model.setAppLock(seconds: seconds) }
                                })
                        ) {
                            ForEach(AppLockTimeout.allCases, id: \.rawValue) { timeout in
                                Text(Self.name(timeout)).tag(timeout.rawValue)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        AuraSectionHeader("Require After")
                    }
                }
            }
        }

        static func name(_ timeout: AppLockTimeout) -> String {
            switch timeout {
            case .immediately: String(localized: "Immediately")
            case .oneMinute: String(localized: "After 1 Minute")
            case .fiveMinutes: String(localized: "After 5 Minutes")
            case .fifteenMinutes: String(localized: "After 15 Minutes")
            case .oneHour: String(localized: "After 1 Hour")
            }
        }
    }

    /// A text setting: typed freely, saved when the field is left or the screen closes, so one
    /// edit is one change, not one per letter.
    struct AuraSettingTextField: View {
        let model: AuraAppModel
        let key: String
        let title: LocalizedStringKey
        var phone = false
        var long = false
        @State private var text = ""
        @State private var loaded = false
        @FocusState private var focused: Bool

        var body: some View {
            Group {
                if long {
                    TextField(title, text: $text, axis: .vertical).lineLimit(2...6)
                } else {
                    TextField(title, text: $text)
                        .keyboardType(phone ? .phonePad : .default)
                }
            }
            .focused($focused)
            .onSubmit(save)
            .onChange(of: focused) { _, now in if !now { save() } }
            .onAppear {
                if !loaded {
                    text = model.settings.string(key)
                    loaded = true
                }
            }
            .onDisappear(perform: save)
            // A value set elsewhere (General First Aid) shows when not being typed in.
            .onChange(of: model.settings.string(key)) { _, now in
                if !focused { text = now }
            }
            .accessibilityIdentifier("aura.settings.\(key)")
        }

        private func save() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed != model.settings.string(key) else { return }
            model.set(key, .string(trimmed))
        }
    }

    /// The quick-note labels of the recording screen (F-602): up to 8, the person's own words,
    /// 24 characters each. With none, the usual four show.
    struct AuraQuickNotesView: View {
        let model: AuraAppModel
        @State private var labels: [String] = []
        @State private var newLabel = ""

        var body: some View {
            List {
                Section {
                    ForEach(labels, id: \.self) { label in
                        Text(verbatim: label)
                    }
                    .onDelete { offsets in
                        labels.remove(atOffsets: offsets)
                        save()
                    }
                    .onMove { from, to in
                        labels.move(fromOffsets: from, toOffset: to)
                        save()
                    }
                } footer: {
                    Text(
                        labels.isEmpty
                            ? "None of your own yet: the recording screen shows Fell, Cried Out, Eyes Open and Stiffened."
                            : "Shown on the recording screen in this order. At most 8."
                    )
                    .foregroundStyle(Color.primary)
                }
                if labels.count < 8 {
                    Section {
                        TextField("New Label", text: $newLabel)
                            .onSubmit(add)
                            .accessibilityIdentifier("aura.quickNotes.new")
                        Button("Add", action: add)
                            .disabled(!canAdd)
                            .accessibilityIdentifier("aura.quickNotes.add")
                    } footer: {
                        Text("Up to 24 characters.")
                            .foregroundStyle(Color.primary)
                    }
                }
            }
            .navigationTitle("Quick-Note Labels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { EditButton() }
            .onAppear { labels = model.settings.strings("quickNoteLabels") }
        }

        private var trimmed: String { newLabel.trimmingCharacters(in: .whitespaces) }

        private var canAdd: Bool {
            (1...24).contains(trimmed.count) && !labels.contains(trimmed) && labels.count < 8
        }

        private func add() {
            guard canAdd else { return }
            labels.append(trimmed)
            newLabel = ""
            save()
        }

        private func save() {
            model.set("quickNoteLabels", .array(labels.map(AuraJSON.string)))
        }
    }

    /// Make a backup (F-603): a passphrase twice, then the file to share or save in Files.
    struct AuraBackupView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var passphrase = ""
        @State private var again = ""
        @State private var file: URL?
        @State private var working = false
        @State private var failed = false

        private let minimum = 8

        var body: some View {
            Form {
                if let file {
                    Section {
                        Label("Backup file made", systemImage: "checkmark.circle")
                        ShareLink(item: file) {
                            AuraRowLabel(
                                title: "Share or Save to Files", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("aura.backup.share")
                    } footer: {
                        Text(
                            "Keep it somewhere other than this phone. Without the passphrase nobody can open it, not even us."
                        )
                        .foregroundStyle(Color.primary)
                    }
                } else {
                    Section {
                        SecureField("Passphrase", text: $passphrase)
                            .textContentType(.newPassword)
                            .accessibilityIdentifier("aura.backup.passphrase")
                        SecureField("Passphrase Again", text: $again)
                            .textContentType(.newPassword)
                            .accessibilityIdentifier("aura.backup.again")
                    } footer: {
                        Text(
                            problem
                                ?? "At least \(minimum) characters. Keep it safe: without it nobody can open the file, not even us."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    Section {
                        Button("Make the Backup File") { Task { await make() } }
                            .disabled(problem != nil || working)
                            .accessibilityIdentifier("aura.backup.make")
                    }
                }
            }
            .navigationTitle("Make a Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("The backup could not be made. Nothing was changed.", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            }
        }

        private var problem: String? {
            if passphrase.count < minimum {
                return String(localized: "At least \(minimum) characters.")
            }
            if passphrase != again {
                return String(localized: "The two passphrases are not the same.")
            }
            return nil
        }

        private func make() async {
            working = true
            defer { working = false }
            do {
                file = try await model.makeBackup(passphrase: passphrase)
                passphrase = ""
                again = ""
                await model.backupSaved()
                AccessibilityNotification.Announcement(String(localized: "Backup file made")).post()
            } catch {
                failed = true
            }
        }
    }
#endif
