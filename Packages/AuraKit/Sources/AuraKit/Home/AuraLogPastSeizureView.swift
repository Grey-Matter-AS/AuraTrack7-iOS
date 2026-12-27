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
        @State private var prodrome = ""
        @State private var aura = ""
        @State private var afterAura = ""
        @State private var recovery = ""
        @State private var problem: LocalizedStringKey?
        @State private var saving = false

        private var totalSec: Int {
            DurationDigits.seconds(aura) + DurationDigits.seconds(afterAura)
        }

        var body: some View {
            NavigationStack {
                Form {
                    Section("When Did It Start?") {
                        AuraStartFields(start: $when, identifier: "aura.logPast.start")
                    }
                    Section {
                        AuraDurationField(
                            title: "Warning Signs Before", digits: $prodrome,
                            identifier: "aura.logPast.prodrome")
                        AuraDurationField(
                            title: "Aura", digits: $aura, identifier: "aura.logPast.aura")
                        AuraDurationField(
                            title: "Seizure After the Aura", digits: $afterAura,
                            identifier: "aura.logPast.afterAura")
                        AuraValueRow(
                            title: "Total From the Start",
                            value: DurationDigits.text(seconds: totalSec),
                            identifier: "aura.logPast.total")
                        AuraDurationField(
                            title: "Recovery", digits: $recovery,
                            identifier: "aura.logPast.recovery")
                    } header: {
                        Text("How Long?")
                    }
                    Section {
                        Text(
                            "The aura is the start of the seizure, so the total counts from its first sign. With no aura, the seizure after the aura is the whole seizure. Recovery comes after the seizure and is never part of it."
                        )
                    }
                    if let problem { Section { Text(problem) } }
                }
                .headerProminence(.increased)
                .navigationTitle("Log Past Seizure")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }.disabled(saving)
                            .accessibilityIdentifier("aura.logPast.save")
                    }
                }
            }
        }

        private func save() async {
            let seizureSec = totalSec
            let auraSec = DurationDigits.seconds(aura)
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
                startMs: startMs, prodromeSec: DurationDigits.seconds(prodrome), auraSec: auraSec,
                seizureSec: seizureSec, recoverySec: DurationDigits.seconds(recovery))
            saving = false
            if let saved {
                onSaved(saved)
                dismiss()
            } else {
                problem = "It could not be saved. Nothing was changed."
            }
        }
    }
#endif
