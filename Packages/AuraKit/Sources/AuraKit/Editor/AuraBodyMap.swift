// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import SwiftUI

    /// A drawn body, seen from the front, to tap a place with a finger or Apple Pencil (N8
    /// decision 2). It sets the same codes as the labelled steps beside it, which stay the
    /// accessible way: VoiceOver reads the steps, so the drawing is hidden from it. The person's
    /// left is on the right of the drawing, and the drawing says so.
    struct AuraBodyMap: View {
        let selection: BodyArea?
        let onPick: (BodyArea) -> Void
        @ScaledMetric(relativeTo: .body) private var height: CGFloat = 260

        /// The parts of the drawing in a 1 x 2 box, and the place each one sets.
        struct Zone {
            let rect: CGRect
            let isHead: Bool
            let area: BodyArea
        }

        static let zones: [Zone] = [
            Zone(
                rect: CGRect(x: 0.36, y: 0.02, width: 0.28, height: 0.14), isHead: true,
                area: BodyArea(region: "body.head_and_face")),
            Zone(
                rect: CGRect(x: 0.33, y: 0.18, width: 0.34, height: 0.34), isHead: false,
                area: BodyArea(region: "body.torso", subRegion: "body.torso.front_back")),
            Zone(
                rect: CGRect(x: 0.14, y: 0.19, width: 0.16, height: 0.36), isHead: false,
                area: BodyArea(region: "body.arms", subRegion: "body.arms.right_arm")),
            Zone(
                rect: CGRect(x: 0.70, y: 0.19, width: 0.16, height: 0.36), isHead: false,
                area: BodyArea(region: "body.arms", subRegion: "body.arms.left_arm")),
            Zone(
                rect: CGRect(x: 0.34, y: 0.54, width: 0.15, height: 0.44), isHead: false,
                area: BodyArea(region: "body.legs", subRegion: "body.legs.right_leg")),
            Zone(
                rect: CGRect(x: 0.51, y: 0.54, width: 0.15, height: 0.44), isHead: false,
                area: BodyArea(region: "body.legs", subRegion: "body.legs.left_leg")),
        ]

        var body: some View {
            VStack(spacing: 4) {
                HStack {
                    Text("Their Right").font(.footnote)
                    Spacer()
                    Text("Their Left").font(.footnote)
                }
                Canvas { context, size in
                    for zone in Self.zones {
                        let rect = Self.scaled(zone.rect, in: size)
                        let path =
                            zone.isHead
                            ? Path(ellipseIn: rect)
                            : Path(
                                roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 3)
                        let chosen = isChosen(zone.area)
                        context.fill(
                            path, with: .color(chosen ? .accentColor : .gray.opacity(0.25)))
                        context.stroke(path, with: .color(.primary), lineWidth: chosen ? 3 : 1)
                    }
                }
                .frame(width: height / 2 * 1.2, height: height)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { location in
                    let size = CGSize(width: height / 2 * 1.2, height: height)
                    if let zone = Self.zones.first(where: {
                        Self.scaled($0.rect, in: size).insetBy(dx: -6, dy: -6).contains(location)
                    }) {
                        onPick(zone.area)
                    }
                }
                .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
        }

        /// The drawn zone holds the chosen place when region and side agree.
        private func isChosen(_ area: BodyArea) -> Bool {
            guard let selection, selection.region == area.region else { return false }
            return area.subRegion == nil || selection.subRegion == area.subRegion
        }

        static func scaled(_ unit: CGRect, in size: CGSize) -> CGRect {
            CGRect(
                x: unit.minX * size.width, y: unit.minY * size.height,
                width: unit.width * size.width, height: unit.height * size.height)
        }
    }

    /// Choose a place on the body (F-302): the drawn map, and labelled steps (region, side or
    /// sub-area, part). Either sets the same codes.
    struct AuraBodyAreaPicker: View {
        let title: LocalizedStringKey
        let catalogue: Catalogue
        @State var area: BodyArea?
        let onDone: (BodyArea?) -> Void
        @Environment(\.dismiss) private var dismiss

        private var region: BodyRegion? {
            catalogue.bodyRegions.first { $0.code == area?.region }
        }

        private var subRegion: BodySubRegion? {
            region?.subRegions.first { $0.code == area?.subRegion }
        }

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        AuraBodyMap(selection: area) { picked in area = picked }
                    }
                    Section("Step by Step") {
                        Picker(
                            "Area",
                            selection: Binding(
                                get: { area?.region ?? "" },
                                set: { area = $0.isEmpty ? nil : BodyArea(region: $0) })
                        ) {
                            Text("Not Chosen").tag("")
                            ForEach(catalogue.bodyRegions, id: \.code) {
                                Text(AuraLabels.text($0.code)).tag($0.code)
                            }
                        }
                        .accessibilityIdentifier("aura.area.region")
                        if let region, !region.subRegions.isEmpty {
                            Picker(
                                "Side or Part",
                                selection: Binding(
                                    get: { area?.subRegion ?? "" },
                                    set: {
                                        area?.subRegion = $0.isEmpty ? nil : $0
                                        area?.part = nil
                                    })
                            ) {
                                Text("Not Sure").tag("")
                                ForEach(region.subRegions, id: \.code) {
                                    Text(AuraLabels.text($0.code)).tag($0.code)
                                }
                            }
                            .accessibilityIdentifier("aura.area.sub")
                        }
                        if let subRegion, !subRegion.parts.isEmpty {
                            Picker(
                                "Detail",
                                selection: Binding(
                                    get: { area?.part ?? "" },
                                    set: { area?.part = $0.isEmpty ? nil : $0 })
                            ) {
                                Text("Not Sure").tag("")
                                ForEach(subRegion.parts, id: \.self) {
                                    Text(AuraLabels.text($0)).tag($0)
                                }
                            }
                            .accessibilityIdentifier("aura.area.part")
                        }
                    }
                    if area != nil {
                        Section {
                            Button("Remove the Place", role: .destructive) { area = nil }
                        }
                    }
                }
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            onDone(area)
                            dismiss()
                        }
                        .accessibilityIdentifier("aura.area.done")
                    }
                }
            }
        }
    }
#endif
