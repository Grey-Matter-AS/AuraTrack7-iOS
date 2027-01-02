// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AuraModel
    import SwiftUI

    /// The watch's own settings: who it belongs to (shown, set on the iPhone, D-35) and how its
    /// recordings reach the iPhone (sharing.md rule 15). Nothing is chosen until someone chooses.
    struct AuraWatchSettingsView: View {
        @Bindable var recorder: AuraWatchRecorder

        var body: some View {
            List {
                Section {
                    Text(belongsText)
                        .font(.footnote)
                        .accessibilityIdentifier("aura.watch.settings.belongs")
                }
                Section {
                    NavigationLink {
                        AuraWatchSendChoiceView(recorder: recorder)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Send Recordings to iPhone?")
                            Text(sendChoiceText)
                                .font(.footnote)
                        }
                    }
                    .accessibilityIdentifier("aura.watch.settings.send")
                }
                if !recorder.notSentYet.isEmpty {
                    Section {
                        NavigationLink {
                            AuraWatchNotSentView(recorder: recorder)
                        } label: {
                            Text("Not Sent Yet: \(recorder.notSentYet.count)")
                        }
                        .accessibilityIdentifier("aura.watch.settings.notSent")
                    }
                }
            }
            .navigationTitle("Settings")
        }

        /// Who this watch belongs to (D-35): set by its iPhone on the Care Circle page.
        private var belongsText: String {
            if let owner = recorder.context.owner,
                let name = AuraWatchSharing.name(of: owner, in: recorder.context.people)
            {
                return String(
                    localized:
                        "\(name)'s own watch: heart rate is kept in \(name)'s recordings. Who it belongs to is set on the iPhone, on the Care Circle page."
                )
            }
            if recorder.context.people.isEmpty {
                return String(
                    localized:
                        "Open AuraTrack7 on the iPhone to see the people in your Care Circle.")
            }
            return String(
                localized:
                    "A Caregiver's watch: it starts recordings but takes no heart rate. To measure someone's heart rate, pair a watch with their own iPhone or use Family Setup."
            )
        }

        private var sendChoiceText: String {
            switch recorder.settings.sendChoice {
            case .automatic: String(localized: "Send Automatically")
            case .whenIChoose: String(localized: "Only When I Choose")
            case nil: String(localized: "Not Chosen Yet")
            }
        }
    }

    /// Send Recordings to iPhone? (rule 15): nothing pre-selected. Alerts always go.
    struct AuraWatchSendChoiceView: View {
        @Bindable var recorder: AuraWatchRecorder
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            List {
                Section {
                    choice("Send Automatically", .automatic)
                        .accessibilityIdentifier("aura.watch.send.automatic")
                    choice("Only When I Choose", .whenIChoose)
                        .accessibilityIdentifier("aura.watch.send.whenIChoose")
                } footer: {
                    Text(
                        "With Only When I Choose, each recording stays on this watch until you tap Send to iPhone. The iPhone is always told when a recording starts or ends, so others can be alerted."
                    )
                }
            }
            .navigationTitle("Send to iPhone")
        }

        private func choice(_ title: LocalizedStringKey, _ value: AuraWatchSendChoice) -> some View
        {
            Button {
                recorder.setSendChoice(value)
                dismiss()
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    if recorder.settings.sendChoice == value {
                        Image(systemName: "checkmark")
                            .accessibilityLabel("Chosen")
                    }
                }
            }
        }
    }

    /// Recordings kept on this watch, waiting for Send to iPhone (rule 15).
    struct AuraWatchNotSentView: View {
        @Bindable var recorder: AuraWatchRecorder

        var body: some View {
            List {
                if recorder.notSentYet.isEmpty {
                    Text("Every recording has been sent.")
                        .font(.footnote)
                } else {
                    ForEach(recorder.notSentYet, id: \.id) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(
                                Date(timeIntervalSince1970: Double(item.startMs) / 1000),
                                format: .dateTime.day().month().hour().minute())
                            if let id = item.session?.patientId,
                                let name = AuraWatchSharing.name(
                                    of: id, in: recorder.context.people)
                            {
                                Text(name).font(.footnote)
                            }
                            Button("Send to iPhone") { recorder.sendToPhone(item.id) }
                                .accessibilityIdentifier("aura.watch.notSent.send.\(item.id)")
                        }
                    }
                    if recorder.notSentYet.count > 1 {
                        Button("Send All") { recorder.sendAllToPhone() }
                            .accessibilityIdentifier("aura.watch.notSent.sendAll")
                    }
                }
            }
            .navigationTitle("Not Sent Yet")
        }
    }
#endif
