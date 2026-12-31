// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import AuraModel
import Foundation
import SwiftUI

/// A body figure drawn flat (N8c): its outline from the front, the back and the face, as the
/// build tool traced it (`figure_N-outline.json`). Points run 0…1 across a square, y down; each
/// shape is filled even-odd. Used where 3D is not wanted: the figure choice, the still picture
/// of how a seizure spread, the History heat map and the report's body page (as vectors).
public struct AuraBodyOutline: Sendable, Decodable {
    public struct Shape: Sendable, Decodable {
        public let part: String
        public let side: String
        public let paths: [[[Double]]]
    }

    public struct View: Sendable, Decodable {
        public let view: String
        public let parts: [Shape]
        public let areas: [Shape]
        public let silhouette: [[[Double]]]
    }

    public let figure: String
    public let views: [View]

    public func view(_ name: String) -> View? { views.first { $0.view == name } }

    /// Reads a figure's outline; `nil` when the app carries no figures or the file is broken.
    public static func load(_ figure: String, from figures: AuraBodyFigures?) -> AuraBodyOutline? {
        guard let url = figures?.outline(figure), let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(AuraBodyOutline.self, from: data)
    }
}

extension AuraBodyOutline.View {
    /// The box (0…1) the silhouette fills, for drawing it as large as it fits.
    var bounds: CGRect {
        var minX = 1.0
        var minY = 1.0
        var maxX = 0.0
        var maxY = 0.0
        for path in silhouette {
            for point in path where point.count == 2 {
                minX = min(minX, point[0])
                minY = min(minY, point[1])
                maxX = max(maxX, point[0])
                maxY = max(maxY, point[1])
            }
        }
        guard maxX > minX, maxY > minY else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Where a clinical area on one side sits (0…1): the middle of its largest shape. The side
    /// is ignored for an area drawn without one.
    func centre(of place: BodyPlace) -> CGPoint? {
        let shapes = areas.filter {
            $0.part == place.part && (place.side == nil || $0.side == place.side)
        }
        let paths = shapes.flatMap(\.paths).filter { !$0.isEmpty }
        guard let largest = paths.max(by: { $0.count < $1.count }) else { return nil }
        let points = largest.filter { $0.count == 2 }
        guard !points.isEmpty else { return nil }
        let x = points.map { $0[0] }.reduce(0, +) / Double(points.count)
        let y = points.map { $0[1] }.reduce(0, +) / Double(points.count)
        return CGPoint(x: x, y: y)
    }
}

/// One view of a flat figure: areas filled by `fill` (or the plain figure), thin lines between
/// them, and optionally numbered steps joined by arrows (how a seizure spread).
struct AuraBodyOutlineView: View {
    let view: AuraBodyOutline.View
    /// The colour of a clinical area on one side; `nil` draws it plain.
    var fill: (_ area: String, _ side: String) -> AuraBodyColours.RGB? = { _, _ in nil }
    /// Numbered steps (1, 2, …) at these areas, joined by arrows in order.
    var steps: [BodyPlace] = []
    var lineColour: Color = .white

    var body: some View {
        Canvas { context, size in
            let box = view.bounds
            let scale = min(size.width / box.width, size.height / box.height)
            let offset = CGPoint(
                x: (size.width - box.width * scale) / 2 - box.minX * scale,
                y: (size.height - box.height * scale) / 2 - box.minY * scale)
            func point(_ p: [Double]) -> CGPoint {
                CGPoint(x: p[0] * scale + offset.x, y: p[1] * scale + offset.y)
            }
            func path(_ paths: [[[Double]]]) -> Path {
                var path = Path()
                for ring in paths where ring.count > 2 {
                    path.move(to: point(ring[0]))
                    for p in ring.dropFirst() where p.count == 2 { path.addLine(to: point(p)) }
                    path.closeSubpath()
                }
                return path
            }
            let style = FillStyle(eoFill: true, antialiased: true)
            context.fill(
                path(view.silhouette), with: .color(AuraBodyColours.plain.color), style: style)
            for shape in view.areas {
                let colour = fill(shape.part, shape.side) ?? AuraBodyColours.plain
                let outline = path(shape.paths)
                context.fill(outline, with: .color(colour.color), style: style)
                context.stroke(outline, with: .color(lineColour), lineWidth: 0.75)
            }
            // The path: arrows between steps, then the numbered dots over them.
            let centres = steps.map { view.centre(of: $0).map { point([$0.x, $0.y]) } }
            let radius = max(9, min(size.width, size.height) * 0.035)
            for (from, to) in zip(centres, centres.dropFirst()) {
                guard let from, let to else { continue }
                arrow(&context, from: from, to: to, radius: radius)
            }
            for (index, centre) in centres.enumerated() {
                guard let centre else { continue }
                let dot = Path(
                    ellipseIn: CGRect(
                        x: centre.x - radius, y: centre.y - radius, width: radius * 2,
                        height: radius * 2))
                context.fill(dot, with: .color(Color(white: 0.12)))
                context.stroke(dot, with: .color(.white), lineWidth: 1.5)
                context.draw(
                    Text(verbatim: "\(index + 1)")
                        .font(.system(size: radius * 1.1, weight: .bold))
                        .foregroundStyle(.white),
                    at: centre)
            }
        }
    }

    private func arrow(
        _ context: inout GraphicsContext, from: CGPoint, to: CGPoint, radius: CGFloat
    ) {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > radius * 2.4 else { return }
        let ux = dx / length
        let uy = dy / length
        let start = CGPoint(x: from.x + ux * radius * 1.2, y: from.y + uy * radius * 1.2)
        let end = CGPoint(x: to.x - ux * radius * 1.2, y: to.y - uy * radius * 1.2)
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        context.stroke(
            line, with: .color(Color(white: 0.12)),
            style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        let head = radius * 0.9
        var tip = Path()
        tip.move(to: end)
        tip.addLine(
            to: CGPoint(
                x: end.x - ux * head - uy * head * 0.6, y: end.y - uy * head + ux * head * 0.6))
        tip.addLine(
            to: CGPoint(
                x: end.x - ux * head + uy * head * 0.6, y: end.y - uy * head - ux * head * 0.6))
        tip.closeSubpath()
        context.fill(tip, with: .color(Color(white: 0.12)))
    }
}
