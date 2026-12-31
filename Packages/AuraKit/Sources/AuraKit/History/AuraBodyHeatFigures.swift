// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import AuraRules
import SwiftUI

/// The heat map drawn flat (N8c.6): the figure from the front and the back, each clinical area
/// on each side coloured by how many seizures noted signs there, on one sequential scale, with
/// its key. The same view is History's picture and the report's body page (drawn as vectors).
struct AuraBodyHeatFigures: View {
    let outline: AuraBodyOutline
    /// Seizures per area and side.
    let counts: [BodyPlace: Int]
    let frontTitle: String
    let backTitle: String
    let keyTitle: String
    var lineColour: Color = .white
    var textColour: Color = .primary

    private var highest: Int { counts.values.max() ?? 0 }

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(["front", "back"], id: \.self) { name in
                    if let view = outline.view(name) {
                        VStack(spacing: 4) {
                            AuraBodyOutlineView(
                                view: view,
                                fill: { area, side in
                                    let count = counts[BodyPlace(part: area, side: side)] ?? 0
                                    return count > 0
                                        ? AuraBodyColours.heat(
                                            BodyMap.level(count, highest: highest)) : nil
                                }, lineColour: lineColour
                            )
                            .frame(height: 260)
                            Text(verbatim: name == "front" ? frontTitle : backTitle)
                                .font(.caption)
                                .foregroundStyle(textColour)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            if highest > 0 { key }
        }
        .accessibilityElement(children: .ignore)
    }

    /// The scale's key: none, then the counts from 1 up to the highest, in up to five steps.
    private var key: some View {
        let values = Self.keyValues(highest: highest)
        return AuraFlowLayout(spacing: 8, lineSpacing: 4) {
            Text(verbatim: keyTitle).font(.caption).foregroundStyle(textColour)
            ForEach(values, id: \.self) { value in
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            (value == 0
                                ? AuraBodyColours.plain
                                : AuraBodyColours.heat(BodyMap.level(value, highest: highest)))
                                .color
                        )
                        .frame(width: 14, height: 10)
                    Text(verbatim: "\(value)").font(.caption).foregroundStyle(textColour)
                }
            }
        }
    }

    static func keyValues(highest: Int) -> [Int] {
        guard highest > 0 else { return [0] }
        let steps = min(highest, 4)
        let values = (1...steps).map {
            Int((Double(highest) * Double($0) / Double(steps)).rounded())
        }
        return [0] + Array(Set(values)).sorted()
    }
}
