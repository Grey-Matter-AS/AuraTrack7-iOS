// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// A figure cut into pieces: one per body part and side, each in its clinical area. A part with
/// no side (the nose) is still cut down the middle, so a tap on either half also says which
/// side's area was meant; the app reads the part without a side.
///
/// The skin is subdivided first (`skinLevels`, the coarse eyeballs `eyeLevels`), and faces are
/// labelled on the finer skin; a few smoothing passes remove spikes; then the skin is cut along
/// smooth curves between parts (`SmoothCut`), so borders look drawn rather than stepped.
public struct Pieces: Sendable {
    public struct Key: Hashable, Sendable, Comparable {
        public let part: String
        public let side: String

        public init(part: String, side: String) {
            self.part = part
            self.side = side
        }

        public static func < (a: Key, b: Key) -> Bool {
            (a.part, a.side) < (b.part, b.side)
        }

        /// A USD prim name: dots become double underscores (`body__palm__left`); no code has two
        /// underscores in a row, so the name reads back exactly.
        public var primName: String {
            "\(part).\(side)".replacingOccurrences(of: ".", with: "__")
        }
    }

    public let figure: Figure
    /// The (subdivided) vertex positions the triangles index.
    public let positions: [SIMD3<Float>]
    /// Triangles (vertex index triples into `positions`) of each piece.
    public let triangles: [Key: [SIMD3<Int32>]]
    /// The clinical area of each part.
    public let areaOf: [String: String]

    public init(
        figure: Figure, catalogue: BodyCatalogue, skinLevels: Int = 1, eyeLevels: Int = 2,
        blur: Int = 4
    ) {
        var fine = figure
        for _ in 0..<skinLevels {
            fine = fine.refined(Subdivider.subdivide(positions: fine.positions, faces: fine.skin))
        }
        let labeller = Labeller(figure: fine)
        var labels = fine.skin.map { face -> Key in
            let (part, side) = labeller.label(face)
            return Key(part: part, side: side)
        }
        labels = Self.smoothed(labels, faces: fine.skin, passes: 3)
        // Cut along smooth curves rather than face edges.
        var skinTriangles: [SIMD3<Int32>] = []
        var skinLabels: [Key] = []
        for (face, key) in zip(fine.skin, labels) {
            for t in Mesh.triangles(face) {
                skinTriangles.append(SIMD3(Int32(t.0), Int32(t.1), Int32(t.2)))
                skinLabels.append(key)
            }
        }
        let cut = SmoothCut.cut(
            positions: fine.positions, triangles: skinTriangles, labels: skinLabels, blur: blur)
        var positions = cut.positions
        var triangles = cut.triangles
        for (side, eyeFaces) in figure.eyes.sorted(by: { $0.key < $1.key }) {
            var current = eyeFaces
            for _ in 0..<eyeLevels {
                let result = Subdivider.subdivide(positions: positions, faces: current)
                positions = result.positions
                current = result.faces
            }
            let key = Key(part: "body.eye", side: side)
            for face in current {
                for t in Mesh.triangles(face) {
                    triangles[key, default: []].append(SIMD3(Int32(t.0), Int32(t.1), Int32(t.2)))
                }
            }
        }
        self.figure = figure
        self.positions = positions
        self.triangles = triangles
        var areaOf: [String: String] = [:]
        for part in catalogue.parts { areaOf[part.code] = part.area }
        self.areaOf = areaOf
    }

    /// A mode filter: each face takes the label most common among the faces sharing a corner
    /// with it (eight on a quad grid), when more of them carry it than carry the face's own.
    /// Repeated, it rounds the stair-steps of rule borders into smooth curves.
    static func smoothed(_ labels: [Key], faces: [[Int]], passes: Int) -> [Key] {
        var byVertex: [Int: [Int]] = [:]
        for (index, face) in faces.enumerated() {
            for vertex in face { byVertex[vertex, default: []].append(index) }
        }
        let neighbours = faces.enumerated().map { index, face in
            Array(Set(face.flatMap { byVertex[$0] ?? [] }).subtracting([index]))
        }
        var current = labels
        for _ in 0..<passes {
            var next = current
            for index in faces.indices {
                var counts: [Key: Int] = [:]
                for other in neighbours[index] { counts[current[other], default: 0] += 1 }
                let own = counts[current[index]] ?? 0
                if let (label, count) = counts.max(by: {
                    $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key)
                }), label != current[index], count > own {
                    next[index] = label
                }
            }
            current = next
        }
        return current
    }

    public var keys: [Key] {
        triangles.keys.sorted()
    }

    public func area(of key: Key) -> Key {
        Key(part: areaOf[key.part] ?? key.part, side: key.side)
    }

    /// Smooth normals: each vertex gets the area-weighted mean of the faces around it, across
    /// piece borders, so the figure shades as one surface.
    public func vertexNormals() -> [SIMD3<Float>] {
        var sums = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for triangles in triangles.values {
            for t in triangles {
                let a = positions[Int(t.x)]
                let b = positions[Int(t.y)]
                let c = positions[Int(t.z)]
                let n = cross(b - a, c - a)
                sums[Int(t.x)] += n
                sums[Int(t.y)] += n
                sums[Int(t.z)] += n
            }
        }
        return sums.map(normalised)
    }
}
