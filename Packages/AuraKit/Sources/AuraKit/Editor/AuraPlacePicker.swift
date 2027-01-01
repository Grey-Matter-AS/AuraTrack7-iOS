// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// A ready answer the picker can fill in: the same symptom last time, or this type's usual
    /// pattern (N8c.3).
    struct AuraPlaceShortcuts {
        var lastTime: (places: [BodyPlace], direction: String?)?
        var usual: (places: [BodyPlace], direction: String?)?
        /// The chosen seizure type's name, when there is one to save the usual pattern on.
        var typeName: String?
        var saveUsual: (([BodyPlace], String?) async -> Bool)?

        static var none: AuraPlaceShortcuts { AuraPlaceShortcuts() }
    }

    /// Where a symptom showed (N8c, docs/spec/editor.md#places), asked the way the symptom needs:
    /// places on the body on the 3D map or as a labelled list in two levels (the nine clinical
    /// areas, then their finer parts), a direction, or the tongue. The list is the accessible way
    /// and gives every choice the map gives. The side is part of each choice ("Left", "Right"),
    /// so no side question comes after it.
    struct AuraPlacePicker: View {
        enum Mode: Hashable { case map, list }

        let title: String
        let catalogue: Catalogue
        let asks: PlaceQuestion
        @State var places: [BodyPlace]
        @State var direction: String?
        var figure = Patient.figures[0]
        var shortcuts = AuraPlaceShortcuts.none
        let onDone: ([BodyPlace], String?) -> Void
        @Environment(\.dismiss) private var dismiss
        @Environment(\.auraBodyFigures) private var figures
        @State private var mode = Mode.map
        @State private var zoom: BodyPlace?
        @State private var facing: AuraBodyFacing? = .front
        @State private var resetToken = 0
        @State private var savedNote: String?

        init(
            title: String, catalogue: Catalogue, asks: PlaceQuestion, places: [BodyPlace],
            direction: String?, figure: String = Patient.figures[0],
            shortcuts: AuraPlaceShortcuts = .none,
            onDone: @escaping ([BodyPlace], String?) -> Void
        ) {
            self.title = title
            self.catalogue = catalogue
            self.asks = asks
            _places = State(initialValue: places)
            _direction = State(initialValue: direction)
            self.figure = figure
            self.shortcuts = shortcuts
            self.onDone = onDone
        }

        /// The 3D map shows for places on the body when the app carries the figures.
        private var showsMap: Bool { figures != nil && asks == .place }

        var body: some View {
            NavigationStack {
                VStack(spacing: 0) {
                    if showsMap {
                        Picker("Show", selection: $mode) {
                            Text("3D Map").tag(Mode.map)
                            Text("List").tag(Mode.list)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .accessibilityIdentifier("aura.place.mode")
                    }
                    if showsMap && mode == .map, let figures {
                        mapContent(figures)
                    } else {
                        form
                    }
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            onDone(places, direction)
                            dismiss()
                        }
                        .accessibilityIdentifier("aura.place.done")
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }

        private var form: some View {
            Form {
                if asks == .place || asks == .direction { shortcutSection }
                switch asks {
                case .direction: directionSection
                case .tongue: tongueSection
                case .place, .nothing: placeSections
                }
                if !places.isEmpty || direction != nil {
                    Section {
                        Button("Remove All", role: .destructive) {
                            places = []
                            direction = nil
                        }
                        .accessibilityIdentifier("aura.place.clear")
                    }
                }
            }
        }

        // MARK: 3D map

        private func mapContent(_ figures: AuraBodyFigures) -> some View {
            VStack(spacing: 8) {
                Picker("Facing", selection: $facing) {
                    ForEach(AuraBodyFacing.allCases, id: \.self) { side in
                        Text(side.title).tag(Optional(side))
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .accessibilityIdentifier("aura.place.facing")
                AuraBodyMapView(
                    figures: figures, figure: figure, catalogue: catalogue, focus: zoom,
                    facing: $facing, resetToken: resetToken,
                    paint: { part, side in
                        switch BodyMap.paint(
                            part: part, side: side, places: places, zoomedInto: zoom,
                            catalogue: catalogue,
                            tone: { AuraBodyColours.toneIndex[$0] ?? 0 })
                        {
                        case .plain: .plain
                        case .marked: .marked
                        case .faded: .faded
                        case .tone(let index): .tone(index)
                        }
                    },
                    onTap: tapped
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Body Map"))
                .accessibilityValue(Text(chosenText))
                .accessibilityHint(Text("The list gives the same choices."))
                .accessibilityIdentifier("aura.place.map")
                .overlay(alignment: .topTrailing) {
                    Button {
                        zoom = nil
                        facing = .front
                        resetToken += 1
                    } label: {
                        Label("Reset View", systemImage: "arrow.counterclockwise")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 32, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
                    .padding(12)
                    .accessibilityIdentifier("aura.place.reset")
                }
                .overlay(alignment: .bottom) {
                    if let zoom { zoomBar(zoom) }
                }
                mapFooter
            }
        }

        /// Zoomed into an area: its name, the whole area as one choice, and the way back.
        private func zoomBar(_ area: BodyPlace) -> some View {
            HStack(spacing: 12) {
                Toggle(isOn: wholeAreaBinding(area)) {
                    Text(area.label({ AuraLabels.text($0) }))
                        .frame(minHeight: 32)
                }
                .toggleStyle(.button)
                .buttonStyle(.bordered)
                .accessibilityHint(Text("Marks the whole area."))
                .accessibilityIdentifier("aura.place.zoom.area")
                Spacer(minLength: 0)
                Button {
                    zoom = nil
                } label: {
                    Text("Whole Body").frame(minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("aura.place.zoom.back")
            }
            .padding(10)
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .padding(12)
        }

        private var mapFooter: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text(
                    zoom == nil
                        ? "Tap an area to mark it and see its finer parts. Drag to turn, pinch to zoom."
                        : "Tap a finer part to mark it. Marking the area is enough."
                )
                .font(.footnote)
                HStack(alignment: .firstTextBaseline) {
                    Text(chosenText)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(3)
                        .accessibilityIdentifier("aura.place.chosen")
                    Spacer(minLength: 8)
                    if hasShortcuts {
                        Menu {
                            shortcutButtons
                        } label: {
                            Text("Fill In").frame(minHeight: 32)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("aura.place.fill")
                    }
                }
                if let savedNote {
                    Text(savedNote).font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }

        private var chosenText: String {
            AuraLabels.places(places, direction: direction)
                ?? String(localized: "Nothing marked yet")
        }

        /// A tap on the figure: on an area, marks it and shows its finer parts, or unmarks it;
        /// zoomed in, marks or unmarks a finer part.
        private func tapped(part: String, side: String) {
            guard
                let place = BodyMap.place(
                    tappedPart: part, side: side, zoomedInto: zoom, catalogue: catalogue)
            else { return }
            let isArea = catalogue.clinicalArea(of: place.part) == place.part
            if BodyMarking.isMarked(place, in: places, catalogue: catalogue) {
                places = BodyMarking.unmarking(place, in: places, catalogue: catalogue)
                if isArea && zoom == place { zoom = nil }
            } else {
                places = BodyMarking.marking(place, in: places, catalogue: catalogue)
                if isArea { zoom = place }
            }
        }

        /// The zoomed area as one choice; on, it replaces its finer parts on that side.
        private func wholeAreaBinding(_ area: BodyPlace) -> Binding<Bool> {
            Binding(
                get: { places.contains(area) },
                set: { on in
                    places = BodyMarking.unmarking(area, in: places, catalogue: catalogue)
                    if on { places = BodyMarking.marking(area, in: places, catalogue: catalogue) }
                })
        }

        // MARK: Fill in

        private var hasShortcuts: Bool {
            shortcuts.lastTime != nil || shortcuts.usual != nil || shortcuts.saveUsual != nil
        }

        @ViewBuilder private var shortcutSection: some View {
            if hasShortcuts {
                Section {
                    shortcutButtons
                    if let savedNote { Text(savedNote).font(.footnote) }
                } header: {
                    Text("Fill In")
                }
            }
        }

        @ViewBuilder private var shortcutButtons: some View {
            if let last = shortcuts.lastTime {
                Button("Same as Last Time") {
                    places = last.places
                    direction = last.direction
                }
                .accessibilityIdentifier("aura.place.lastTime")
            }
            if let usual = shortcuts.usual {
                Button("This Type's Usual Pattern") {
                    places = usual.places
                    direction = usual.direction
                }
                .accessibilityIdentifier("aura.place.usual")
            }
            if let save = shortcuts.saveUsual, let name = shortcuts.typeName {
                Button("Save as Usual Pattern for \(name)") {
                    Task {
                        let saved = await save(places, direction)
                        savedNote =
                            saved
                            ? String(localized: "Saved as the usual pattern for \(name).")
                            : String(
                                localized:
                                    "This could not be saved. Nothing was changed. Try again.")
                    }
                }
                .disabled(places.isEmpty && direction == nil)
                .accessibilityIdentifier("aura.place.saveUsual")
            }
        }

        // MARK: Direction

        private var directionSection: some View {
            Section {
                Picker("Which Way", selection: $direction) {
                    Text("Not Seen").tag(String?.none)
                    Text(AuraLabels.text("direction.left")).tag(Optional(BodyPlace.left))
                    Text(AuraLabels.text("direction.right")).tag(Optional(BodyPlace.right))
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .accessibilityIdentifier("aura.place.direction")
            } header: {
                Text("Which Way")
            } footer: {
                Text("Their left and right, as the person sees it.")
            }
        }

        // MARK: Tongue

        private var tongueSection: some View {
            Section("Where on the Tongue") {
                toggleRow(BodyPlace(part: "body.tongue_tip"))
                toggleRow(BodyPlace(part: "body.tongue", side: BodyPlace.left))
                toggleRow(BodyPlace(part: "body.tongue", side: BodyPlace.right))
            }
        }

        // MARK: Places

        @ViewBuilder private var placeSections: some View {
            if !places.isEmpty {
                Section("Chosen") {
                    ForEach(BodyPlace.labels(places, { AuraLabels.text($0) }), id: \.self) {
                        Text($0)
                    }
                }
            }
            Section {
                Text("Marking an area is enough. A finer part, if known, replaces it.")
                    .font(.footnote)
            }
            Section {
                ForEach(catalogue.bodyGroups, id: \.code) { group in
                    groupRow(group)
                }
                toggleRow(BodyPlace(part: "body.whole_body"))
            } header: {
                Text("Quick Choices")
            } footer: {
                Text("Marks each area on that side. Change any of them afterwards.")
            }
            ForEach(catalogue.bodyAreas, id: \.code) { area in
                Section {
                    sidedRow(code: area.code, sides: area.sides)
                    DisclosureGroup("More Precise") {
                        ForEach(area.parts, id: \.self) { code in
                            sidedRow(code: code, sides: catalogue.sideKind(of: code))
                        }
                    }
                    .accessibilityIdentifier("aura.place.more.\(area.code)")
                }
            }
        }

        /// An area or part with sides gets Left and Right (and Side Not Seen for a pair); one with
        /// no side is one choice.
        @ViewBuilder private func sidedRow(code: String, sides: BodySideKind) -> some View {
            if sides.hasSide {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AuraLabels.text(code))
                    HStack(spacing: 8) {
                        sideButton(BodyPlace(part: code, side: BodyPlace.left), "Left")
                        sideButton(BodyPlace(part: code, side: BodyPlace.right), "Right")
                        if sides == .paired {
                            sideButton(BodyPlace(part: code), "Side Not Seen")
                        }
                    }
                }
            } else {
                toggleRow(BodyPlace(part: code))
            }
        }

        private func groupRow(_ group: BodyGroup) -> some View {
            VStack(alignment: .leading, spacing: 6) {
                Text(AuraLabels.text(group.code))
                HStack(spacing: 8) {
                    ForEach([BodyPlace.left, BodyPlace.right], id: \.self) { side in
                        let word = side == BodyPlace.left ? "Left" : "Right"
                        Toggle(
                            isOn: Binding(
                                get: {
                                    group.areas.allSatisfy {
                                        BodyMarking.isMarked(
                                            BodyPlace(part: $0, side: side), in: places,
                                            catalogue: catalogue)
                                    }
                                },
                                set: {
                                    places = BodyMarking.settingGroup(
                                        group, side: side, on: $0, in: places,
                                        catalogue: catalogue)
                                })
                        ) {
                            Text(LocalizedStringKey(word)).frame(minWidth: 44, minHeight: 32)
                        }
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                        .accessibilityLabel(
                            Text(
                                "\(AuraLabels.text(group.code)), \(String(localized: String.LocalizationValue(word)))"
                            )
                        )
                        .accessibilityIdentifier("aura.place.group.\(group.code).\(side)")
                    }
                }
            }
        }

        private func sideButton(_ place: BodyPlace, _ title: LocalizedStringKey) -> some View {
            Toggle(isOn: binding(place)) {
                Text(title).frame(minWidth: 44, minHeight: 32)
            }
            .toggleStyle(.button)
            .buttonStyle(.bordered)
            .accessibilityLabel(
                Text(
                    place.side == nil
                        ? "\(AuraLabels.text(place.part)), \(String(localized: "Side Not Seen"))"
                        : place.label({ AuraLabels.text($0) }))
            )
            .accessibilityIdentifier("aura.place.\(place.part).\(place.side ?? "none")")
        }

        private func binding(_ place: BodyPlace) -> Binding<Bool> {
            Binding(
                get: { BodyMarking.isMarked(place, in: places, catalogue: catalogue) },
                set: { on in
                    places =
                        on
                        ? BodyMarking.marking(place, in: places, catalogue: catalogue)
                        : BodyMarking.unmarking(place, in: places, catalogue: catalogue)
                })
        }

        private func toggleRow(_ place: BodyPlace) -> some View {
            Toggle(place.label({ AuraLabels.text($0) }), isOn: binding(place))
                .accessibilityIdentifier("aura.place.\(place.part).\(place.side ?? "none")")
        }
    }

#endif
