// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Distinct preview colours for codes, stable from run to run (a hash of the name, not Swift's
/// randomised one).
public enum Palette {
    public static func colour(for name: String) -> SIMD3<Float> {
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        let hue = Float(hash % 360) / 360
        let saturation: Float = 0.45 + Float((hash >> 9) % 40) / 100
        let value: Float = 0.75 + Float((hash >> 17) % 25) / 100
        return hsv(hue, saturation, value)
    }

    public static func hsv(_ h: Float, _ s: Float, _ v: Float) -> SIMD3<Float> {
        let sector = h * 6
        let f = sector - sector.rounded(.down)
        let p = v * (1 - s)
        let q = v * (1 - s * f)
        let t = v * (1 - s * (1 - f))
        switch Int(sector) % 6 {
        case 0: return SIMD3(v, t, p)
        case 1: return SIMD3(q, v, p)
        case 2: return SIMD3(p, v, t)
        case 3: return SIMD3(p, q, v)
        case 4: return SIMD3(t, p, v)
        default: return SIMD3(v, p, q)
        }
    }
}

/// Mesh helpers.
public enum Mesh {
    /// A quad or polygon as triangles (a fan), as vertex index triples.
    public static func triangles(_ face: [Int]) -> [(Int, Int, Int)] {
        guard face.count >= 3 else { return [] }
        return (1..<(face.count - 1)).map { (face[0], face[$0], face[$0 + 1]) }
    }
}
