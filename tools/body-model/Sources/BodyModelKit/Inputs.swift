// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The downloaded MakeHuman files (`SOURCES.md` lists them with their SHA-256) and the two figures
/// made from them. Figure 1 uses MakeHuman's three `*-female-young` targets mixed equally, figure 2
/// the three `*-male-young` ones; on screen they are only ever "Figure 1" and "Figure 2"
/// (pictures, never a sex or gender).
public struct Inputs: Sendable {
    public let base: BaseMesh
    public let weights: Weights
    public let targets: [String: Target]

    public static let figureTargets: [String: [String]] = [
        "figure_1": ["african-female-young", "asian-female-young", "caucasian-female-young"],
        "figure_2": ["african-male-young", "asian-male-young", "caucasian-male-young"],
    ]

    public init(folder: URL) throws {
        func read(_ name: String) throws -> Data {
            let url = folder.appending(path: name)
            guard let data = FileManager.default.contents(atPath: url.path) else {
                throw SourceError.missing(url.path)
            }
            return data
        }
        base = try BaseMesh(obj: String(decoding: try read("base.obj"), as: UTF8.self))
        weights = try Weights(json: try read("default_weights.mhw"))
        var targets: [String: Target] = [:]
        for name in Set(Self.figureTargets.values.joined()) {
            targets[name] = try Target(
                text: String(decoding: try read("\(name).target"), as: UTF8.self))
        }
        self.targets = targets
    }

    public func figure(_ code: String) throws -> Figure {
        let names = Self.figureTargets[code] ?? []
        let target = Target.mean(names.compactMap { targets[$0] })
        return try Figure(code: code, base: base, target: target, weights: weights)
    }
}
