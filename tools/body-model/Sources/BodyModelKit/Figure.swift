// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// One of the two body figures: the base mesh with one target applied, its joints, its skin
/// faces and its eyeballs. Units are MakeHuman's (1 unit = 10 cm); y is up, the figure faces +z,
/// and the person's own left is +x.
public struct Figure: Sendable {
    public let code: String
    public let positions: [SIMD3<Float>]
    /// Joint centres by name without the `joint-` prefix (`l-elbow`, `neck`).
    public let joints: [String: SIMD3<Float>]
    /// Skin faces (quads), as vertex indices.
    public let skin: [[Int]]
    /// Eyeball faces, by the side they are on (`left`, `right`).
    public let eyes: [String: [[Int]]]
    /// For each vertex, its bones and weights.
    public let weights: [[String: Float]]

    public init(code: String, base: BaseMesh, target: Target, weights: Weights) throws {
        var positions = base.positions
        for (index, offset) in target.offsets where index < positions.count {
            positions[index] += offset
        }
        guard let skin = base.groups["body"] else { throw SourceError.missing("group body") }
        var joints: [String: SIMD3<Float>] = [:]
        for name in base.groups.keys where name.hasPrefix("joint-") {
            let vertices = base.vertices(of: name)
            guard !vertices.isEmpty else { continue }
            let sum = vertices.reduce(SIMD3<Float>.zero) { $0 + positions[$1] }
            joints[String(name.dropFirst("joint-".count))] = sum / Float(vertices.count)
        }
        self.code = code
        self.positions = positions
        self.joints = joints
        self.skin = skin
        self.eyes = [
            "left": base.groups["helper-l-eye"] ?? [], "right": base.groups["helper-r-eye"] ?? [],
        ]
        self.weights = weights.perVertex(count: positions.count)
    }

    /// The same figure on a finer (subdivided) skin: the new vertices take the mean bone
    /// weights of the vertices they lie between, so faces can be labelled at the finer level.
    public func refined(_ result: Subdivider.Result) -> Figure {
        var weights = self.weights
        for source in result.sources {
            var mean: [String: Float] = [:]
            for vertex in source {
                for (bone, weight) in weights[vertex] { mean[bone, default: 0] += weight }
            }
            weights.append(mean.mapValues { $0 / Float(source.count) })
        }
        return Figure(
            code: code, positions: result.positions, joints: joints, skin: result.faces,
            eyes: eyes, weights: weights)
    }

    init(
        code: String, positions: [SIMD3<Float>], joints: [String: SIMD3<Float>],
        skin: [[Int]], eyes: [String: [[Int]]], weights: [[String: Float]]
    ) {
        self.code = code
        self.positions = positions
        self.joints = joints
        self.skin = skin
        self.eyes = eyes
        self.weights = weights
    }

    public func joint(_ name: String) -> SIMD3<Float> {
        joints[name] ?? .zero
    }

    /// The centre of a face.
    public func centre(_ face: [Int]) -> SIMD3<Float> {
        face.reduce(SIMD3<Float>.zero) { $0 + positions[$1] } / Float(face.count)
    }

    /// The outward normal of a face (MakeHuman winds faces counter-clockwise from outside).
    public func normal(_ face: [Int]) -> SIMD3<Float> {
        var sum = SIMD3<Float>.zero
        for index in face.indices {
            let a = positions[face[index]]
            let b = positions[face[(index + 1) % face.count]]
            sum += SIMD3(
                (a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
        }
        let length = (sum * sum).sum().squareRoot()
        return length > 0 ? sum / length : .zero
    }

    /// The bone with the most weight over a face's vertices.
    public func bone(_ face: [Int]) -> String {
        var sum: [String: Float] = [:]
        for vertex in face {
            for (bone, weight) in weights[vertex] { sum[bone, default: 0] += weight }
        }
        return sum.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?.key
            ?? "root"
    }
}
