// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// MakeHuman's base mesh (hm08): every vertex, and the faces of each named group (`body` is the
/// skin; `joint-*` groups are small helper shapes whose centres are the joints; `helper-l-eye`
/// and `helper-r-eye` are the eyeballs). The files are read as plain text, never run.
public struct BaseMesh: Sendable {
    public var positions: [SIMD3<Float>]
    public var groups: [String: [[Int]]]

    public init(positions: [SIMD3<Float>], groups: [String: [[Int]]]) {
        self.positions = positions
        self.groups = groups
    }

    /// Reads `base.obj`: `v` lines and `f` lines (1-based, `v/vt` allowed) under `g` names.
    public init(obj text: String) throws {
        var positions: [SIMD3<Float>] = []
        var groups: [String: [[Int]]] = [:]
        var group = "default"
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard let kind = fields.first else { continue }
            switch kind {
            case "v":
                let numbers = fields.dropFirst().prefix(3).compactMap { Float($0) }
                guard numbers.count == 3 else { throw SourceError.badLine(String(line)) }
                positions.append(SIMD3(numbers[0], numbers[1], numbers[2]))
            case "g":
                group = fields.dropFirst().joined(separator: " ")
            case "f":
                let face = try fields.dropFirst().map { field -> Int in
                    guard let first = field.split(separator: "/").first, let index = Int(first)
                    else { throw SourceError.badLine(String(line)) }
                    return index - 1
                }
                groups[group, default: []].append(face)
            default:
                continue
            }
        }
        for faces in groups.values {
            for face in faces where face.contains(where: { $0 < 0 || $0 >= positions.count }) {
                throw SourceError.badLine("face \(face) outside \(positions.count) vertices")
            }
        }
        self.init(positions: positions, groups: groups)
    }

    /// The vertices a group uses, each once.
    public func vertices(of group: String) -> Set<Int> {
        Set((groups[group] ?? []).joined())
    }
}

/// A MakeHuman target: vertex index and how far it moves.
public struct Target: Sendable {
    public var offsets: [Int: SIMD3<Float>]

    public init(offsets: [Int: SIMD3<Float>]) {
        self.offsets = offsets
    }

    public init(text: String) throws {
        var offsets: [Int: SIMD3<Float>] = [:]
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count == 4, let index = Int(fields[0]),
                let x = Float(fields[1]), let y = Float(fields[2]), let z = Float(fields[3])
            else { throw SourceError.badLine(String(line)) }
            offsets[index] = SIMD3(x, y, z)
        }
        self.init(offsets: offsets)
    }

    /// The equal mix of several targets (MakeHuman's default mix of its three ethnic targets).
    public static func mean(_ targets: [Target]) -> Target {
        var sum: [Int: SIMD3<Float>] = [:]
        for target in targets {
            for (index, offset) in target.offsets { sum[index, default: .zero] += offset }
        }
        let count = Float(max(targets.count, 1))
        return Target(offsets: sum.mapValues { $0 / count })
    }
}

/// MakeHuman's skinning weights (`default_weights.mhw`): for each bone, the vertices it moves
/// and by how much. Used only to tell which bone a face belongs to.
public struct Weights: Sendable {
    public var bones: [String: [(vertex: Int, weight: Float)]]

    public init(bones: [String: [(vertex: Int, weight: Float)]]) {
        self.bones = bones
    }

    public init(json data: Data) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let weights = root["weights"] as? [String: [[Double]]]
        else { throw SourceError.badLine("default_weights.mhw has no weights") }
        var bones: [String: [(vertex: Int, weight: Float)]] = [:]
        for (bone, pairs) in weights {
            bones[bone] = pairs.compactMap { pair in
                pair.count == 2 ? (vertex: Int(pair[0]), weight: Float(pair[1])) : nil
            }
        }
        self.init(bones: bones)
    }

    /// For each vertex, its bones and weights.
    public func perVertex(count: Int) -> [[String: Float]] {
        var result = [[String: Float]](repeating: [:], count: count)
        for (bone, pairs) in bones {
            for pair in pairs where pair.vertex < count { result[pair.vertex][bone] = pair.weight }
        }
        return result
    }
}

public enum SourceError: Error, CustomStringConvertible {
    case badLine(String)
    case missing(String)

    public var description: String {
        switch self {
        case .badLine(let line): "cannot read: \(line.prefix(80))"
        case .missing(let file): "missing: \(file)"
        }
    }
}
