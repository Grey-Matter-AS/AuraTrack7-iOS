// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import SwiftUI

    /// Every AuraKit component and the platform's ordinary controls on one screen. It exists so the
    /// layout and accessibility audit has something that holds them all; it is never shown to a
    /// person (see AuraScreen).
    public struct AuraKitchenSinkView: View {
        @State private var note = ""
        @State private var reminder = true
        @Environment(\.dynamicTypeSize) private var dynamicTypeSize

        public init() {}

        public var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Kitchen sink")
                        .font(.largeTitle.bold())
                        .accessibilityIdentifier("aura.kitchen.title")
                        .accessibilityAddTraits(.isHeader)

                    AuraEmergencyBanner(
                        title: "Long seizure", message: "Five minutes have passed since Start.")

                    Button("Save") {}
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)

                    // Three on one line at the usual text sizes, one under another from extra large up
                    if dynamicTypeSize >= .xLarge {
                        VStack(spacing: 16) { roundButtons }
                    } else {
                        HStack(alignment: .top, spacing: 8) { roundButtons }
                    }

                    Text("Phases").font(.headline)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(AuraPhase.allCases) { AuraPhaseBadge($0) }
                    }

                    // The prompt is drawn in the primary colour: the system's grey placeholder is
                    // under 4.5:1 on a dark screen (the audit said so)
                    TextField(
                        "Note", text: $note, prompt: Text("Add a note").foregroundStyle(.primary)
                    )
                    .textFieldStyle(.roundedBorder)
                    Toggle("Remind me", isOn: $reminder)
                }
                .padding()
            }
        }

        @ViewBuilder private var roundButtons: some View {
            AuraRoundButton("Start timer", systemImage: "play.fill", tint: .red) {}
            AuraRoundButton("Log past seizure", systemImage: "clock.arrow.circlepath") {}
            AuraRoundButton("Log symptoms", systemImage: "list.bullet") {}
        }
    }

    #Preview {
        AuraKitchenSinkView()
    }
#endif
