// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// Right after Make a Care Circle (first-launch review, 2026-12-31): the three things a new
    /// circle needs, on one page in order: who uses this device, who has seizures, and who cares for
    /// them. Each can be left for later; Home then asks.
    struct AuraCircleSetUpView: View {
        let model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        let onDone: () -> Void
        @State private var carried = false

        private var whoUsesDone: Bool { !household.myPeople.isEmpty }

        var body: some View {
            Form {
                Section {
                    if whoUsesDone {
                        Label {
                            Text(household.myPeople.sorted().map(name).joined(separator: ", "))
                        } icon: {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                        .accessibilityIdentifier("aura.circleSetUp.whoUsesDone")
                    } else {
                        NavigationLink {
                            AuraWhoUsesView(model: model, household: household)
                        } label: {
                            AuraRowLabel(
                                title: "Who Uses This Device?", systemImage: "iphone")
                        }
                        .accessibilityIdentifier("aura.circleSetUp.whoUses")
                    }
                } header: {
                    AuraSectionHeader("1. This Device")
                }
                Section {
                    ForEach(model.patients) { patient in
                        Text(verbatim: auraDisplayName(patient))
                    }
                } header: {
                    AuraSectionHeader("2. Who Has Seizures")
                } footer: {
                    Text("More people are added in People.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    ForEach(model.patients) { patient in
                        if household.isUndecided(patient.id) {
                            NavigationLink {
                                AuraCareSetUpView(
                                    model: model, household: household, person: patient)
                            } label: {
                                AuraRowLabel(
                                    title: "Set Up Care for \(auraDisplayName(patient))",
                                    systemImage: "person.2")
                            }
                            .disabled(!whoUsesDone)
                            .accessibilityIdentifier("aura.circleSetUp.care")
                        } else {
                            Label(
                                "\(auraDisplayName(patient)): Set Up",
                                systemImage: "checkmark.circle.fill")
                        }
                    }
                } header: {
                    AuraSectionHeader("3. Who Cares for Them")
                } footer: {
                    Text(
                        whoUsesDone
                            ? "Whether each person can consent, and which caregivers see their records."
                            : "First say who uses this device."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            .navigationTitle("Set Up the Care Circle")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDone() }
                        .accessibilityIdentifier("aura.circleSetUp.done")
                        .keyboardShortcut(.defaultAction)
                }
            }
            // The wizard's answer to "Who is this for?" counts here at once.
            .task {
                guard !carried else { return }
                carried = true
                await model.carryWhoUsesIntoCircle()
            }
        }

        private func name(_ id: String) -> String {
            household.personName(id, patients: model.patients)
        }
    }
#endif
