// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import Charts
    import SwiftUI

    /// One piece of a report page. The renderer measures each block at the page's width and fills
    /// pages from the top; a heading keeps with the block after it, so it never ends a page.
    struct AuraReportBlock: Identifiable {
        let id: Int
        let keepWithNext: Bool
        let view: AnyView
    }

    /// Collects the blocks of one report in order.
    struct AuraReportBlocks {
        private(set) var all: [AuraReportBlock] = []

        mutating func add<Content: View>(keepWithNext: Bool = false, _ content: Content) {
            all.append(
                AuraReportBlock(id: all.count, keepWithNext: keepWithNext, view: AnyView(content)))
        }

        mutating func heading(_ text: String) {
            add(keepWithNext: true, AuraReportHeading(text: text))
        }

        mutating func subheading(_ text: String) {
            add(keepWithNext: true, AuraReportSubheading(text: text))
        }

        mutating func line(_ text: String, bold: Bool = false) {
            add(AuraReportLine(text: text, bold: bold))
        }

        /// A small table: the header keeps with the first row; every row is its own block, so a
        /// long table runs on over pages.
        mutating func table(_ columns: [String], widths: [CGFloat], rows: [[String]]) {
            add(
                keepWithNext: !rows.isEmpty,
                AuraReportRow(cells: columns, widths: widths, header: true))
            for row in rows { add(AuraReportRow(cells: row, widths: widths, header: false)) }
        }
    }

    // MARK: The pieces, all in black on white (the report is printed)

    struct AuraReportHeading: View {
        let text: String
        var body: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: text).font(.system(size: 13, weight: .semibold))
                Rectangle().fill(Color.black.opacity(0.6)).frame(height: 1)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    struct AuraReportSubheading: View {
        let text: String
        var body: some View {
            Text(verbatim: text).font(.system(size: 10.5, weight: .semibold))
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    struct AuraReportLine: View {
        let text: String
        var bold = false
        var body: some View {
            Text(verbatim: text).font(.system(size: 9.5, weight: bold ? .semibold : .regular))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    extension EnvironmentValues {
        /// The width of a report page's text, so table columns are exact.
        @Entry var auraReportWidth: CGFloat = 515
    }

    /// A table row; `widths` are shares of the line (they add up to 1).
    struct AuraReportRow: View {
        let cells: [String]
        let widths: [CGFloat]
        let header: Bool
        @Environment(\.auraReportWidth) private var width

        var body: some View {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                    Text(verbatim: cell)
                        .font(.system(size: 9, weight: header ? .semibold : .regular))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, 4)
                        .frame(width: width * share(index), alignment: .topLeading)
                }
            }
            .padding(.vertical, 1.5)
            .frame(width: width, alignment: .leading)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.black.opacity(header ? 0.6 : 0.15)).frame(height: 0.5)
            }
        }

        private func share(_ index: Int) -> CGFloat {
            index < widths.count ? widths[index] : 0
        }
    }

    /// Two columns of "label: value", for the at-a-glance numbers.
    struct AuraReportFacts: View {
        let facts: [(String, String)]

        var body: some View {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                ForEach(Array(stride(from: 0, to: facts.count, by: 2)), id: \.self) { index in
                    GridRow {
                        fact(facts[index])
                        if index + 1 < facts.count { fact(facts[index + 1]) } else { Color.clear }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        private func fact(_ fact: (String, String)) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: fact.0).font(.system(size: 8.5))
                Text(verbatim: fact.1).font(.system(size: 12, weight: .semibold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Bars of counts (seizures per day, week or month; by time of day). Drawn with Swift Charts.
    struct AuraReportBars: View {
        let bars: [(label: String, count: Int)]
        var height: CGFloat = 110

        var body: some View {
            Chart {
                ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                    BarMark(x: .value("", bar.label), y: .value("", bar.count))
                        .foregroundStyle(Color(red: 0.12, green: 0.25, blue: 0.55))
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Color.black.opacity(0.15))
                    AxisValueLabel().font(.system(size: 7)).foregroundStyle(Color.black)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 8)) { _ in
                    AxisValueLabel().font(.system(size: 7)).foregroundStyle(Color.black)
                }
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
        }
    }
#endif
