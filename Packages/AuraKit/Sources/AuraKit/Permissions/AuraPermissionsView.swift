// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import AuraStore
    import SwiftUI

    /// Permissions: every permission the app asks for (`AuraPermission`), what it is for and what
    /// happens without it, with a way to allow each one. The same page is the set-up wizard's
    /// Permissions step and Settings → Permissions, so anything asked in the wizard can be allowed
    /// later. The timer, the warning and the 12-minute stop work inside the app whatever is
    /// allowed here (D-20).
    struct AuraPermissionsView: View {
        @Bindable var model: AuraAppModel
        @Environment(\.openURL) private var openURL
        @Environment(\.scenePhase) private var scenePhase
        @State private var location = AuraLocation()
        @State private var faceIDState: Bool?
        @State private var faceIDOnThisPhone = false
        @State private var locationState: Bool?
        @State private var cameraState: Bool?
        @State private var microphoneState: Bool?
        @State private var healthState: Bool?

        var body: some View {
            List {
                Section {
                    row(.notifications)
                    row(.timeSensitive)
                    row(.criticalAlerts)
                    lockedStartRow
                } header: {
                    AuraSectionHeader("Alerts")
                } footer: {
                    Text(
                        "The timer, the warning and the 12-minute stop work inside the app whatever is allowed here."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Toggle(
                        "Sound Alarms",
                        isOn: Binding(
                            get: { model.alarmsOn },
                            set: { on in Task { await model.setAlarms(on) } }))
                    if model.alarmsOn { row(.alarms) }
                } footer: {
                    Text(AuraPermission.alarms.reason).foregroundStyle(Color.primary)
                }
                Section {
                    if faceIDOnThisPhone { row(.faceID) }
                    row(.location)
                    row(.camera)
                    row(.microphone)
                    // Only the patient's own device reads Health (D-35): not offered on a
                    // Caregiver's device (2027-01-02).
                    if AuraHealthReader.isAvailable && !isCaregiverDevice { row(.health) }
                } header: {
                    AuraSectionHeader("Other")
                }
                Section {
                    Button {
                        if let url = URL(string: "app-settings:") { openURL(url) }
                    } label: {
                        AuraRowLabel(title: "Open Settings", systemImage: "gear")
                    }
                } footer: {
                    Text("A permission you turned off can be turned on again in the Settings app.")
                        .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Permissions")
            .navigationBarTitleDisplayMode(.inline)
            .task { await reload() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await reload() } }
            }
        }

        private func reload() async {
            await model.refresh()
            faceIDOnThisPhone = AuraFaceID.isOnThisPhone
            faceIDState = AuraFaceID.state
            locationState = location.state
            cameraState = AuraCamera.state
            microphoneState = AuraMicrophone.state
            healthState = await AuraHealthReader.state()
        }

        private func state(_ permission: AuraPermission) -> Bool? {
            switch permission {
            case .notifications: model.permissions.notificationsAllowed
            case .timeSensitive: model.permissions.timeSensitiveAllowed
            case .criticalAlerts: model.permissions.criticalAlertsAllowed
            case .alarms: model.permissions.alarmsAllowed
            case .faceID: faceIDState
            case .location: locationState
            case .camera: cameraState
            case .microphone: microphoneState
            case .health: healthState
            // iOS does not tell apps whether Local Network is allowed.
            case .localNetwork: nil
            }
        }

        /// Asks for a permission that has not been asked yet. Time Sensitive and Critical Alerts
        /// are asked together with notifications; Alarms when Sound Alarms is turned on.
        private func allowAction(_ permission: AuraPermission) -> (() async -> Void)? {
            guard state(permission) == nil else { return nil }
            switch permission {
            case .notifications:
                return { await model.requestNotifications() }
            case .faceID:
                return {
                    await AuraFaceID.request(reason: String(localized: "Unlock AuraTrack7."))
                    faceIDState = AuraFaceID.state
                }
            case .location:
                return {
                    await location.request()
                    locationState = location.state
                }
            case .camera:
                return {
                    _ = await AuraCamera.request()
                    cameraState = AuraCamera.state
                }
            case .microphone:
                return {
                    _ = await AuraMicrophone.request()
                    microphoneState = AuraMicrophone.state
                }
            case .health:
                return {
                    await AuraHealthReader.request()
                    healthState = await AuraHealthReader.state()
                }
            case .alarms:
                return { await model.setAlarms(true) }
            case .timeSensitive, .criticalAlerts, .localNetwork:
                return nil
            }
        }

        /// This device belongs to Caregivers only, not to a person with seizures.
        private var isCaregiverDevice: Bool {
            // The wizard's answer counts while care waits to be finished (2027-01-02).
            if model.pendingCare?.forSelf == false {
                return true
            }
            guard let careCircle = model.careCircle else { return false }
            return !careCircle.myPeople.isEmpty && model.ownPatientHere == nil
        }

        @ViewBuilder
        private func row(_ permission: AuraPermission) -> some View {
            let current = state(permission)
            VStack(alignment: .leading, spacing: 8) {
                // The words as one element; the Allow button is its own.
                VStack(alignment: .leading, spacing: 6) {
                    Text(permission.title).font(.headline)
                    if permission == .health && current == true {
                        // iOS says only that Health was asked, never what was allowed.
                        AuraStatusPill("Asked", tone: .neutral)
                    } else if current == nil && permission == .timeSensitive
                        && allowAction(permission) == nil
                    {
                        // Nothing to tap: it comes with notifications (2027-01-02).
                        AuraStatusPill("Asked With Notifications", tone: .neutral)
                    } else if current == nil && permission == .criticalAlerts
                        && allowAction(permission) == nil
                    {
                        AuraStatusPill("Not Available Yet", tone: .neutral)
                    } else if permission != .localNetwork {
                        Self.pill(current)
                    }
                    if permission != .alarms { Text(permission.reason) }
                    if current != true || permission == .localNetwork || permission == .health {
                        Text(permission.without)
                    }
                    if permission == .health && current == true {
                        Text(
                            "The app is not told what you allowed. To see or change it, go to Settings > Privacy & Security > Health > AuraTrack7."
                        )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("aura.permissions.\(permission.rawValue)")
                if let allow = allowAction(permission) {
                    Button("Allow") { Task { await allow() } }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.permissions.allow.\(permission.rawValue)")
                }
            }
            .padding(.vertical, 4)
        }

        /// On is green, Off red, Not Asked Yet orange.
        @ViewBuilder
        static func pill(_ state: Bool?) -> some View {
            switch state {
            case true?: AuraStatusPill("On", tone: .ok)
            case false?: AuraStatusPill("Off", tone: .error)
            case nil: AuraStatusPill("Not Asked Yet", tone: .indeterminate)
            }
        }

        /// Not a permission, but the alert relies on it: the locked start (N7). Off is orange:
        /// nothing was refused, the control is only not added yet.
        private var lockedStartRow: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text("Start From the Lock Screen").font(.headline)
                if model.lockedStartReady {
                    AuraStatusPill("On", tone: .ok)
                } else {
                    AuraStatusPill("Off", tone: .indeterminate)
                    Text(
                        "Without it, open the app to start. Add the Start Timer control to Control Centre or the Lock Screen yourself."
                    )
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }
#endif
