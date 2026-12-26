// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import SwiftUI

    /// A time of HH:MM:SS typed into one box filled from the right.
    struct AuraDurationField: View {
        let title: LocalizedStringKey
        @Binding var digits: String

        var body: some View {
            LabeledContent(title) {
                TextField(
                    "00:00:00",
                    text: Binding(
                        get: { DurationDigits.text(seconds: DurationDigits.seconds(digits)) },
                        set: { digits = DurationDigits.clean($0) })
                )
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
            }
        }
    }

    /// Log past seizure: when (to the second), warning signs before, aura, seizure length
    /// (required) and recovery. Recovery comes after the seizure and is never part of its length.
    struct AuraLogPastSeizureView: View {
        let model: AuraAppModel
        @Environment(\.dismiss) private var dismiss
        @State private var when = Date()
        @State private var second = 0
        @State private var prodrome = ""
        @State private var aura = ""
        @State private var seizure = ""
        @State private var recovery = ""
        @State private var problem: LocalizedStringKey?
        @State private var saving = false

        var body: some View {
            NavigationStack {
                Form {
                    Section("When Did It Start?") {
                        DatePicker("Date and Time", selection: $when, in: ...Date.now)
                        Picker("Seconds", selection: $second) {
                            ForEach(0..<60, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                        }
                    }
                    Section("How Long?") {
                        AuraDurationField(title: "Warning Signs Before", digits: $prodrome)
                        AuraDurationField(title: "Aura", digits: $aura)
                        AuraDurationField(title: "Seizure Length", digits: $seizure)
                        AuraDurationField(title: "Recovery", digits: $recovery)
                    }
                    Section {
                        Text(
                            "The seizure length counts from the start, an aura included. Recovery comes after it and is never part of it."
                        )
                    }
                    if let problem { Section { Text(problem) } }
                }
                .navigationTitle("Log Past Seizure")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }.disabled(saving)
                    }
                }
            }
        }

        private func save() async {
            let seizureSec = DurationDigits.seconds(seizure)
            let auraSec = DurationDigits.seconds(aura)
            guard seizureSec > 0 else {
                problem = "The seizure length is needed."
                return
            }
            guard auraSec <= seizureSec else {
                problem = "The aura is part of the seizure length, so it cannot be longer."
                return
            }
            // Whole seconds: the picker has minutes, the second comes from its own field.
            let minuteStart = Calendar.current.dateInterval(of: .minute, for: when)?.start ?? when
            let startMs = Int64(minuteStart.timeIntervalSince1970 * 1000) + Int64(second) * 1000
            guard startMs <= Int64(Date().timeIntervalSince1970 * 1000) else {
                problem = "A seizure cannot start in the future."
                return
            }
            saving = true
            let saved = await model.saveManual(
                startMs: startMs, prodromeSec: DurationDigits.seconds(prodrome), auraSec: auraSec,
                seizureSec: seizureSec, recoverySec: DurationDigits.seconds(recovery))
            saving = false
            if saved { dismiss() } else { problem = "It could not be saved. Nothing was changed." }
        }
    }
#endif
