// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// History's body map (N8c.6): where signs were noted, over the seizures the List's
    /// filters show; where seizures started; which side; and the same as a table. The words say
    /// "where signs were noted", never more than the records do.
    struct AuraHistoryBodyMap: View {
        @Bindable var model: AuraAppModel
        @Bindable var window: AuraWindowState
        @Environment(\.auraBodyFigures) private var figures
        @State private var outline: AuraBodyOutline?
        @State private var showing = Showing.noted

        enum Showing: Hashable { case noted, started }

        private var counts: BodyMap.Counts {
            let shown = History.filter(model.historyEntries, window.historyFilters, zone: .current)
            let seizures = shown.compactMap { model.seizures[$0.id] }
            guard let catalogue = model.catalogue else { return BodyMap.Counts() }
            return BodyMap.counts(seizures, catalogue: catalogue)
        }

        private var figure: String { model.patient?.shownFigure ?? Patient.figures[0] }

        var body: some View {
            let counts = counts
            Section {
                Text(
                    "A place on the body was noted for \(counts.withPlaces) of \(counts.seizures) seizures."
                )
                .accessibilityIdentifier("aura.history.body.count")
                if window.historyFilters.isActive {
                    Text("The filters chosen in the list apply here too.")
                        .font(.footnote)
                    Button("Clear Filters") {
                        window.historyFilters = History.Filters()
                        window.historyPage = 1
                    }
                    .accessibilityIdentifier("aura.history.body.clear")
                }
            } header: {
                AuraSectionHeader("Where Signs Were Noted")
            }
            if counts.withPlaces > 0 {
                Section {
                    Picker("Show", selection: $showing) {
                        Text("Where Noted").tag(Showing.noted)
                        Text("Where It Started").tag(Showing.started)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("aura.history.body.showing")
                    if let outline {
                        AuraBodyHeatFigures(
                            outline: outline,
                            counts: showing == .noted ? counts.noted : counts.started,
                            frontTitle: String(localized: "Front"),
                            backTitle: String(localized: "Back"),
                            keyTitle: String(localized: "Seizures"),
                            lineColour: Color(.systemBackground)
                        )
                        .accessibilityHidden(true)
                    }
                    if let figures {
                        NavigationLink {
                            AuraBodyHeat3D(
                                figures: figures, figure: figure,
                                catalogue: model.catalogue,
                                counts: showing == .noted ? counts.noted : counts.started)
                        } label: {
                            Label("Turn It in 3D", systemImage: "rotate.3d")
                        }
                        .accessibilityIdentifier("aura.history.body.3d")
                    }
                }
                Section {
                    LabeledContent("Left Side Only", value: "\(counts.leftOnly)")
                    LabeledContent("Right Side Only", value: "\(counts.rightOnly)")
                    LabeledContent("Both Sides", value: "\(counts.bothSides)")
                    LabeledContent("To the Whole Body", value: "\(counts.wholeBody)")
                } header: {
                    AuraSectionHeader("Sides")
                } footer: {
                    Text("Seizures, by the sides of the places noted.")
                        .foregroundStyle(Color.primary)
                }
                Section {
                    ForEach(counts.ranked, id: \.place) { row in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.place.label({ AuraLabels.text($0) })).bold()
                            Text(
                                row.started > 0
                                    ? "Noted in \(row.noted) seizures; started here in \(row.started)"
                                    : "Noted in \(row.noted) seizures"
                            )
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    AuraSectionHeader("By Area")
                }
            }
        }
    }

    /// The heat map on the 3D figure, to turn and zoom.
    struct AuraBodyHeat3D: View {
        let figures: AuraBodyFigures
        let figure: String
        let catalogue: Catalogue?
        let counts: [BodyPlace: Int]
        @State private var facing: AuraBodyFacing? = .front

        var body: some View {
            VStack(spacing: 8) {
                Picker("Facing", selection: $facing) {
                    ForEach(AuraBodyFacing.allCases, id: \.self) { side in
                        Text(side.title).tag(Optional(side))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                if let catalogue {
                    let highest = counts.values.max() ?? 0
                    AuraBodyMapView(
                        figures: figures, figure: figure, catalogue: catalogue, focus: nil,
                        facing: $facing,
                        paint: { part, side in
                            guard let area = catalogue.clinicalArea(of: part) else {
                                return .plain
                            }
                            let place = BodyPlace(
                                part: area,
                                side: catalogue.sideKind(of: area).hasSide ? side : nil)
                            let count = counts[place] ?? 0
                            return count > 0
                                ? .heat(BodyMap.level(count, highest: highest)) : .plain
                        }
                    )
                    .accessibilityLabel(Text("Body Map"))
                    .accessibilityHint(Text("The table in History gives the same numbers."))
                }
            }
            .navigationTitle("Where Signs Were Noted")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
#endif
