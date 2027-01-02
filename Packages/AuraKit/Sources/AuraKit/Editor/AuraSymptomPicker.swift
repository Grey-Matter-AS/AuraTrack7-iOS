// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// "+ Add Symptom" (F-302): the usual ones for this phase, search in any language, every
    /// symptom by group, the Care Circle's own, and a field to add one in the person's own words.
    struct AuraSymptomPicker: View {
        let phase: AuraPhase
        let catalogue: Catalogue
        let usual: [String]
        let own: [CustomCode]
        let onPick: (String) -> Void
        /// Saves an own symptom and gives back its code; `nil` if it could not be saved.
        let onAddOwn: (String) async -> String?
        /// Replaces "Add Symptom: <phase>" (the between-seizures entry has no phase).
        var title: LocalizedStringKey?
        @Environment(\.dismiss) private var dismiss
        @State private var query = ""
        @State private var ownText = ""
        @State private var problem: LocalizedStringKey?

        var body: some View {
            NavigationStack {
                List {
                    if query.isEmpty {
                        if !usual.isEmpty {
                            Section("Usual") { ForEach(usual, id: \.self) { row($0) } }
                        }
                        if !own.isEmpty {
                            Section("Added by You") {
                                ForEach(own.map(\.code), id: \.self) { row($0) }
                            }
                        }
                        ForEach(catalogue.symptomGroups, id: \.code) { group in
                            Section(AuraLabels.text(group.code)) {
                                ForEach(
                                    catalogue.symptoms.filter { $0.group == group.code }, id: \.code
                                ) {
                                    row($0.code)
                                }
                            }
                        }
                    } else {
                        let found = matches
                        Section("Found") {
                            if found.isEmpty {
                                Text("Nothing found. You can add it in your own words below.")
                            }
                            ForEach(found, id: \.self) { row($0) }
                        }
                    }
                    Section("Add Your Own") {
                        TextField("In Your Own Words", text: $ownText)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("aura.symptom.ownText")
                        Button("Add") { Task { await addOwn() } }
                            .disabled(ownText.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("aura.symptom.addOwn")
                        if let problem { Text(problem) }
                    }
                }
                .searchable(text: $query, prompt: Text("Search in Any Language"))
                .navigationTitle(
                    title.map { Text($0) } ?? Text("Add Symptom: \(Text(phase.title))")
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }
        }

        private var matches: [String] {
            let catalogueHits = catalogue.symptoms.filter {
                AuraLabels.matches(query, code: $0.code, medicalTerm: $0.medicalTerm)
            }.map(\.code)
            let ownHits = own.filter {
                $0.label.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }.map(\.code)
            return ownHits + catalogueHits
        }

        private func row(_ code: String) -> some View {
            Button {
                onPick(code)
                dismiss()
            } label: {
                HStack {
                    Text(AuraLabels.text(code, custom: own))
                        .foregroundStyle(.primary)
                    Spacer()
                    if AuraCode.isCustom(code) {
                        Text("Added by You").font(.footnote).foregroundStyle(.primary)
                    }
                }
                .frame(minHeight: AuraMetrics.minimumTarget)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("aura.symptom.\(code)")
        }

        private func addOwn() async {
            guard let code = await onAddOwn(ownText) else {
                problem = "This could not be saved. Nothing was changed. Try again."
                return
            }
            onPick(code)
            dismiss()
        }
    }
#endif
