// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraRules
    import SwiftUI

    /// The local day today, `YYYY-MM-DD`.
    func auraToday() -> String {
        LocalDates.dateKey(ms: Int64(Date.now.timeIntervalSince1970 * 1000), zone: .current)
    }

    nonisolated func auraDate(_ ms: Int64) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    /// − + ◀ ▶ Today, and a From–To period of one's own: the same for the chart and the timeline
    /// (docs/spec/history.md#period).
    struct AuraPeriodControls: View {
        @Binding var period: History.Period
        let identifier: String
        var onChange: () -> Void = {}
        @State private var ownPeriod = false
        @State private var from = Date.now.addingTimeInterval(-7 * 86_400)
        @State private var to = Date.now

        var body: some View {
            Section {
                // On one line; at large text sizes Today goes under the four buttons.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        steps
                        Spacer(minLength: 0)
                        today
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) { steps }
                        today
                    }
                }
                .tint(.primary)
                Text(verbatim: summary)
                    .font(.headline)
                    .accessibilityIdentifier("\(identifier).period")
                Toggle("Choose From and To", isOn: $ownPeriod)
                    .accessibilityIdentifier("\(identifier).own")
                if ownPeriod {
                    DatePicker("From", selection: $from)
                    DatePicker("To", selection: $to)
                    if to <= from { Text("To must be after From.").bold() }
                }
            }
            .onChange(of: ownPeriod) { apply() }
            .onChange(of: from) { apply() }
            .onChange(of: to) { apply() }
        }

        @ViewBuilder private var steps: some View {
            control("Show a Longer Period", "minus.magnifyingglass", "zoomOut") {
                period.zoomOut()
            }
            .disabled(!period.canZoomOut)
            control("Show a Shorter Period", "plus.magnifyingglass", "zoomIn") {
                period.zoomIn()
            }
            .disabled(!period.canZoomIn)
            control("Earlier", "chevron.left", "earlier") {
                period.move(-1, today: auraToday())
            }
            control("Later", "chevron.right", "later") {
                period.move(1, today: auraToday())
            }
            .disabled(!period.canGoLater(today: auraToday()))
        }

        /// Always tappable (a dimmed button would be hard to read); at today it changes nothing.
        private var today: some View {
            Button("Today") {
                ownPeriod = false
                period.goToday(auraToday())
                onChange()
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("\(identifier).today")
        }

        private var summary: String {
            if period.custom != nil {
                return
                    "\(auraDate(period.fromMs).formatted(date: .abbreviated, time: .shortened)) – \(auraDate(period.toMs).formatted(date: .abbreviated, time: .shortened))"
            }
            return
                "\(auraDate(period.fromMs).formatted(date: .abbreviated, time: .omitted)) – \(auraDate(period.toMs).formatted(date: .abbreviated, time: .omitted))"
        }

        private func apply() {
            if ownPeriod {
                if !period.setCustom(
                    fromMs: Int64(from.timeIntervalSince1970 * 1000),
                    toMs: Int64(to.timeIntervalSince1970 * 1000))
                {
                    period.clearCustom()
                }
            } else {
                period.clearCustom()
            }
            onChange()
        }

        private func control(
            _ title: LocalizedStringKey, _ symbol: String, _ id: String,
            action: @escaping () -> Void
        ) -> some View {
            Button {
                ownPeriod = false
                action()
                onChange()
            } label: {
                Label(title, systemImage: symbol)
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 32, minHeight: 32)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityIdentifier("\(identifier).\(id)")
        }
    }
#endif
