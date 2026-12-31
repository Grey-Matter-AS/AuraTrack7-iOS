// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Flat outlines of a figure for the heat map and the PDF body page (N8c.6), drawn with Core
/// Graphics in the app: for each view, the shape of every visible piece (part and side) and of
/// every visible area and side, plus the figure's silhouette. Made by drawing a picture where each
/// pixel holds the piece in front, then tracing the edges between pieces and straightening them.
/// Coordinates are 0...1 across the view's square, y down (as in SwiftUI and PDF drawing).
public enum Outliner {
    public struct Shape: Codable, Sendable, Equatable {
        public let part: String
        public let side: String
        /// Closed paths, each a list of `[x, y]`; fill with the even-odd rule (holes included).
        public let paths: [[[Float]]]
    }

    public struct ViewOutline: Codable, Sendable {
        public let view: String
        public let parts: [Shape]
        public let areas: [Shape]
        public let silhouette: [[[Float]]]
    }

    public struct FigureOutline: Codable, Sendable {
        public let figure: String
        public let source: String
        public let views: [ViewOutline]
    }

    /// The views drawn flat: the whole figure from the front and back, and the face.
    public static func views(_ figure: Figure) -> [View] {
        let middle = SIMD3<Float>(0, 0.2, 0.4)
        return [
            View(name: "front", turn: 0, centre: middle, halfHeight: 8.6),
            View(name: "back", turn: 180, centre: middle, halfHeight: 8.6),
            View(
                name: "face", turn: 0, centre: figure.joint("head") + SIMD3(0, 0.2, 0.6),
                halfHeight: 1.5),
        ]
    }

    public static func outline(_ pieces: Pieces, size: Int = 1200) -> FigureOutline {
        let keys = pieces.keys
        let views = views(pieces.figure).map { view -> ViewOutline in
            let labels = labelPicture(pieces, keys: keys, view: view, size: size)
            let parts = shapes(labels, size: size) { keys[$0] }
            let areaKeys = Array(Set(keys.map(pieces.area))).sorted()
            let areaIndex = Dictionary(
                uniqueKeysWithValues: areaKeys.enumerated().map { ($1, Int32($0)) })
            let areaLabels = labels.map {
                $0 < 0 ? -1 : areaIndex[pieces.area(of: keys[Int($0)])] ?? -1
            }
            let areas = shapes(areaLabels, size: size) { areaKeys[$0] }
            let solid = labels.map { $0 < 0 ? Int32(-1) : 0 }
            let silhouette = trace(solid, label: 0, size: size)
            return ViewOutline(view: view.name, parts: parts, areas: areas, silhouette: silhouette)
        }
        return FigureOutline(
            figure: pieces.figure.code, source: "MakeHuman CC0 (tools/body-model/SOURCES.md)",
            views: views)
    }

    /// For each pixel, the index of the piece in front, or -1.
    static func labelPicture(_ pieces: Pieces, keys: [Pieces.Key], view: View, size: Int)
        -> [Int32]
    {
        var depth = [Float](repeating: -.infinity, count: size * size)
        var labels = [Int32](repeating: -1, count: size * size)
        let scale = Float(size) / (2 * view.halfHeight)
        let half = Float(size) / 2
        let positions = pieces.positions
        for (index, key) in keys.enumerated() {
            for t in pieces.triangles[key] ?? [] {
                let corners = [t.x, t.y, t.z].map { i -> SIMD3<Float> in
                    let p = view.project(positions[Int(i)])
                    return SIMD3(half + p.x * scale, half - p.y * scale, p.z)
                }
                raster(corners, size: size) { pixel, z in
                    if z > depth[pixel] {
                        depth[pixel] = z
                        labels[pixel] = Int32(index)
                    }
                }
            }
        }
        return labels
    }

