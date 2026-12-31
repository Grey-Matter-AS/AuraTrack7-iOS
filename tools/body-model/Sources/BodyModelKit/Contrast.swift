// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// How different the colours of touching pieces look, measured with CIEDE2000 (ΔE00, the
/// standard measure of seen colour difference: under about 10 is hard to tell apart at a glance,
/// 20 and more is clearly different).
public enum Contrast {
    /// sRGB (0...1) to CIE L*a*b* (D65).
    public static func lab(_ rgb: SIMD3<Float>) -> SIMD3<Double> {
        func linear(_ c: Float) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = linear(rgb.x)
        let g = linear(rgb.y)
        let b = linear(rgb.z)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        func f(_ t: Double) -> Double {
            t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116
        }
        return SIMD3(116 * f(y) - 16, 500 * (f(x) - f(y)), 200 * (f(y) - f(z)))
    }

    /// CIEDE2000 colour difference between two L*a*b* colours.
    public static func deltaE(_ p: SIMD3<Double>, _ q: SIMD3<Double>) -> Double {
        let (l1, a1, b1) = (p.x, p.y, p.z)
        let (l2, a2, b2) = (q.x, q.y, q.z)
        let c1 = (a1 * a1 + b1 * b1).squareRoot()
        let c2 = (a2 * a2 + b2 * b2).squareRoot()
        let cMean = (c1 + c2) / 2
        let g = 0.5 * (1 - (pow(cMean, 7) / (pow(cMean, 7) + pow(25, 7))).squareRoot())
        let a1p = (1 + g) * a1
        let a2p = (1 + g) * a2
        let c1p = (a1p * a1p + b1 * b1).squareRoot()
        let c2p = (a2p * a2p + b2 * b2).squareRoot()
        func hue(_ b: Double, _ a: Double) -> Double {
            if a == 0 && b == 0 { return 0 }
            let h = atan2(b, a) * 180 / .pi
            return h >= 0 ? h : h + 360
        }
        let h1p = hue(b1, a1p)
        let h2p = hue(b2, a2p)
        let dL = l2 - l1
        let dC = c2p - c1p
        var dh = 0.0
        if c1p * c2p != 0 {
            dh = h2p - h1p
            if dh > 180 { dh -= 360 } else if dh < -180 { dh += 360 }
        }
        let dH = 2 * (c1p * c2p).squareRoot() * sin(dh * .pi / 360)
        let lMean = (l1 + l2) / 2
        let cMeanP = (c1p + c2p) / 2
        var hMean = h1p + h2p
        if c1p * c2p != 0 {
            if abs(h1p - h2p) > 180 { hMean += h1p + h2p < 360 ? 360 : -360 }
            hMean /= 2
        }
        let t =
            1 - 0.17 * cos((hMean - 30) * .pi / 180) + 0.24 * cos(2 * hMean * .pi / 180)
            + 0.32 * cos((3 * hMean + 6) * .pi / 180) - 0.20 * cos((4 * hMean - 63) * .pi / 180)
        let dTheta = 30 * exp(-pow((hMean - 275) / 25, 2))
        let rC = 2 * (pow(cMeanP, 7) / (pow(cMeanP, 7) + pow(25, 7))).squareRoot()
        let sL = 1 + 0.015 * pow(lMean - 50, 2) / (20 + pow(lMean - 50, 2)).squareRoot()
        let sC = 1 + 0.045 * cMeanP
        let sH = 1 + 0.015 * cMeanP * t
        let rT = -sin(2 * dTheta * .pi / 180) * rC
        let termL = dL / sL
        let termC = dC / sC
        let termH = dH / sH
        return (termL * termL + termC * termC + termH * termH + rT * termC * termH).squareRoot()
    }

    /// Pairs of different parts that touch on the model (share border points), with how many.
    public static func touching(_ pieces: Pieces) -> [(Pieces.Key, Pieces.Key, Int)] {
        var owners: [Int32: Set<Pieces.Key>] = [:]
        for (key, triangles) in pieces.triangles {
            for t in triangles {
                for v in [t.x, t.y, t.z] { owners[v, default: []].insert(key) }
            }
        }
        var counts: [[Pieces.Key]: Int] = [:]
        for keys in owners.values where keys.count > 1 {
            let sorted = keys.sorted()
            for i in sorted.indices {
                for j in sorted.indices where j > i && sorted[i].part != sorted[j].part {
                    counts[[sorted[i], sorted[j]], default: 0] += 1
                }
            }
        }
        return counts.filter { $0.value >= 3 }.map { ($0.key[0], $0.key[1], $0.value) }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
    }
}

