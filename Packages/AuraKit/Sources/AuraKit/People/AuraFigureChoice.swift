// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// The body figure for the 3D map (N8c.5): two pictures, "Figure 1" and "Figure 2", never
    /// named by sex or gender; either suits anyone. Shown only where the app carries the
    /// figures. A stored figure this version does not know stays until another is chosen.
    struct AuraFigureChoice: View {
        @Binding var selection: String
        var identifier = "aura.person.figure"
        @Environment(\.auraBodyFigures) private var figures
        @State private var outlines: [String: AuraBodyOutline] = [:]

        var body: some View {
            if figures != nil {
                Section {
                    HStack(spacing: 12) {
                        ForEach(Array(Patient.figures.enumerated()), id: \.element) { index, code in
                            choice(code, title: "Figure \(index + 1)")
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    AuraSectionHeader("Figure on the Body Map")
                } footer: {
                    Text(
                        "Used to mark where on the body signs were seen. Either figure can be chosen."
                    )
                    .foregroundStyle(Color.primary)
                }
                .task {
                    for code in Patient.figures where outlines[code] == nil {
                        outlines[code] = AuraBodyOutline.load(code, from: figures)
                    }
                }
            }
        }

        private func choice(_ code: String, title: LocalizedStringKey) -> some View {
            let chosen = selection == code
            return Button {
                selection = code
            } label: {
                VStack(spacing: 6) {
                    if let front = outlines[code]?.view("front") {
                        AuraBodyOutlineView(
                            view: front,
                            fill: { _, _ in chosen ? AuraBodyColours.tones[2] : nil },
                            lineColour: .clear
                        )
                        .frame(height: 150)
                    } else {
                        Image(systemName: "figure.stand")
                            .font(.system(size: 60))
                            .frame(height: 150)
                    }
                    Label(title, systemImage: chosen ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(Color.primary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(chosen ? Color.accentColor : nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(title))
            .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("\(identifier).\(code)")
        }
    }
#endif
