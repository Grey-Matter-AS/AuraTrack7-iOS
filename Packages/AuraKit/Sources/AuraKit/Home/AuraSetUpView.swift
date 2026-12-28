// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import AuraStore
    import SwiftUI

    /// Set-up status: every permission the alert relies on, and what happens without it. The alert,
    /// the warning and the 12-minute stop always work inside the app (D-20); these only decide
    /// whether they also sound when the app is closed.
    struct AuraSetUpView: View {
        @Bindable var model: AuraAppModel
        @Environment(\.openURL) private var openURL

        var body: some View {
            List {
                Section {
                    row(
                        "Notifications", state: model.permissions.notificationsAllowed,
                        missing: "Without them the alert only shows while the app is open.")
                    row(
                        "Time Sensitive", state: model.permissions.timeSensitiveAllowed,
                        missing: "Without it the alert may be held back by Focus modes.")
                    row(
                        "Critical Alerts", state: model.permissions.criticalAlertsAllowed,
                        missing:
                            "Optional. They sound even when the phone is silent, if Apple allows them."
                    )
                    row(
                        "Start From the Lock Screen", state: model.lockedStartReady,
                        missing:
                            "Without it, open the app to start. Add the Start Timer control to Control Center or the Lock Screen yourself."
                    )
                } footer: {
                    Text(
                        "The timer, the warning and the 12-minute stop work inside the app whatever is switched on here."
                    )
                }
                Section {
                    NavigationLink("Seizure Profiles") { AuraProfilesView(model: model) }
                        .accessibilityIdentifier("aura.setup.profiles")
                    NavigationLink("Saved Symptom Sets") { AuraSymptomSetsView(model: model) }
                        .accessibilityIdentifier("aura.setup.sets")
                } header: {
                    Text("Seizure Details")
                } footer: {
                    Text(
                        "Profiles and sets are made in the seizure editor. They move to Settings later."
                    )
                }
                Section {
                    Stepper(
                        "Seizures per History Page: \(model.pageSize)", value: $model.pageSize,
                        in: History.pageSizes, step: 5
                    )
                    .accessibilityIdentifier("aura.setup.pageSize")
                    Toggle("Show the Last Entry in Widgets", isOn: $model.showInWidgets)
                        .accessibilityIdentifier("aura.setup.widgets")
                } header: {
                    Text("History and Widgets")
                } footer: {
                    Text(
                        "With this on, the Last Entry widget shows how long ago the last seizure was, when, and how long it lasted: nothing else. The system hides it while the phone is locked. Off unless you turn it on."
                    )
                }
                Section {
                    Toggle("Assume Doses Taken", isOn: $model.assumeDosesTaken)
                        .accessibilityIdentifier("aura.setup.assume")
                    Toggle("Dose Reminders", isOn: $model.doseReminders)
                        .accessibilityIdentifier("aura.setup.doseReminders")
                    if model.doseReminders {
                        Picker("Remind With", selection: $model.reminderStyle) {
                            Text("A Notification").tag(AuraReminderStyle.notification)
                            Text("An Alarm").tag(AuraReminderStyle.alarm)
                        }
                        .accessibilityIdentifier("aura.setup.reminderStyle")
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
                    Text("Medications")
                } footer: {
                    Text(
                        "Assume Doses Taken: a dose not marked within 90 minutes counts as taken, not missed, from today on. Dose Reminders: for medicines with reminders on, naming no medicine. An alarm rings even when the phone is silent or in a Focus; the reminder stays in Notification Center for Taken."
                    )
                }
                Section {
                    Toggle(
                        "Sound Alarms",
                        isOn: Binding(
                            get: { model.alarmsOn },
                            set: { on in Task { await model.setAlarms(on) } }))
                } footer: {
                    Text(
                        "An alarm for the warning, the alert and the 12-minute stop. It rings even when the phone is silent or in a Focus. Off unless you turn it on."
                    )
                }
                if model.alarmsOn && model.permissions.alarmsAllowed != true {
                    Section {
                        row(
                            "Alarms", state: model.permissions.alarmsAllowed,
                            missing:
                                "Without the permission the alerts are notifications only.")
                    }
                }
                Section {
                    if model.permissions.notificationsAllowed == nil {
                        Button("Allow Notifications") {
                            Task { await model.requestNotifications() }
                        }
                    }
                    Button("Open Settings") {
                        if let url = URL(string: "app-settings:") { openURL(url) }
                    }
                }
            }
            .navigationTitle("Set-Up")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.refresh() }
        }

        @ViewBuilder
        private func row(_ title: LocalizedStringKey, state: Bool?, missing: LocalizedStringKey)
            -> some View
        {
            VStack(alignment: .leading, spacing: 4) {
                Label(
                    title,
                    systemImage: state == true ? "checkmark.circle" : "exclamationmark.circle"
                )
                .font(.headline)
                Text(state == true ? "On" : (state == nil ? "Not asked yet." : "Off.")).bold()
                if state != true { Text(missing) }
            }
            .accessibilityElement(children: .combine)
        }
    }
#endif
