// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Cuts the skin into pieces along smooth curves instead of along face edges, so the borders
/// between parts look drawn rather than stepped. Each vertex scores every label by the faces
/// around it; the scores are blurred over the surface; a triangle whose corners lean to different
/// labels is split where their scores are equal (at its centre where three meet). Points on a
/// shared edge are made once, so pieces meet without gaps.
public enum SmoothCut {
    struct EdgeKey: Hashable {
        let a: Int
        let b: Int
    }

    public struct Result<Label: Hashable & Sendable>: Sendable {
        public let positions: [SIMD3<Float>]
        public let triangles: [Label: [SIMD3<Int32>]]
    }

    public static func cut<Label: Hashable & Comparable & Sendable>(
        positions: [SIMD3<Float>], triangles: [SIMD3<Int32>], labels: [Label], blur: Int
    ) -> Result<Label> {
        // Scores per vertex: the share of its triangles with each label.
        var scores: [Int: [Label: Float]] = [:]
        var neighbours: [Int: Set<Int>] = [:]
        for (t, label) in zip(triangles, labels) {
            let corners = [Int(t.x), Int(t.y), Int(t.z)]
            for (i, v) in corners.enumerated() {
                scores[v, default: [:]][label, default: 0] += 1
                neighbours[v, default: []].insert(corners[(i + 1) % 3])
                neighbours[v, default: []].insert(corners[(i + 2) % 3])
            }
        }
        for (v, s) in scores {
            let total = s.values.reduce(0, +)
            scores[v] = s.mapValues { $0 / total }
        }
        // Blur: each pass mixes a vertex's scores half and half with its neighbours' mean.
        for _ in 0..<blur {
            var next = scores
            for (v, own) in scores {
                guard let around = neighbours[v], !around.isEmpty else { continue }
                var mean: [Label: Float] = [:]
                for n in around {
                    for (label, value) in scores[n] ?? [:] { mean[label, default: 0] += value }
                }
                var mixed: [Label: Float] = own.mapValues { $0 * 0.5 }
                for (label, value) in mean {
                    mixed[label, default: 0] += 0.5 * value / Float(around.count)
                }
                next[v] = mixed.filter { $0.value > 0.002 }
            }
            scores = next
        }
        func score(_ v: Int, _ label: Label) -> Float { scores[v]?[label] ?? 0 }
        func winner(_ v: Int) -> Label? {
            scores[v]?.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }?
                .key
        }

        var points = positions
        var edgePoints: [EdgeKey: Int32] = [:]
        /// The point on edge (u, v) where u's label and v's label score the same.
        func split(_ u: Int, _ v: Int) -> Int32 {
            let key = EdgeKey(a: min(u, v), b: max(u, v))
            if let existing = edgePoints[key] { return existing }
            guard let lu = winner(u), let lv = winner(v) else { return Int32(u) }
            let fu = score(u, lu) - score(u, lv)
            let fv = score(v, lu) - score(v, lv)
            let t = fu - fv != 0 ? max(0.05, min(0.95, fu / (fu - fv))) : 0.5
            let index = Int32(points.count)
            points.append(positions[u] + (positions[v] - positions[u]) * t)
            edgePoints[key] = index
            return index
        }

        var out: [Label: [SIMD3<Int32>]] = [:]
        for (t, faceLabel) in zip(triangles, labels) {
            let c = [Int(t.x), Int(t.y), Int(t.z)]
            let l = c.map { winner($0) ?? faceLabel }
            if l[0] == l[1] && l[1] == l[2] {
                out[l[0], default: []].append(t)
                continue
            }
            if l[0] != l[1] && l[1] != l[2] && l[0] != l[2] {
                // Three labels: each corner keeps the quad up to the edge points and the centre.
                let centre = Int32(points.count)
                points.append((positions[c[0]] + positions[c[1]] + positions[c[2]]) / 3)
                for i in 0..<3 {
                    let here = Int32(c[i])
                    let toNext = split(c[i], c[(i + 1) % 3])
                    let fromPrevious = split(c[(i + 2) % 3], c[i])
                    out[l[i], default: []].append(SIMD3(here, toNext, centre))
                    out[l[i], default: []].append(SIMD3(here, centre, fromPrevious))
                }
                continue
            }
            // Two labels: rotate so corner 0 is the odd one out.
            let odd = l[1] == l[2] ? 0 : (l[0] == l[2] ? 1 : 2)
            let a = c[odd]
            let b = c[(odd + 1) % 3]
            let d = c[(odd + 2) % 3]
            let ab = split(a, b)
            let ad = split(a, d)
            out[l[odd], default: []].append(SIMD3(Int32(a), ab, ad))
            let other = l[(odd + 1) % 3]
            out[other, default: []].append(SIMD3(ab, Int32(b), Int32(d)))
            out[other, default: []].append(SIMD3(ab, Int32(d), ad))
        }
        return Result(positions: points, triangles: out)
    }
}
