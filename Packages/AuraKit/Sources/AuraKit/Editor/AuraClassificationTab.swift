// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// The ILAE 2025 type names, from the shared labels (`classify.type.*`, 9 languages).
    enum AuraIlaeText {
        /// The generalized kinds in the order of the classification (Beniczky et al. 2025, Table 1).
        static let generalizedKinds = [
            "absence", "typical_absence", "atypical_absence", "myoclonic_absence",
            "eyelid_myoclonia", "tonic_clonic", "myoclonic_tonic_clonic",
            "absence_to_tonic_clonic", "myoclonic", "clonic", "negative_myoclonus",
            "epileptic_spasms", "tonic", "atonic", "myoclonic_atonic",
        ]

        /// A type's name; a type this version does not know shows its code.
        static func typeName(_ type: String) -> String {
            let key = "classify.type.\(type)"
            return AuraLabels.isKnown(key) ? AuraLabels.text(key) : type
        }

        /// "ILAE 2025: …", or "Not classified yet".
        static func result(_ answers: IlaeAnswers) -> String {
            guard let type = Ilae.type(answers) else {
                return String(localized: "Type Not Set")
            }
            return AuraLabels.text("classify.result").replacingOccurrences(
                of: "{type}", with: typeName(type))
        }

        static func kindTitle(_ kind: String) -> String { typeName("g.\(kind)") }
    }

    /// Classification (F-301): the person's profiles, "Something different", and the ILAE 2025
    /// questions that apply.
    struct AuraClassificationTab: View {
        @Bindable var model: AuraEditorModel
        /// Goes on to the Timeline tab.
        var onContinue: () -> Void = {}
        @State private var naming = false
        @State private var newName = ""

        var body: some View {
            let row = SeizureEditing.profileRow(model.profiles)
            Section("Seizure Profile") {
                if model.profiles.isEmpty {
                    Text(
                        "No profiles yet. Answer the questions below, then save them as a profile.")
                }
                ForEach(row.row) { profile in profileButton(profile) }
                if !row.more.isEmpty {
                    Menu("More Profiles") {
                        ForEach(row.more) { profile in
                            Button {
                                model.choose(profile: profile)
                            } label: {
                                Text(verbatim: profile.name)
                            }
                        }
                    }
                    .frame(minHeight: AuraMetrics.minimumTarget)
                }
                Button {
                    model.choose(profile: nil)
                } label: {
                    choiceLabel(Text("Something Different"), chosen: model.draft.profile == nil)
                }
                .accessibilityIdentifier("aura.editor.somethingDifferent")
                .tint(.primary)
                if row.overLimit {
                    Text(
                        "More than 12 profiles arrived from another device. All are kept and shown."
                    )
                }
            }
            Section("ILAE 2025 Classification for Your Doctor") {
                questions
                Text(AuraIlaeText.result(model.draft.ilae2025)).bold()
                    .accessibilityIdentifier("aura.editor.ilaeResult")
            }
            Section {
                Button {
                    newName = ""
                    naming = true
                } label: {
                    Label("Save These Answers as a Profile", systemImage: "plus")
                        .foregroundStyle(.primary)
                }
                .tint(.primary)
                .disabled(model.profiles.count >= SeizureProfile.maxCount)
                if model.profiles.count >= SeizureProfile.maxCount {
                    Text("There are already 12 profiles. Remove one first.")
                }
            }
            Section {
                Button {
                    onContinue()
                } label: {
                    Label("Continue to Timeline", systemImage: "arrow.right")
                        .frame(maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("aura.editor.continue")
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .alert("Name This Profile", isPresented: $naming) {
                TextField("For example: Usual Seizure", text: $newName)
                Button("Save") { Task { _ = await model.keepAsProfile(name: newName) } }
                Button("Cancel", role: .cancel) {}
            }
        }

        private func profileButton(_ profile: SeizureProfile) -> some View {
            Button {
                model.choose(profile: profile)
            } label: {
                choiceLabel(
                    Text(verbatim: profile.name), chosen: model.draft.profile?.id == profile.id)
            }
            .accessibilityIdentifier("aura.editor.profile.\(profile.position)")
            .tint(.primary)
        }

        private func choiceLabel(_ title: Text, chosen: Bool) -> some View {
            HStack {
                title
                Spacer()
                if chosen {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                }
            }
            .foregroundStyle(.primary)
            .frame(minHeight: AuraMetrics.minimumTarget)
            .contentShape(Rectangle())
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }

        @ViewBuilder private var questions: some View {
            let answers = model.draft.ilae2025
            let shown = Ilae.questions(answers)
            Picker("Where Did It Start?", selection: answer(\.seizureClass)) {
                Text("Not Answered").tag("")
                Text("Focal").tag("focal")
                Text("Generalized").tag("generalized")
                Text("Unknown").tag("unknown")
            }
            .pickerStyle(.navigationLink)
            .accessibilityIdentifier("aura.editor.class")
            if shown.recall {
                yesNo("Could the Person Remember It Afterwards?", \.recall, id: "recall")
            }
            if shown.responsive {
                yesNo(
                    "Could the Person Respond Normally During It?", \.responsive, id: "responsive")
            }
            if shown.bilateralTonicClonic {
                yesNo(
                    "Did It Become a Tonic-Clonic Seizure on Both Sides?", \.bilateralTonicClonic,
                    id: "btc")
            }
            if shown.observable {
                yesNo("Could Others See Signs of It?", \.observable, id: "observable")
            } else if Ilae.observable(answers) == "yes" {
                Text("Others could see signs of it. This follows from the answers above.")
            }
            if shown.generalized {
                Picker("Which Kind?", selection: answer(\.generalized)) {
                    Text("Not Answered").tag("")
                    ForEach(AuraIlaeText.generalizedKinds, id: \.self) {
                        Text(AuraIlaeText.kindTitle($0)).tag($0)
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("aura.editor.kind")
            }
        }

        private func yesNo(
            _ title: LocalizedStringKey, _ key: WritableKeyPath<IlaeAnswers, String?>, id: String
        ) -> some View {
            Picker(title, selection: answer(key)) {
                Text("Not Answered").tag("")
                Text("Yes").tag("yes")
                Text("No").tag("no")
                Text("Not Sure").tag("unknown")
            }
            // A menu in the row: the question wraps there, where a page of its own clipped it
            // in the title (2027-01-02), and it takes one tap less.
            .pickerStyle(.menu)
            .accessibilityIdentifier("aura.editor.\(id)")
        }

        private func answer(_ key: WritableKeyPath<IlaeAnswers, String?>) -> Binding<String> {
            Binding(
                get: { model.draft.ilae2025[keyPath: key] ?? "" },
                set: { model.draft.ilae2025[keyPath: key] = $0.isEmpty ? nil : $0 })
        }
    }
#endif
