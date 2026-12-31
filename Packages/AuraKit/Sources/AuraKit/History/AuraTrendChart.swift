// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import Charts
    import SwiftUI

    /// Seizures over time (F-402): a bar per day, week or month with its count, long seizures
    /// marked, the average and the upper limit, tap or drag to read a bar, and the same numbers as
    /// a table (docs/spec/history.md#bars).
    struct AuraTrendChart: View {
        let model: AuraAppModel
        @State private var period = History.Period(
            view: .trend, today: auraToday(), zone: .current)
        @State private var selectedDay: String?
        @State private var showAverage = true
        @State private var showLimit = false
        @State private var showTable = false
        /// Pinch zoom: 1 shows every bar of the period.
        @State private var zoom = 1.0

        var body: some View {
            let size = History.barSize(days: period.span)
            let bars = History.bars(
                model.historyEntries, fromMs: period.fromMs, toMs: period.toMs, size: size,
                plan: model.plan, zone: .current)
            let total = bars.reduce(0) { $0 + $1.count }
            let long = bars.reduce(0) { $0 + $1.long }
            let lines = History.lines(counts: bars.map(\.count))
            AuraPeriodControls(period: $period, identifier: "aura.trend") {
                selectedDay = nil
                zoom = 1
            }
            Section {
                Text("\(total) seizures, \(long) long").font(.headline)
                    .accessibilityIdentifier("aura.trend.summary")
                chart(bars, size: size, lines: lines)
                    .frame(height: 220)
                    // One element for VoiceOver, with the audio graph; the table has the numbers.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(title(size)))
                    .accessibilityChartDescriptor(
                        AuraTrendDescriptor(bars: bars, size: size, title: title(size))
                    )
                    .accessibilityIdentifier("aura.trend.chart")
                    .auraChartZoom(
                        $zoom, maxScale: max(1, Double(bars.count) / 5), identifier: "aura.trend")
                Text(readout(bars, size: size))
                    .accessibilityIdentifier("aura.trend.readout")
                legend(size: size, lines: lines)
            }
            Section {
                Toggle("Average Line", isOn: $showAverage)
                Toggle("Upper Limit", isOn: $showLimit)
                    .accessibilityIdentifier("aura.trend.limitSwitch")
                if showLimit {
                    Text(
                        "The upper limit is the average plus three times its square root. A bar above it is unusual compared with the rest of this period. At least 7 bars are needed."
                    )
                    .font(.callout)
                }
            }
            Section {
                DisclosureGroup("Show as Table", isExpanded: $showTable) {
                    table(bars, size: size, total: total, long: long)
                }
                .accessibilityIdentifier("aura.trend.table")
            }
        }

        private func title(_ size: History.BarSize) -> String {
            switch size {
            case .day: String(localized: "Seizures per day")
            case .week: String(localized: "Seizures per week")
            case .month: String(localized: "Seizures per month")
            }
        }

        @ViewBuilder
        private func chart(
            _ bars: [History.Bar], size: History.BarSize,
            lines: (average: Double?, limit: Double?)
        ) -> some View {
            // Zoomed in, fewer bars show at once and the chart scrolls; at least five show.
            let visible = min(bars.count, max(5, Int((Double(bars.count) / zoom).rounded(.up))))
            let every = max(1, Int((Double(visible) / 7).rounded(.up)))
            let labelled = bars.enumerated().filter { $0.offset % every == 0 }.map(\.element.day)
            Chart {
                ForEach(bars, id: \.day) { bar in
                    BarMark(
                        x: .value("When", bar.day),
                        y: .value("Seizures", bar.count - bar.long)
                    )
                    .foregroundStyle(by: .value("Kind", String(localized: "Seizures")))
                    BarMark(x: .value("When", bar.day), y: .value("Seizures", bar.long))
                        .foregroundStyle(by: .value("Kind", String(localized: "Long")))
                }
                if showAverage, let average = lines.average {
                    RuleMark(y: .value("Average", average))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .foregroundStyle(.primary)
                }
                if showLimit, let limit = lines.limit {
                    RuleMark(y: .value("Upper Limit", limit))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [2, 3]))
                        .foregroundStyle(.red)
                }
                // A medicine change: a line at the bar it falls in.
                ForEach(changeBars(bars, size: size), id: \.self) { day in
                    RuleMark(x: .value("When", day))
                        .lineStyle(StrokeStyle(lineWidth: 2, dash: [3, 3]))
                        .foregroundStyle(.purple)
                }
                if let selectedDay {
                    RuleMark(x: .value("When", selectedDay))
                        .foregroundStyle(.secondary.opacity(0.4))
                }
            }
            .chartForegroundStyleScale([
                String(localized: "Seizures"): Color.blue, String(localized: "Long"): Color.orange,
            ])
            .chartLegend(.hidden)
            // A tap on a bar reads it out.
            .chartGesture { proxy in
                SpatialTapGesture().onEnded { value in
                    let day: String? = proxy.value(atX: value.location.x)
                    selectedDay = day == selectedDay ? nil : day
                }
            }
            // About seven labels under the bars, whatever their number.
            .chartXAxis {
                AxisMarks(values: bars.map(\.day)) { value in
                    if let day = value.as(String.self), labelled.contains(day) {
                        AxisTick()
                        AxisValueLabel(collisionResolution: .disabled) {
                            Text(verbatim: Self.short(day, size: size))
                        }
                    }
                }
            }
            // Counts are whole numbers.
            .chartYAxis {
                AxisMarks(values: Self.countTicks(bars.map(\.count).max() ?? 0)) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartYScale(domain: 0...max(1, Double(bars.map(\.count).max() ?? 0), lines.limit ?? 0))
            .modifier(
                AuraBarScrolling(
                    visible: visible, total: bars.count,
                    lastStart: bars.count > visible ? bars[bars.count - visible].day : nil))
        }

        /// The bars that hold a medicine change (not the baseline of an import).
        private func changeBars(_ bars: [History.Bar], size: History.BarSize) -> [String] {
            let shown = Set(bars.map(\.day))
            let days = model.medicationChanges.filter { !$0.isBaseline }.map {
                History.barStart(
                    LocalDates.dateKey(ms: $0.effectiveAtMs, zone: .current), size: size,
                    zone: .current)
            }
            return Array(Set(days).intersection(shown)).sorted()
        }

        private func legend(size: History.BarSize, lines: (average: Double?, limit: Double?))
            -> some View
        {
            VStack(alignment: .leading, spacing: 4) {
                if !changeBars(
                    History.bars(
                        model.historyEntries, fromMs: period.fromMs, toMs: period.toMs,
                        size: size, plan: model.plan, zone: .current), size: size
                ).isEmpty {
                    Label("Medication Changed", systemImage: "line.diagonal").foregroundStyle(
                        .purple)
                }
                Label("Seizures", systemImage: "square.fill").foregroundStyle(.blue)
                Label(
                    "Long: \(model.plan.alertMinutes) minutes or more", systemImage: "square.fill"
                )
                .foregroundStyle(.orange)
                if showAverage, let average = lines.average {
                    Text(
                        "Average: \(average, format: .number.precision(.fractionLength(1))) \(unit(size))"
                    )
                }
                if showLimit {
                    if let limit = lines.limit {
                        Text(
                            "Upper limit: \(limit, format: .number.precision(.fractionLength(1))) \(unit(size))"
                        )
                    } else {
                        Text("No upper limit yet. It needs at least 7 bars with some seizures.")
                    }
                }
            }
            .font(.callout)
            .labelStyle(AuraLegendLabelStyle())
            .accessibilityElement(children: .combine)
        }

        private func unit(_ size: History.BarSize) -> String {
            switch size {
            case .day: String(localized: "per day")
            case .week: String(localized: "per week")
            case .month: String(localized: "per month")
            }
        }

        private func readout(_ bars: [History.Bar], size: History.BarSize) -> String {
            guard let selectedDay, let bar = bars.first(where: { $0.day == selectedDay }) else {
                return String(localized: "Tap a bar to read it.")
            }
            return String(
                localized:
                    "\(Self.long(bar.day, size: size)): \(bar.count) seizures, \(bar.long) long")
        }

        private func table(
            _ bars: [History.Bar], size: History.BarSize, total: Int, long: Int
        ) -> some View {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow {
                    Text("When").bold()
                    Text("Seizures").bold().gridColumnAlignment(.trailing)
                    Text("Long").bold().gridColumnAlignment(.trailing)
                }
                ForEach(bars, id: \.day) { bar in
                    GridRow {
                        Text(verbatim: Self.long(bar.day, size: size))
                        Text(verbatim: "\(bar.count)").monospacedDigit()
                        Text(verbatim: "\(bar.long)").monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                GridRow {
                    Text("Total").bold()
                    Text(verbatim: "\(total)").bold().monospacedDigit()
                    Text(verbatim: "\(long)").bold().monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }

        /// Whole-number ticks: every count up to 5, then a step that gives about five.
        static func countTicks(_ most: Int) -> [Int] {
            let top = max(1, most)
            let step = max(1, Int((Double(top) / 5).rounded(.up)))
            return Array(stride(from: 0, through: top, by: step))
        }

        nonisolated static func date(_ day: String) -> Date {
            auraDate(LocalDates.parseDate(day, zone: .current) ?? 0)
        }

        /// Under the axis: "21 Dec", or "Dec 26" for months.
        nonisolated static func short(_ day: String, size: History.BarSize) -> String {
            size == .month
                ? date(day).formatted(.dateTime.month(.abbreviated).year(.twoDigits))
                : date(day).formatted(.dateTime.day().month(.abbreviated))
        }

        /// In the readout and the table: "Mon 21 Dec 2026", "Week of …", "December 2026".
        nonisolated static func long(_ day: String, size: History.BarSize) -> String {
            switch size {
            case .day:
                return date(day).formatted(.dateTime.weekday().day().month().year())
            case .week:
                return String(
                    localized:
                        "Week of \(date(day).formatted(.dateTime.weekday().day().month().year()))")
            case .month:
                return date(day).formatted(.dateTime.month(.wide).year())
            }
        }
    }

    /// Shows `visible` of the bars and scrolls, starting at the latest; all of them when they fit.
    struct AuraBarScrolling: ViewModifier {
        let visible: Int
        let total: Int
        let lastStart: String?

        func body(content: Content) -> some View {
            if visible < total, let lastStart {
                content
                    .chartScrollableAxes(.horizontal)
                    .chartXVisibleDomain(length: visible)
                    .chartScrollPosition(initialX: lastStart)
            } else {
                content
            }
        }
    }

    /// A legend line: the coloured square, then the words in the primary colour.
    struct AuraLegendLabelStyle: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 6) {
                configuration.icon.accessibilityHidden(true)
                configuration.title.foregroundStyle(Color.primary)
            }
        }
    }

    /// The chart for VoiceOver's audio graph.
    struct AuraTrendDescriptor: AXChartDescriptorRepresentable {
        let bars: [History.Bar]
        let size: History.BarSize
        let title: String

        func makeChartDescriptor() -> AXChartDescriptor {
            let most = Double(bars.map(\.count).max() ?? 0)
            let x = AXCategoricalDataAxisDescriptor(
                title: String(localized: "When"),
                categoryOrder: bars.map { AuraTrendChart.long($0.day, size: size) })
            let y = AXNumericDataAxisDescriptor(
                title: String(localized: "Seizures"), range: 0...max(1, most), gridlinePositions: []
            ) { "\(Int($0))" }
            let series = AXDataSeriesDescriptor(
                name: String(localized: "Seizures"), isContinuous: false,
                dataPoints: bars.map {
                    AXDataPoint(
                        x: AuraTrendChart.long($0.day, size: size), y: Double($0.count),
                        label: String(localized: "\($0.long) long"))
                })
            return AXChartDescriptor(
                title: title, summary: nil, xAxis: x, yAxis: y, additionalAxes: [],
                series: [series])
        }
    }
#endif
