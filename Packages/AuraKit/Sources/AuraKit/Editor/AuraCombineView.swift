// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI

    /// Two records that may be one seizure (Recorded Twice).
    struct AuraCombinePair: Identifiable, Hashable {
        let first: String
        let second: String
        var id: String { first + "|" + second }
    }

    extension AuraAppModel {
        /// What combining would do, or nil when the two may not be combined.
        func combinePlan(_ pair: AuraCombinePair) async -> SeizureCombinePlan? {
            await recordStore?.combinePlan(pair.first, pair.second)
        }

        /// Combines the pair (D-35); returns the kept id, or nil when it could not be saved.
        func combine(_ pair: AuraCombinePair) async -> String? {
            guard let store = recordStore,
                let kept = try? await store.combineSeizures(pair.first, pair.second)
            else { return nil }
            await refresh()
            #if os(iOS)
                await careCircle?.search(for: 60)
            #endif
            return kept
        }
    }

    /// Combine (D-35, Recorded Twice): both records side by side, what is kept, then Combine. The
    /// other record is kept as a tombstone pointing at this one; nothing happens automatically.
    struct AuraCombineView: View {
        let model: AuraAppModel
        let pair: AuraCombinePair
        let onDone: (String?) -> Void
        @Environment(\.dismiss) private var dismiss
        @State private var plan: SeizureCombinePlan?
        @State private var kept: SeizureRecord?
        @State private var other: SeizureRecord?
        @State private var loaded = false
        @State private var failed = false

        var body: some View {
            Form {
                if let plan, let kept, let other {
                    Section {
                        summary(kept)
                    } header: {
                        AuraSectionHeader("Kept")
                    }
                    Section {
                        summary(other)
                    } header: {
                        AuraSectionHeader("Combined Into It")
                    }
                    Section {
                        if plan.takesEarlierStart {
                            Text("The earlier Start is kept: \(time(other.start.atMs)).")
                        } else {
                            Text("The earlier Start is kept: \(time(kept.start.atMs)).")
                        }
                        if kept.stored["heartRate"].map({ !$0.isNull }) ?? false {
                            Text("The watch's heart rate is kept.")
                        }
                        Text("Notes and quick notes from both are kept.")
                        if !plan.differing.isEmpty {
                            Text(
                                "Some other details differ. Those of the kept record stay; you can change them afterwards with Edit."
                            )
                        }
                    } header: {
                        AuraSectionHeader("What Combining Does")
                    } footer: {
                        Text(
                            "The other record is not deleted: it stays, hidden, marked as combined into this one, on every device."
                        )
                        .foregroundStyle(Color.primary)
                    }
                } else if loaded {
                    Text(
                        "These records cannot be combined: they are not the same person's saved seizures."
                    )
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Combine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Combine") {
                        Task {
                            if let id = await model.combine(pair) {
                                onDone(id)
                            } else {
                                failed = true
                            }
                        }
                    }
                    .disabled(plan == nil)
                    .accessibilityIdentifier("aura.combine.confirm")
                }
            }
            .alert(
                "This could not be saved. Nothing was changed. Try again.", isPresented: $failed
            ) {
                Button("OK", role: .cancel) {}
            }
            .task {
                plan = await model.combinePlan(pair)
                if let plan {
                    kept = await model.seizure(id: plan.keptId)
                    other = await model.seizure(id: plan.otherId)
                }
                loaded = true
            }
        }

        private func time(_ ms: Int64) -> String {
            Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                date: .omitted, time: .standard)
        }

        @ViewBuilder private func summary(_ seizure: SeizureRecord) -> some View {
            LabeledContent("Start", value: time(seizure.start.atMs))
            LabeledContent("Length", value: AuraSeizureBadges.lengthText(seizure))
            LabeledContent(
                "Heart Rate",
                value: seizure.stored["heartRate"].map({ !$0.isNull }) ?? false
                    ? String(localized: "From the Watch") : String(localized: "None"))
            if seizure.recordedOnWatch {
                Text("Timed on the Apple Watch").font(.footnote)
            }
        }
    }
#endif
