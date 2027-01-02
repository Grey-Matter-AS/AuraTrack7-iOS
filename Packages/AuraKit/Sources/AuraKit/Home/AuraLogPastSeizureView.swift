// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import SwiftUI

    /// Log past seizure: when (date, then time to the second), warning signs before, aura, the
    /// seizure after the aura (one of the two is needed) and recovery. The aura is the start of
    /// the seizure (ILAE), so the stored seizure length is the total from the start, aura
    /// included; recovery comes after the seizure and is never part of it.
    struct AuraLogPastSeizureView: View {
        let model: AuraAppModel
        /// After saving: open the editor for the new seizure.
        var onSaved: (String) -> Void = { _ in }
        @Environment(\.dismiss) private var dismiss
        @State private var when = AuraStartFields.day(
            Date(), secondOfDay: AuraStartFields.secondOfDay(Date()))
        @State private var prodrome = 0
        @State private var aura = 0
        @State private var afterAura = 0
        @State private var recovery = 0
        @State private var problem: LocalizedStringKey?
        @State private var saving = false

        private var totalSec: Int {
            aura + afterAura
        }

        var body: some View {
            NavigationStack {
                Form {
                    // Whose seizure, always in sight; with more than one person, chosen here
                    // as on Home (2027-01-02).
                    if model.patients.count > 1 {
                        Section {
                            Picker(
                                "For",
                                selection: Binding(
                                    get: { model.patientId },
                                    set: { id in Task { await model.switchPatient(to: id) } })
                            ) {
                                ForEach(model.patients) { person in
                                    Text(verbatim: auraDisplayName(person)).tag(person.id)
                                }
                            }
                            .accessibilityIdentifier("aura.logPast.person")
                        }
                    }
                    Section("When Did It Start?") {
                        AuraStartFields(start: $when, identifier: "aura.logPast.start")
                    }
                    Section {
                        AuraDurationField(
                            title: "Warning Signs Before", seconds: $prodrome,
                            maxSeconds: SeizureEditing.maxProdromeSec,
                            identifier: "aura.logPast.prodrome")
                        AuraDurationField(
                            title: "Aura", seconds: $aura, identifier: "aura.logPast.aura")
                        AuraDurationField(
                            title: "Seizure After the Aura", seconds: $afterAura,
                            identifier: "aura.logPast.afterAura")
                        AuraValueRow(
                            title: "Total From the Start",
                            value: DurationDigits.text(seconds: totalSec),
                            identifier: "aura.logPast.total")
                        AuraDurationField(
                            title: "Recovery", seconds: $recovery,
                            identifier: "aura.logPast.recovery")
                    } header: {
                        Text("How Long?")
                    }
                    Section {
                        Text(
                            "An aura is the start of the seizure, so the total counts from its first sign. If there was no aura, enter the seizure only. Recovery comes after the seizure and is not part of its length."
                        )
                    }
                    if let problem { Section { Text(problem) } }
                }
                .headerProminence(.increased)
                .navigationTitle("Log a Past Seizure")
                .navigationSubtitle(model.patient.map { auraDisplayName($0) } ?? "")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        // Off until a length is entered; the reason is in the form.
                        Button("Save") { Task { await save() } }.disabled(saving || totalSec == 0)
                            .accessibilityIdentifier("aura.logPast.save")
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }

        private func save() async {
            let seizureSec = totalSec
            let auraSec = aura
            guard seizureSec > 0 else {
                problem = "Enter the length of the aura, the seizure after it, or both."
                return
            }
            let startMs = Int64(when.timeIntervalSince1970.rounded(.down)) * 1000
            guard startMs <= Int64(Date().timeIntervalSince1970 * 1000) else {
                problem = "A seizure cannot start in the future."
                return
            }
            saving = true
            let saved = await model.saveManual(
                startMs: startMs, prodromeSec: prodrome, auraSec: auraSec,
                seizureSec: seizureSec, recoverySec: recovery)
            saving = false
            if let saved {
                onSaved(saved)
                dismiss()
            } else {
                problem = "This could not be saved. Nothing was changed. Try again."
            }
        }
    }
#endif
