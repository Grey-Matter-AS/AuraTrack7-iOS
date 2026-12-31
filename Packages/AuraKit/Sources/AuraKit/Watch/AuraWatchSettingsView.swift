// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(watchOS)
    import AuraModel
    import SwiftUI

    /// The watch's own settings (D-32 Part 0, sharing.md rules 13–15): who wears it, and how its
    /// recordings reach the iPhone. Nothing is chosen until someone chooses.
    struct AuraWatchSettingsView: View {
        @Bindable var recorder: AuraWatchRecorder

        var body: some View {
            List {
                Section {
                    NavigationLink {
                        AuraWatchWearerView(recorder: recorder)
                    } label: {
                        VStack(alignment: .leading) {
                            Text("Who Wears This Watch?")
                            Text(wornByText)
                                .font(.footnote)
                        }
                    }
                    .accessibilityIdentifier("aura.watch.settings.wearer")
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

        private var wornByText: String {
            switch recorder.wearer {
            case .person(let id):
                AuraWatchSharing.name(of: id, in: recorder.context.people)
                    ?? String(localized: "The Person")
            case .caregiver: String(localized: "A Caregiver")
            case nil: String(localized: "Not Chosen Yet")
            }
        }

        private var sendChoiceText: String {
            switch recorder.settings.sendChoice {
            case .automatic: String(localized: "Send Automatically")
            case .whenIChoose: String(localized: "Only When I Choose")
            case nil: String(localized: "Not Chosen Yet")
            }
        }
    }

    /// Who Wears This Watch? A person in the household, or a caregiver (rule 13). It is asked
    /// here only: watchOS doesn't tell an app when the watch moves to another wrist.
    struct AuraWatchWearerView: View {
        @Bindable var recorder: AuraWatchRecorder
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            List {
                Section {
                    ForEach(recorder.context.people, id: \.id) { person in
                        choice(person.name, .person(person.id))
                            .accessibilityIdentifier("aura.watch.wearer.\(person.id)")
                    }
                    choice(String(localized: "A Caregiver"), .caregiver)
                        .accessibilityIdentifier("aura.watch.wearer.carer")
                } footer: {
                    Text(
                        "Heart rate is kept, and Automatic Recording offered, only on recordings of the person who wears this watch."
                    )
                }
                if recorder.context.people.isEmpty {
                    Text("Open AuraTrack7 on the iPhone to see the people in your Care Circle.")
                        .font(.footnote)
                }
            }
            .navigationTitle("Who Wears This Watch?")
        }

        private func choice(_ title: String, _ wearer: AuraWatchWearer) -> some View {
            Button {
                recorder.setWearer(wearer)
                dismiss()
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    if recorder.wearer == wearer {
                        Image(systemName: "checkmark")
                            .accessibilityLabel("Chosen")
                    }
                }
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
                        "With Only When I Choose, each recording stays on this watch until you tap Send to iPhone. That a recording started or ended always goes to the iPhone, so others can be alerted."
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
