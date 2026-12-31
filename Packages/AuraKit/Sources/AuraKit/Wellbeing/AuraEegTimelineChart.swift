// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import Charts
    import SwiftUI

    /// The drawn timeline of an EEG session (N12d D11, rules.md#eeg-diary 8), after History's and
    /// the editor's timelines: one bar per entry along the hours, a colour per group, moments as
    /// marks, seizures and "Felt Something Unusual" in red, doses as squares on their own row.
    /// Overlapping entries sit on separate lanes. Drawn the same on the screen and in the R-4
    /// report; on the screen a tap opens the entry. The list beside it reads the same for
    /// VoiceOver.
    struct AuraEegTimelineChart: View {
        struct Input {
            var session: EegSession
            var entries: [EegActivity]
            var doses: [DoseLog]
            var nowMs: Int64
            var catalogue: Catalogue?
        }

        let input: Input
        /// Seconds shown at once; nil shows the whole session.
        let visibleSeconds: Double?
        let onSelect: (@MainActor (String) -> Void)?
        /// Where the person tapped; the screen holds it, so the chart has no state of its own.
        let selected: Binding<Date?>?

        /// Nonisolated so the report, which is built off the main actor, can draw the chart.
        nonisolated init(
            input: Input, visibleSeconds: Double? = nil,
            onSelect: (@MainActor (String) -> Void)? = nil,
            selected: Binding<Date?>? = nil
        ) {
            self.input = input
            self.visibleSeconds = visibleSeconds
            self.onSelect = onSelect
            self.selected = selected
        }

        private static let doseRow = "doses"

        private var selection: Binding<Date?> { selected ?? .constant(nil) }

        private var bars: [EegDiary.Bar] {
            EegDiary.timeline(
                entries: input.entries, session: input.session, nowMs: input.nowMs,
                momentCodes: input.catalogue.map(EegDiary.momentCodes) ?? [])
        }

        private var startDate: Date { Self.date(input.session.startMs) }
        private var endDate: Date {
            let end =
                input.session.isActive ? input.nowMs : (input.session.actualEndMs ?? input.nowMs)
            return Self.date(max(end, input.session.startMs + 60_000))
        }

        var body: some View {
            let bars = self.bars
            let lanes = (bars.map(\.lane).max() ?? 0) + 1
            VStack(alignment: .leading, spacing: 8) {
                chart(bars, lanes: lanes)
                legend
            }
        }

        /// The key under the chart: it wraps onto more lines rather than clip any words.
        private var legend: some View {
            AuraFlowLayout(spacing: 12, lineSpacing: 4) {
                ForEach(Array(zip(styleDomain, styleRange).enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 4) {
                        Image(
                            systemName: item.0 == String(localized: "Dose")
                                ? "square.fill" : "circle.fill"
                        )
                        .font(.caption2)
                        .foregroundStyle(item.1)
                        .accessibilityHidden(true)
                        Text(verbatim: item.0)
                            .font(.caption)
                            .foregroundStyle(Color.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityHidden(true)
        }

        private func chart(_ bars: [EegDiary.Bar], lanes: Int) -> some View {
            Chart {
                ForEach(bars, id: \.id) { bar in
                    if bar.isMark {
                        PointMark(
                            x: .value("Time", Self.date(bar.startMs)),
                            y: .value("Row", Self.lane(bar.lane))
                        )
                        .symbol(bar.kind == EegActivity.activity ? .diamond : .triangle)
                        .symbolSize(90)
                        .foregroundStyle(by: .value("Kind", kindName(bar)))
                    } else {
                        RectangleMark(
                            xStart: .value("Start", Self.date(bar.startMs)),
                            xEnd: .value("End", Self.date(max(bar.endMs, bar.startMs + 60_000))),
                            y: .value("Row", Self.lane(bar.lane)), height: .ratio(0.7)
                        )
                        .foregroundStyle(by: .value("Kind", kindName(bar)))
                        .opacity(bar.endGiven ? 1 : 0.55)
                    }
                }
                ForEach(input.doses, id: \.id) { dose in
                    PointMark(
                        x: .value("Time", Self.date(dose.takenAtMs)),
                        y: .value("Row", Self.doseRow)
                    )
                    .symbol(.square)
                    .symbolSize(70)
                    .foregroundStyle(by: .value("Kind", String(localized: "Dose")))
                }
            }
            .chartForegroundStyleScale(domain: styleDomain, range: styleRange)
            .chartYScale(
                domain: (0..<lanes).map(Self.lane) + (input.doses.isEmpty ? [] : [Self.doseRow])
            )
            .chartYAxis(.hidden)
            .chartXScale(domain: startDate...endDate)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .chartLegend(.hidden)
            .modifier(Scrolling(visibleSeconds: visibleSeconds, end: endDate))
            .chartXSelection(value: selection)
            .onChange(of: selection.wrappedValue) { _, date in
                guard let date, let onSelect else { return }
                if let id = hit(date, bars: bars) { onSelect(id) }
                selection.wrappedValue = nil
            }
            .frame(minHeight: CGFloat(60 + 30 * (lanes + (input.doses.isEmpty ? 0 : 1))))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("Timeline with \(bars.count) entries. The list below reads them.")
            )
            .accessibilityIdentifier("aura.eeg.timeline")
        }

        /// Shows part of the session and scrolls, starting at its end.
        private struct Scrolling: ViewModifier {
            let visibleSeconds: Double?
            let end: Date

            func body(content: Content) -> some View {
                if let visibleSeconds {
                    content
                        .chartScrollableAxes(.horizontal)
                        .chartXVisibleDomain(length: visibleSeconds)
                        .chartScrollPosition(initialX: end.addingTimeInterval(-visibleSeconds))
                } else {
                    content
                }
            }
        }

        /// The entry under a tap: a bar that holds the moment (the shortest), else the nearest
        /// mark within a small part of the time shown.
        private func hit(_ date: Date, bars: [EegDiary.Bar]) -> String? {
            let ms = Int64(date.timeIntervalSince1970 * 1000)
            let span = Double(Int64(endDate.timeIntervalSince(startDate) * 1000))
            let tolerance = Int64((visibleSeconds.map { $0 * 1000 } ?? span) * 0.03)
            if let bar = bars.filter({ !$0.isMark && $0.startMs <= ms && ms <= $0.endMs })
                .min(by: { ($0.endMs - $0.startMs) < ($1.endMs - $1.startMs) })
            {
                return bar.id
            }
            return bars.filter(\.isMark)
                .map { ($0.id, abs($0.startMs - ms)) }
                .filter { $0.1 <= tolerance }
                .min { $0.1 < $1.1 }?.0
        }

        // MARK: Colours, one per group, red for what was felt and seizures

        private func kindName(_ bar: EegDiary.Bar) -> String {
            switch bar.kind {
            case EegActivity.event: String(localized: "Felt Something Unusual")
            case EegActivity.seizureReference: String(localized: "Seizure")
            default:
                group(of: bar.id).map { AuraLabels.text($0) } ?? String(localized: "Other")
            }
        }

        private func group(of id: String) -> String? {
            guard let entry = input.entries.first(where: { $0.id == id }),
                let code = entry.activityCode
            else { return "eeg_group.other" }
            return input.catalogue?.eegActivities.first { $0.code == code }?.group
                ?? "eeg_group.other"
        }

        private var styleDomain: [String] {
            (input.catalogue?.eegActivityGroups ?? []).map { AuraLabels.text($0) } + [
                String(localized: "Felt Something Unusual"), String(localized: "Seizure"),
                String(localized: "Dose"),
            ]
        }

        private var styleRange: [Color] {
            let groups: [Color] = [.indigo, .teal, .green, .orange, .purple]
            let count = input.catalogue?.eegActivityGroups.count ?? 0
            return (0..<count).map { groups[$0 % groups.count] } + [.red, .red, .blue]
        }

        static func groupColor(_ group: String, catalogue: Catalogue?) -> Color {
            let groups: [Color] = [.indigo, .teal, .green, .orange, .purple]
            let index = catalogue?.eegActivityGroups.firstIndex(of: group) ?? 4
            return groups[index % groups.count]
        }

        private static func lane(_ lane: Int) -> String { "lane\(lane)" }

        static func date(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
    }
#endif
