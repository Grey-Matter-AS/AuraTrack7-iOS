// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// Lays its items out in rows, wrapping to the next row when one does not fit, so a chart's
/// key never clips or leaves the screen at any text size.
struct AuraFlowLayout: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = rows(subviews, width: width)
        let height =
            rows.map { $0.height }.reduce(0, +) + lineSpacing * CGFloat(max(0, rows.count - 1))
        let widest = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? widest, height: height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(
                    ProposedViewSize(width: bounds.width, height: nil))
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(width: size.width, height: size.height))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    /// Items too wide for a row on their own are given the whole width and wrap their text.
    private func rows(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width && !current.items.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width =
                current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append(index)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

#if os(iOS)
    /// Pinch to zoom a chart along its time axis (N8c follow-up, 2026-12-30): every chart on
    /// screen zooms, scrolls when zoomed in, has a Show All button to go back, and offers zoom
    /// to VoiceOver as an action. `scale` is 1 for everything shown.
    struct AuraChartZoom: ViewModifier {
        @Binding var scale: Double
        var maxScale: Double = 12
        var identifier: String
        @State private var pinchStart: Double?

        func body(content: Content) -> some View {
            VStack(alignment: .trailing, spacing: 6) {
                content
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let start = pinchStart ?? scale
                                pinchStart = start
                                scale = min(maxScale, max(1, start * value.magnification))
                            }
                            .onEnded { _ in pinchStart = nil }
                    )
                    .accessibilityZoomAction { action in
                        switch action.direction {
                        case .zoomIn: scale = min(maxScale, scale * 2)
                        case .zoomOut: scale = max(1, scale / 2)
                        @unknown default: break
                        }
                    }
                if scale > 1.01 {
                    Button {
                        withAnimation { scale = 1 }
                    } label: {
                        Label("Show All", systemImage: "arrow.down.right.and.arrow.up.left")
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("\(identifier).showAll")
                } else {
                    Text("Pinch to zoom in.")
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    extension View {
        func auraChartZoom(_ scale: Binding<Double>, maxScale: Double = 12, identifier: String)
            -> some View
        {
            modifier(AuraChartZoom(scale: scale, maxScale: maxScale, identifier: identifier))
        }
    }
#endif