    private static func raster(
        _ p: [SIMD3<Float>], size: Int, _ write: (Int, Float) -> Void
    ) {
        let minX = max(0, Int(min(p[0].x, p[1].x, p[2].x).rounded(.down)))
        let maxX = min(size - 1, Int(max(p[0].x, p[1].x, p[2].x).rounded(.up)))
        let minY = max(0, Int(min(p[0].y, p[1].y, p[2].y).rounded(.down)))
        let maxY = min(size - 1, Int(max(p[0].y, p[1].y, p[2].y).rounded(.up)))
        guard minX <= maxX, minY <= maxY else { return }
        func edge(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ x: Float, _ y: Float) -> Float {
            (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
        }
        let area = edge(p[0], p[1], p[2].x, p[2].y)
        guard abs(area) > 1e-6 else { return }
        for y in minY...maxY {
            for x in minX...maxX {
                let px = Float(x) + 0.5
                let py = Float(y) + 0.5
                let w0 = edge(p[1], p[2], px, py) / area
                let w1 = edge(p[2], p[0], px, py) / area
                let w2 = 1 - w0 - w1
                guard w0 >= 0, w1 >= 0, w2 >= 0 else { continue }
                write(y * size + x, w0 * p[0].z + w1 * p[1].z + w2 * p[2].z)
            }
        }
    }

    private static func shapes(_ labels: [Int32], size: Int, key: (Int) -> Pieces.Key)
        -> [Shape]
    {
        let present = Set(labels.filter { $0 >= 0 }).sorted()
        return present.compactMap { label in
            let paths = trace(labels, label: label, size: size)
            guard !paths.isEmpty else { return nil }
            let k = key(Int(label))
            return Shape(part: k.part, side: k.side, paths: paths)
        }
    }

    /// The closed boundaries of one label's pixels, straightened and scaled to 0...1. Regions
    /// smaller than a few pixels are left out.
    static func trace(_ labels: [Int32], label: Int32, size: Int) -> [[[Float]]] {
        struct Point: Hashable {
            let x: Int
            let y: Int
        }
        func inside(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < size && y < size && labels[y * size + x] == label
        }
        // Directed edges with the region on their right (y down), keyed by start point.
        var edges: [Point: [Point]] = [:]
        var count = 0
        for y in 0..<size {
            for x in 0..<size where labels[y * size + x] == label {
                count += 1
                if !inside(x, y - 1) {
                    edges[Point(x: x, y: y), default: []].append(Point(x: x + 1, y: y))
                }
                if !inside(x + 1, y) {
                    edges[Point(x: x + 1, y: y), default: []].append(Point(x: x + 1, y: y + 1))
                }
                if !inside(x, y + 1) {
                    edges[Point(x: x + 1, y: y + 1), default: []].append(Point(x: x, y: y + 1))
                }
                if !inside(x - 1, y) {
                    edges[Point(x: x, y: y + 1), default: []].append(Point(x: x, y: y))
                }
            }
        }
        guard count >= 6 else { return [] }
        var loops: [[Point]] = []
        while let start = edges.first(where: { !$0.value.isEmpty })?.key {
            var loop = [start]
            var current = start
            while let next = edges[current]?.popLast() {
                if next == start { break }
                loop.append(next)
                current = next
            }
            if loop.count >= 4 { loops.append(loop) }
            edges = edges.filter { !$0.value.isEmpty }
        }
        let scale = 1 / Float(size)
        return loops.compactMap { loop in
            let simple = simplify(loop.map { SIMD2(Float($0.x), Float($0.y)) }, tolerance: 0.9)
            guard simple.count >= 3 else { return nil }
            return simple.map { [round3($0.x * scale), round3($0.y * scale)] }
        }
    }

    private static func round3(_ value: Float) -> Float {
        (value * 10000).rounded() / 10000
    }

    /// Douglas–Peucker on a closed loop: split at the point farthest from the first.
    static func simplify(_ loop: [SIMD2<Float>], tolerance: Float) -> [SIMD2<Float>] {
        guard loop.count > 3 else { return loop }
        let first = loop[0]
        let far =
            loop.indices.max { distanceSquared(loop[$0], first) < distanceSquared(loop[$1], first) }
            ?? 0
        let a = reduce(Array(loop[0...far]), tolerance)
        let b = reduce(Array(loop[far...]) + [first], tolerance)
        return Array(a.dropLast()) + Array(b.dropLast())
    }

    private static func distanceSquared(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let d = a - b
        return (d * d).sum()
    }

    private static func reduce(_ points: [SIMD2<Float>], _ tolerance: Float) -> [SIMD2<Float>] {
        guard points.count > 2, let first = points.first, let last = points.last else {
            return points
        }
        let line = last - first
        let length = (line * line).sum().squareRoot()
        var worst = 0
        var worstDistance: Float = 0
        for index in 1..<(points.count - 1) {
            let d = points[index] - first
            let distance =
                length > 0 ? abs(line.x * d.y - line.y * d.x) / length : (d * d).sum().squareRoot()
            if distance > worstDistance {
                worstDistance = distance
                worst = index
            }
        }
        guard worstDistance > tolerance else { return [first, last] }
        return Array(reduce(Array(points[0...worst]), tolerance).dropLast())
            + reduce(Array(points[worst...]), tolerance)
    }
}
