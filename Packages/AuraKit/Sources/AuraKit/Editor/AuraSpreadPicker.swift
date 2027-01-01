// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// Where the seizure started and how it spread (N8c.4), optional: tap the areas in order on
    /// the 3D map, or choose them from the list. Undo takes back the last step; Spread to Whole
    /// Body ends the path. Links to symptoms are made in the editor afterwards.
    struct AuraSpreadPicker: View {
        let catalogue: Catalogue
        var figure = Patient.figures[0]
        @State var spread: SeizureSpread
        let onDone: (SeizureSpread) -> Void
        @Environment(\.dismiss) private var dismiss
        @Environment(\.auraBodyFigures) private var figures
        @State private var mode = AuraPlacePicker.Mode.map
        @State private var facing: AuraBodyFacing? = .front

        var body: some View {
            NavigationStack {
                VStack(spacing: 0) {
                    if figures != nil {
                        Picker("Show", selection: $mode) {
                            Text("3D Map").tag(AuraPlacePicker.Mode.map)
                            Text("List").tag(AuraPlacePicker.Mode.list)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("aura.spread.mode")
                    }
                    if mode == .map, let figures {
                        map(figures)
                    } else {
                        list
                    }
                    controls
                }
                .navigationTitle("Where It Started")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            onDone(spread)
                            dismiss()
                        }
                        .accessibilityIdentifier("aura.spread.done")
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }

        private func map(_ figures: AuraBodyFigures) -> some View {
            VStack(spacing: 8) {
                Picker("Facing", selection: $facing) {
                    ForEach(AuraBodyFacing.allCases, id: \.self) { side in
                        Text(side.title).tag(Optional(side))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                AuraBodyMapView(
                    figures: figures, figure: figure, catalogue: catalogue, focus: nil,
                    facing: $facing,
                    paint: { part, side in
                        guard let area = catalogue.clinicalArea(of: part) else { return .plain }
                        let place = BodyPlace(
                            part: area, side: catalogue.sideKind(of: area).hasSide ? side : nil)
                        return spread.steps.contains { $0.place == place } ? .marked : .plain
                    },
                    onTap: { part, side in
                        guard
                            let place = BodyMap.place(
                                tappedPart: part, side: side, zoomedInto: nil,
                                catalogue: catalogue)
                        else { return }
                        spread = BodyMap.adding(place, to: spread)
                    }
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Body Map"))
                .accessibilityValue(Text(pathText))
                .accessibilityHint(Text("The list gives the same choices."))
                .accessibilityIdentifier("aura.spread.map")
                Text("Tap where it started, then each area it spread to, in order.")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
            }
        }

        private var list: some View {
            Form {
                Section {
                    Text("Choose where it started, then each area it spread to, in order.")
                        .font(.footnote)
                }
                ForEach(catalogue.bodyAreas.filter(\.onModel), id: \.code) { area in
                    if area.sides.hasSide {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(AuraLabels.text(area.code))
                            HStack(spacing: 8) {
                                ForEach([BodyPlace.left, BodyPlace.right], id: \.self) { side in
                                    let place = BodyPlace(part: area.code, side: side)
                                    Button {
                                        spread = BodyMap.adding(place, to: spread)
                                    } label: {
                                        Text(side == BodyPlace.left ? "Left" : "Right")
                                            .frame(minWidth: 44, minHeight: 32)
                                    }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel(
                                        Text("Add \(place.label({ AuraLabels.text($0) }))")
                                    )
                                    .accessibilityIdentifier("aura.spread.add.\(area.code).\(side)")
                                }
                            }
                        }
                    } else {
                        Button(AuraLabels.text(area.code)) {
                            spread = BodyMap.adding(BodyPlace(part: area.code), to: spread)
                        }
                    }
                }
            }
        }

        private var pathText: String {
            var words = spread.steps.enumerated().map { index, step in
                "\(index + 1). \(step.place.label({ AuraLabels.text($0) }))"
            }
            if spread.toWholeBody { words.append(String(localized: "Then the Whole Body")) }
            return words.isEmpty
                ? String(localized: "Nothing marked yet") : words.joined(separator: " → ")
        }

        private var controls: some View {
            VStack(alignment: .leading, spacing: 8) {
                Text(pathText)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(4)
                    .accessibilityIdentifier("aura.spread.path")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { controlButtons }
                    VStack(alignment: .leading, spacing: 8) { controlButtons }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }

        @ViewBuilder private var controlButtons: some View {
            Button {
                spread = BodyMap.undoing(spread)
            } label: {
                Label("Undo", systemImage: "arrow.uturn.backward").frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .disabled(spread.isEmpty)
            .accessibilityIdentifier("aura.spread.undo")
            Toggle(isOn: $spread.toWholeBody) {
                Text("Spread to Whole Body").frame(minHeight: 32)
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            .disabled(spread.steps.isEmpty)
            .accessibilityIdentifier("aura.spread.wholeBody")
            Button(role: .destructive) {
                spread = .none
            } label: {
                Text("Remove All").frame(minHeight: 32)
            }
            .buttonStyle(.bordered)
            .disabled(spread.isEmpty)
            .accessibilityIdentifier("aura.spread.clear")
        }
    }
#endif