extension Contrast {
    /// CIE L*a*b* (D65) to sRGB (0...1), or nil when the colour is outside sRGB.
    public static func rgb(_ lab: SIMD3<Double>) -> SIMD3<Float>? {
        let fy = (lab.x + 16) / 116
        let fx = fy + lab.y / 500
        let fz = fy - lab.z / 200
        func inverse(_ t: Double) -> Double {
            t * t * t > 0.008856 ? t * t * t : (t - 16.0 / 116) / 7.787
        }
        let x = inverse(fx) * 0.95047
        let y = inverse(fy)
        let z = inverse(fz) * 1.08883
        let r = 3.2406 * x - 1.5372 * y - 0.4986 * z
        let g = -0.9689 * x + 1.8758 * y + 0.0415 * z
        let b = 0.0557 * x - 0.2040 * y + 1.0570 * z
        func gamma(_ c: Double) -> Double? {
            guard c >= -0.001, c <= 1.001 else { return nil }
            let v = min(1, max(0, c))
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        guard let rr = gamma(r), let gg = gamma(g), let bb = gamma(b) else { return nil }
        return SIMD3(Float(rr), Float(gg), Float(bb))
    }

    /// Chooses a colour for every part from soft shades of its area's colour, made in OKLCH
    /// (lightness 0.6–0.9, chroma 0.05–0.125, hue within 18° of the area's, so a shade keeps its
    /// hue as it gets lighter or deeper), so that touching parts differ by at least
    /// the target where possible, the weakest pairs first. A plain local search from a fixed
    /// start, so the result is the same on every run.
    public static func choose(
        parts: [String], areaOf: [String: String], areaColours: [String: SIMD3<Float>],
        touching: [(String, String)]
    ) -> [String: SIMD3<Float>] {
        var candidates: [String: [SIMD3<Float>]] = [:]
        for (area, colour) in areaColours {
            let base = oklch(colour)
            var list: [SIMD3<Float>] = []
            for dh in stride(from: -20.0, through: 20.0, by: 5.0) {
                for l in stride(from: 0.6, through: 0.9, by: 0.025) {
                    // Light shades stay pastel and deep ones stay soft: no neon, no mud.
                    let most = min(0.12, 0.12 - 0.3 * max(0, l - 0.74))
                    for c in [0.045, 0.065, 0.085, 0.105, 0.12] where c <= most + 1e-9 {
                        if let rgb = fromOklch(SIMD3(l, c, base.z + dh * .pi / 180)) {
                            list.append(rgb)
                        }
                    }
                }
            }
            candidates[area] = list
        }
        var labs: [String: [SIMD3<Double>]] = [:]
        for (area, list) in candidates { labs[area] = list.map(lab) }
        let index = Dictionary(uniqueKeysWithValues: parts.enumerated().map { ($1, $0) })
        let pairs = touching.compactMap { a, b -> (Int, Int)? in
            guard let i = index[a], let j = index[b] else { return nil }
            return (i, j)
        }
        let options = parts.map { labs[areaOf[$0] ?? ""] ?? [] }
        // Start each part at the candidate nearest its area colour.
        var choice = parts.indices.map { i -> Int in
            guard let target = areaColours[areaOf[parts[i]] ?? ""].map(lab) else { return 0 }
            return options[i].indices.min {
                deltaE(options[i][$0], target) < deltaE(options[i][$1], target)
            } ?? 0
        }
        // Cost: every touching pair short of the target difference costs the square of the
        // shortfall, so the worst pairs are fixed first; a little cost for straying from the
        // area colour keeps each family recognisable.
        let target = 35.0
        let anchors = parts.map { areaColours[areaOf[$0] ?? ""].map(lab) }
        var pairsOf = [[Int]](repeating: [], count: parts.count)
        for (n, pair) in pairs.enumerated() {
            pairsOf[pair.0].append(n)
            pairsOf[pair.1].append(n)
        }
        func pairCost(_ n: Int, _ choice: [Int]) -> Double {
            let (i, j) = pairs[n]
            let d = deltaE(options[i][choice[i]], options[j][choice[j]])
            return d < target ? (target - d) * (target - d) : 0
        }
        func ownCost(_ i: Int, _ option: Int) -> Double {
            guard let anchor = anchors[i] else { return 0 }
            return 0.35 * deltaE(options[i][option], anchor)
        }
        var improved = true
        var rounds = 0
        while improved && rounds < 60 {
            improved = false
            rounds += 1
            for i in parts.indices where !options[i].isEmpty {
                func local(_ option: Int) -> Double {
                    var trial = choice
                    trial[i] = option
                    return pairsOf[i].reduce(ownCost(i, option)) { $0 + pairCost($1, trial) }
                }
                let current = local(choice[i])
                var bestOption = choice[i]
                var bestCost = current
                for option in options[i].indices {
                    let cost = local(option)
                    if cost < bestCost - 1e-6 {
                        bestCost = cost
                        bestOption = option
                    }
                }
                if bestOption != choice[i] {
                    choice[i] = bestOption
                    improved = true
                }
            }
        }
        var result: [String: SIMD3<Float>] = [:]
        for i in parts.indices where !options[i].isEmpty {
            result[parts[i]] = candidates[areaOf[parts[i]] ?? ""]?[choice[i]]
        }
        return result
    }
}

extension Contrast {
    /// sRGB (0...1) to OKLCH (lightness, chroma, hue in radians).
    public static func oklch(_ rgb: SIMD3<Float>) -> SIMD3<Double> {
        func linear(_ c: Float) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = linear(rgb.x)
        let g = linear(rgb.y)
        let b = linear(rgb.z)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        return SIMD3(lightness, (a * a + bb * bb).squareRoot(), atan2(bb, a))
    }

    /// OKLCH to sRGB (0...1), or nil when outside sRGB.
    public static func fromOklch(_ lch: SIMD3<Double>) -> SIMD3<Float>? {
        let a = lch.y * cos(lch.z)
        let b = lch.y * sin(lch.z)
        let l = pow(lch.x + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lch.x - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lch.x - 0.0894841775 * a - 1.2914855480 * b, 3)
        let r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let bl = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        func gamma(_ c: Double) -> Double? {
            guard c >= -0.0005, c <= 1.0005 else { return nil }
            let v = min(1, max(0, c))
            return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        guard let rr = gamma(r), let gg = gamma(g), let bb = gamma(bl) else { return nil }
        return SIMD3(Float(rr), Float(gg), Float(bb))
    }
}
