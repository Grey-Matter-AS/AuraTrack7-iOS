// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// Where a seizure started and how it spread, on its detail page (N8c.4): the steps in
    /// words (each with the symptom linked to it), and a still picture of the figure with the
    /// steps numbered and joined by arrows. The words carry everything; the picture repeats them.
    struct AuraSpreadSummary: View {
        let spread: SeizureSpread
        let symptoms: [SymptomEntry]
        let figure: String
        var own: [CustomCode] = []
        @Environment(\.auraBodyFigures) private var figures
        @State private var outline: AuraBodyOutline?

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text("Where It Started and How It Spread")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(spread.steps.enumerated()), id: \.offset) { index, step in
                    Text(verbatim: line(index, step))
                }
                if spread.toWholeBody { Text("Then the Whole Body") }
                if let front = outline?.view("front") {
                    AuraBodyOutlineView(
                        view: front,
                        fill: { area, side in
                            spread.steps.contains {
                                $0.place.part == area && ($0.place.side ?? side) == side
                            } ? AuraBodyColours.tones[2] : nil
                        },
                        steps: spread.steps.map(\.place)
                    )
                    .frame(height: 320)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("aura.detail.spread")
            .task(id: figure) { outline = AuraBodyOutline.load(figure, from: figures) }
        }

        private func line(_ index: Int, _ step: SpreadStep) -> String {
            let place = step.place.label({ AuraLabels.text($0) })
            guard let id = step.signId, let sign = symptoms.first(where: { $0.id == id }) else {
                return "\(index + 1). \(place)"
            }
            return "\(index + 1). \(place): \(AuraLabels.text(sign.code, custom: own))"
        }
    }
#endif
