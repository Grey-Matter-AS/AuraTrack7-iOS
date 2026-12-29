// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import CoreGraphics
    import SwiftUI

    /// Draws a report as a vector PDF (docs/spec/reports.md#pages): A4, or US Letter in the US and
    /// Canada; light colours whatever the phone's appearance; the blocks measured at the page's
    /// width and laid out from the top, with "Page x of y" at the foot of every page.
    @MainActor
    enum AuraReportRenderer {
        static let margin: CGFloat = 40
        private static let headHeight: CGFloat = 16
        private static let footHeight: CGFloat = 16
        private static let spacing: CGFloat = 4

        /// The paper for the device's region.
        static var pageSize: CGSize {
            let region = Locale.current.region?.identifier ?? ""
            return ["US", "CA"].contains(region)
                ? CGSize(width: 612, height: 792) : CGSize(width: 595.28, height: 841.89)
        }

        /// The report as PDF data.
        static func pdf(_ content: AuraReportContent, pageSize: CGSize = pageSize) -> Data {
            let width = pageSize.width - 2 * margin
            let blocks = content.blocks()
            let heights = blocks.map { measure($0.view, width: width, locale: content.text.locale) }
            let pages = paginate(
                heights: heights, keepWithNext: blocks.map(\.keepWithNext),
                available: pageSize.height - 2 * margin - headHeight - footHeight - 2 * spacing)

            let data = NSMutableData()
            var box = CGRect(origin: .zero, size: pageSize)
            guard let consumer = CGDataConsumer(data: data as CFMutableData),
                let pdf = CGContext(consumer: consumer, mediaBox: &box, nil)
            else { return Data() }
            for (index, range) in pages.enumerated() {
                let page = AuraReportPage(
                    head: content.runningHead,
                    foot: content.text(
                        "rep.page", ["page": "\(index + 1)", "pages": "\(pages.count)"]),
                    blocks: Array(blocks[range]), size: pageSize, margin: margin,
                    headHeight: headHeight, footHeight: footHeight, spacing: spacing)
                let renderer = ImageRenderer(
                    content: styled(page, width: width, locale: content.text.locale))
                renderer.proposedSize = ProposedViewSize(pageSize)
                pdf.beginPDFPage(nil)
                renderer.render { _, draw in draw(pdf) }
                pdf.endPDFPage()
            }
            pdf.closePDF()
            return data as Data
        }

        /// Pages as ranges of blocks. A block that would start a page as a heading moves with the
        /// block after it; a block taller than a page gets a page of its own.
        static func paginate(heights: [CGFloat], keepWithNext: [Bool], available: CGFloat)
            -> [Range<Int>]
        {
            var pages: [Range<Int>] = []
            var start = 0
            var used: CGFloat = 0
            var index = 0
            while index < heights.count {
                let height = heights[index] + (index > start ? spacing : 0)
                var needed = height
                if keepWithNext[index], index + 1 < heights.count {
                    needed += spacing + heights[index + 1]
                }
                if used + needed > available && index > start {
                    pages.append(start..<index)
                    start = index
                    used = 0
                    continue
                }
                used += height
                index += 1
            }
            if start < heights.count || pages.isEmpty { pages.append(start..<heights.count) }
            return pages
        }

        private static func measure(_ view: AnyView, width: CGFloat, locale: Locale) -> CGFloat {
            let renderer = ImageRenderer(
                content: styled(view.frame(width: width), width: width, locale: locale))
            renderer.proposedSize = ProposedViewSize(width: width, height: nil)
            var height: CGFloat = 0
            renderer.render { size, _ in height = size.height }
            return ceil(height)
        }

        private static func styled<Content: View>(_ view: Content, width: CGFloat, locale: Locale)
            -> some View
        {
            view
                .foregroundStyle(Color.black)
                .environment(\.colorScheme, .light)
                .environment(\.locale, locale)
                .environment(\.dynamicTypeSize, .large)
                .environment(\.auraReportWidth, width)
        }
    }

    /// One page: the running head, the blocks, the page number.
    struct AuraReportPage: View {
        let head: String
        let foot: String
        let blocks: [AuraReportBlock]
        let size: CGSize
        let margin: CGFloat
        let headHeight: CGFloat
        let footHeight: CGFloat
        let spacing: CGFloat

        var body: some View {
            VStack(alignment: .leading, spacing: spacing) {
                Text(verbatim: head).font(.system(size: 8)).lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: headHeight, alignment: .topLeading)
                ForEach(blocks) { $0.view }
                Spacer(minLength: 0)
                Text(verbatim: foot).font(.system(size: 8))
                    .frame(maxWidth: .infinity, minHeight: footHeight, alignment: .bottomTrailing)
            }
            .padding(margin)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .background(Color.white)
        }
    }
#endif
