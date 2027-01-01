// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import Charts
    import SwiftUI

    /// The timeline over days and weeks (F-315): seizures as circles (one per day, with the count),
    /// between-seizures entries, medicine changes and missed doses; tap a circle to open it. The
    /// list under it says the same in words (docs/spec/history.md#timeline).
    struct AuraHistoryTimeline: View {
        let model: AuraAppModel
        let open: (String) -> Void
        @State private var period = History.Period(
            view: .timeline, today: auraToday(), zone: .current)
        @State private var width: CGFloat = 320
        /// Pinch zoom: 1 shows the whole period.
        @State private var scale = 1.0
        /// The circle under the pointer or a hovering Pencil (N19 S4): it grows a little, so
        /// what a click opens is clear.
        @State private var hovered: String?

        /// The rows of the chart, top to bottom; a seizure in lane 1 sits under lane 0.
        private enum Row {
            static let seizure = 0.0
            static let lane = -0.9
            static let between = -2.2
            static let medication = -3.2
            static let missed = -4.2
        }

        var body: some View {
            let zoom = History.zoom(days: period.span)
            let items = History.timelineItems(
                seizures: model.historyEntries,
                between: model.betweenEntries.map {
                    History.BetweenInput(id: $0.id, atMs: $0.occurredAtMs, code: $0.symptomCode)
                },
                changes: model.medicationChanges.map {
                    History.ChangeInput(
                        id: $0.id, atMs: $0.effectiveAtMs, isBaseline: $0.isBaseline,
                        medicationId: $0.medicationId, name: $0.medicationName, type: $0.type)
                },
                doses: model.doseLogs.map {
                    History.DoseInput(
                        id: $0.id, atMs: $0.takenAtMs, status: $0.status,
                        medicationId: $0.medicationId)
                },
                // Missed doses of the person's own medicines only.
                medications: Dictionary(
                    model.medications.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }),
                fromMs: period.fromMs, toMs: period.toMs)
            let circles = History.circles(
                items.compactMap(\.entry), zoom: zoom, kinds: model.kinds.map(\.key),
                plan: model.plan, zone: .current)
            let lanes = History.lanes(x: circles.map { x($0.atMs) }, radii: circles.map(\.radius))
            AuraPeriodControls(period: $period, identifier: "aura.timeline") { scale = 1 }
            Section {
                chart(items: items, circles: circles, lanes: lanes, zoom: zoom)
                    .frame(height: 90 + 34 * Double(rows(items).count))
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.width
                    } action: {
                        width = $0
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        Text("Timeline with \(items.count) entries. The list below reads them.")
                    )
                    .accessibilityIdentifier("aura.timeline.chart")
                    .auraChartZoom($scale, identifier: "aura.timeline")
                Text(
                    "Circles are seizures, larger for longer ones, with the number on that day. A ring means the end was not recorded. A second ring means a long seizure. Squares are entries between seizures."
                )
                .font(.callout)
            }
            Section {
                if items.isEmpty {
                    Text("Nothing in this period.")
                }
                ForEach(items) { item in
                    if item.kind == .seizure {
                        Button {
                            open(item.id)
                        } label: {
                            Text(verbatim: text(item, zoom: zoom))
                                .frame(
                                    maxWidth: .infinity, minHeight: AuraMetrics.minimumTarget,
                                    alignment: .leading)
                        }
                        .tint(.primary)
                        .accessibilityHint(Text("Opens the seizure."))
                        .accessibilityIdentifier("aura.timeline.item.\(item.id)")
                    } else {
                        Text(verbatim: text(item, zoom: zoom))
                    }
                }
            } header: {
                AuraSectionHeader("In This Period")
            }
        }

        /// Where an instant falls across the plot, in points (for the lanes).
        private func x(_ ms: Int64) -> Double {
            let span = Double(max(1, period.toMs - period.fromMs))
            return Double(ms - period.fromMs) / span * Double(max(1, width - 16)) * scale
        }

        @ViewBuilder
        private func chart(
            items: [History.Item], circles: [History.Circle], lanes: [Int], zoom: History.Zoom
        ) -> some View {
            Chart {
                ForEach(Array(circles.enumerated()), id: \.element.id) { index, circle in
                    PointMark(
                        x: .value("When", auraDate(circle.atMs)),
                        y: .value("Row", lanes[index] == 0 ? Row.seizure : Row.lane)
                    )
                    .symbol {
                        AuraTimelineCircle(circle: circle)
                            .scaleEffect(hovered == circle.first ? 1.25 : 1)
                    }
                }
                ForEach(items.filter { $0.kind != .seizure }) { item in
                    PointMark(
                        x: .value("When", auraDate(item.atMs)),
                        y: .value("Row", row(item.kind))
                    )
                    .symbol(symbol(item.kind))
                    .foregroundStyle(.primary)
                }
            }
            .chartXScale(domain: auraDate(period.fromMs)...auraDate(period.toMs))
            .chartYScale(domain: (rows(items).map(row).min() ?? Row.lane) - 0.8...0.8)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: ticks(zoom)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let date = value.as(Date.self) { Text(verbatim: tick(date, zoom: zoom)) }
                    }
                }
            }
            .modifier(
                AuraTimeScrolling(
                    seconds: Double(period.toMs - period.fromMs) / 1000 / scale,
                    zoomed: scale > 1.01, end: auraDate(period.toMs))
            )
            .chartOverlay { proxy in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in
                        if let id = nearest(
                            at: location, proxy: proxy, circles: circles, lanes: lanes)
                        {
                            open(id)
                        }
                    }
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            hovered = nearest(
                                at: location, proxy: proxy, circles: circles, lanes: lanes)
                        case .ended:
                            hovered = nil
                        }
                    }
            }
        }

        /// The rows below the seizures that have something in them.
        private func rows(_ items: [History.Item]) -> [History.ItemKind] {
            [.between, .medication, .missed].filter { kind in items.contains { $0.kind == kind } }
        }

        private func row(_ kind: History.ItemKind) -> Double {
            switch kind {
            case .seizure: Row.seizure
            case .between: Row.between
            case .medication: Row.medication
            case .missed: Row.missed
            }
        }

        private func symbol(_ kind: History.ItemKind) -> BasicChartSymbolShape {
            switch kind {
            case .between: .square
            case .medication: .triangle
            default: .cross
            }
        }

        /// A tap opens the seizure of the nearest circle it lands on.
        /// The seizure circle at a point (a tap, a click or the pointer), if one is close enough.
        private func nearest(
            at location: CGPoint, proxy: ChartProxy, circles: [History.Circle], lanes: [Int]
        ) -> String? {
            var best: (id: String, distance: Double)?
            for (index, circle) in circles.enumerated() {
                guard
                    let point = proxy.position(
                        for: (auraDate(circle.atMs), lanes[index] == 0 ? Row.seizure : Row.lane))
                else { continue }
                let distance = hypot(point.x - location.x, point.y - location.y)
                if distance <= circle.radius + 8 && distance < (best?.distance ?? .infinity) {
                    best = (circle.first, distance)
                }
            }
            return best?.id
        }

        /// The ticks: hours for a day, each day for a week, about seven labels otherwise.
        private func ticks(_ zoom: History.Zoom) -> [Date] {
            let calendar = Calendar.current
            let first = calendar.startOfDay(for: auraDate(period.fromMs))
            if zoom == .day {
                return [0, 6, 12, 18].compactMap {
                    calendar.date(bySettingHour: $0, minute: 0, second: 0, of: first)
                }
            }
            // About seven labels across what shows: closer together when zoomed in.
            let floor = zoom == .week ? 1 : zoom == .month ? 5 : 14
            let every = max(
                max(1, Int((Double(floor) / scale).rounded(.down))),
                Int((Double(period.days) / 7 / scale).rounded(.up)))
            return stride(from: 0, to: period.days, by: every).compactMap {
                calendar.date(byAdding: .day, value: $0, to: first)
            }
        }

        private func tick(_ date: Date, zoom: History.Zoom) -> String {
            switch zoom {
            case .day: date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)))
            case .week: date.formatted(.dateTime.weekday(.abbreviated).day())
            default: date.formatted(.dateTime.day().month(.abbreviated))
            }
        }

        /// A seizure to the second; the rest to the minute.
        private func text(_ item: History.Item, zoom: History.Zoom) -> String {
            let date = auraDate(item.atMs)
            let when: String =
                switch (zoom == .day, item.kind == .seizure) {
                case (true, true): date.formatted(.dateTime.hour().minute().second())
                case (true, false): date.formatted(date: .omitted, time: .shortened)
                case (false, true):
                    date.formatted(.dateTime.day().month().year().hour().minute().second())
                case (false, false): date.formatted(date: .abbreviated, time: .shortened)
                }
            switch item.kind {
            case .seizure:
                guard let seizure = model.seizures[item.id] else { return when }
                return
                    "\(when) · \(model.name(of: item.id)) · \(AuraSeizureBadges.lengthText(seizure))"
            case .between:
                return String(
                    localized:
                        "\(when) · Between seizures: \(AuraLabels.text(item.code ?? "", custom: model.ownSymptoms))"
                )
            case .medication:
                return "\(when) · \(item.name ?? ""): \(item.change ?? "")"
            case .missed:
                return String(localized: "\(when) · Missed: \(item.name ?? "")")
            }
        }
    }

    /// One circle: its size, its kind's colour, a ring when an end is missing, a second ring when
    /// long, and the number of seizures that day.
    struct AuraTimelineCircle: View {
        let circle: History.Circle

        static let colours: [Color] = [
            .gray, .blue, .orange, .purple, .teal, .pink, .brown, .indigo,
        ]

        var body: some View {
            let colour = Self.colours[max(0, min(Self.colours.count - 1, circle.series - 1))]
            let diameter = circle.radius * 2
            ZStack {
                if circle.open {
                    Circle().strokeBorder(colour, lineWidth: 2)
                } else {
                    Circle().fill(colour.opacity(0.3))
                    Circle().strokeBorder(colour, lineWidth: 1.5)
                }
                if circle.long {
                    Circle().strokeBorder(Color.red, lineWidth: 1.5)
                        .frame(width: diameter + 6, height: diameter + 6)
                }
                Text(verbatim: "\(circle.count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.primary)
            }
            .frame(width: diameter, height: diameter)
        }
    }

    /// Shows part of the period and scrolls, starting at its end; the whole period when not
    /// zoomed in.
    struct AuraTimeScrolling: ViewModifier {
        let seconds: Double
        let zoomed: Bool
        let end: Date

        func body(content: Content) -> some View {
            if zoomed {
                content
                    .chartScrollableAxes(.horizontal)
                    .chartXVisibleDomain(length: seconds)
                    .chartScrollPosition(initialX: end.addingTimeInterval(-seconds))
            } else {
                content
            }
        }
    }
#endif
