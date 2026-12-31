// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Catmull–Clark subdivision: every face becomes one quad per corner and the surface is smoothed,
/// so the figure looks finished rather than faceted. Done on the whole skin before it is cut into
/// pieces, so pieces meet without seams; each new face keeps its parent's label. Open edges (the
/// eye sockets) follow the boundary rules, so the skin and the eyeballs still meet.
public enum Subdivider {
    public struct Result: Sendable {
        public let positions: [SIMD3<Float>]
        public let faces: [[Int]]
        /// For each new face, the index of the face it came from.
        public let parents: [Int]
        /// For each vertex added at the end (from the old vertex count on), the old vertices it
        /// lies between: two for an edge point, the face's corners for a face point.
        public let sources: [[Int]]
    }

    /// Subdivides `faces` once. Vertices not used by `faces` keep their place and position; used
    /// ones move to their smoothed position; new edge and face points are added at the end.
    public static func subdivide(positions: [SIMD3<Float>], faces: [[Int]]) -> Result {
        struct Edge: Hashable {
            let a: Int
            let b: Int
            init(_ u: Int, _ v: Int) {
                a = min(u, v)
                b = max(u, v)
            }
        }
        var result = positions
        // Face points.
        let facePoints = faces.map { face in
            face.reduce(SIMD3<Float>.zero) { $0 + positions[$1] } / Float(face.count)
        }
        // Edges and the faces beside them.
        var edgeFaces: [Edge: [Int]] = [:]
        for (index, face) in faces.enumerated() {
            for corner in face.indices {
                edgeFaces[Edge(face[corner], face[(corner + 1) % face.count]), default: []]
                    .append(index)
            }
        }
        var sources: [[Int]] = []
        var edgeIndex: [Edge: Int] = [:]
        var vertexFaces: [Int: [Int]] = [:]
        var vertexEdges: [Int: [Edge]] = [:]
        for (edge, besides) in edgeFaces {
            let a = positions[edge.a]
            let b = positions[edge.b]
            let point =
                besides.count == 2
                ? (a + b + facePoints[besides[0]] + facePoints[besides[1]]) / 4
                : (a + b) / 2
            edgeIndex[edge] = result.count
            result.append(point)
            sources.append([edge.a, edge.b])
            vertexEdges[edge.a, default: []].append(edge)
            vertexEdges[edge.b, default: []].append(edge)
        }
        for (index, face) in faces.enumerated() {
            for vertex in face { vertexFaces[vertex, default: []].append(index) }
        }
        // Moved original vertices.
        for (vertex, edges) in vertexEdges {
            let p = positions[vertex]
            let boundary = edges.filter { edgeFaces[$0]?.count != 2 }
            if boundary.isEmpty {
                let around = vertexFaces[vertex] ?? []
                let n = Float(around.count)
                guard n >= 3 else { continue }
                let f = around.reduce(SIMD3<Float>.zero) { $0 + facePoints[$1] } / n
                let r =
                    edges.reduce(SIMD3<Float>.zero) {
                        $0 + (positions[$1.a] + positions[$1.b]) / 2
                    } / Float(edges.count)
                result[vertex] = (f + 2 * r + (n - 3) * p) / n
            } else if boundary.count == 2 {
                let others = boundary.map { $0.a == vertex ? positions[$0.b] : positions[$0.a] }
                result[vertex] = 0.75 * p + 0.125 * (others[0] + others[1])
            }
        }
        // New faces, wound as their parent.
        var newFaces: [[Int]] = []
        var parents: [Int] = []
        newFaces.reserveCapacity(faces.count * 4)
        for (index, face) in faces.enumerated() {
            let centre = result.count
            result.append(facePoints[index])
            sources.append(face)
            let count = face.count
            for corner in 0..<count {
                let previous = face[(corner + count - 1) % count]
                let vertex = face[corner]
                let next = face[(corner + 1) % count]
                guard let after = edgeIndex[Edge(vertex, next)],
                    let before = edgeIndex[Edge(previous, vertex)]
                else { continue }
                newFaces.append([vertex, after, centre, before])
                parents.append(index)
            }
        }
        return Result(positions: result, faces: newFaces, parents: parents, sources: sources)
    }
}
