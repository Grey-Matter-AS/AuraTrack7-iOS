// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import ModelIO
import Testing

@testable import BodyModelKit

/// N8c.2: the figures and outlines shipped in AuraKit cover every part of the catalogue that is
/// on the model, on both sides, in both figures, and stay small. Reads the committed files; no
/// download needed.
struct ShippedModelTests {
    static let repository = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    static let resources = repository.appending(
        path: "Packages/AuraKit/Sources/AuraBodyModel/Resources")
    static let figures = ["figure_1", "figure_2"]

    private func catalogue() throws -> BodyCatalogue {
        let url = Self.repository.appending(path: "docs/spec/catalogue.json")
        return try BodyCatalogue(json: try Data(contentsOf: url))
    }

    /// Every mesh and group name in a USD file, read back with Model I/O.
    private func names(in url: URL) -> (meshes: [String: String], groups: Set<String>) {
        let asset = MDLAsset(url: url)
        var meshes: [String: String] = [:]
        var groups: Set<String> = []
        func walk(_ object: MDLObject, parent: String?) {
            if object is MDLMesh {
                meshes[object.name] = parent ?? ""
            } else if object.name.hasPrefix("body__area__") {
                groups.insert(object.name)
            }
            for child in object.children.objects { walk(child, parent: object.name) }
        }
        for index in 0..<asset.count {
            if let object = asset.object(at: index) as MDLObject? { walk(object, parent: nil) }
        }
        return (meshes, groups)
    }

    @Test(arguments: figures)
    func everyPartOnTheModelIsThereOnBothSidesInItsArea(_ figure: String) throws {
        let catalogue = try catalogue()
        let (meshes, groups) = names(in: Self.resources.appending(path: "\(figure).usdz"))
        for part in catalogue.modelParts {
            for side in ["left", "right"] {
                let key = Pieces.Key(part: part.code, side: side)
                let area = Pieces.Key(part: part.area ?? "", side: side)
                #expect(meshes[key.primName] == area.primName, "\(figure): \(key.primName)")
            }
        }
        let expectedAreas = catalogue.areas.filter(\.onModel).flatMap { area in
            ["left", "right"].map { Pieces.Key(part: area.code, side: $0).primName }
        }
        #expect(groups == Set(expectedAreas))
        #expect(meshes.count == catalogue.modelParts.count * 2, "nothing extra")
    }

    /// The figures stay out of AuraKit's own resources, which every target that links AuraKit
    /// (the Watch app, the widgets) would carry.
    @Test func theFiguresAreNotInAuraKitsOwnResources() throws {
        let auraKit = Self.repository.appending(path: "Packages/AuraKit/Sources/AuraKit")
        let files =
            FileManager.default.enumerator(atPath: auraKit.path)?.allObjects as? [String] ?? []
        #expect(!files.contains { $0.hasSuffix(".usdz") || $0.hasSuffix("-outline.json") })
    }

    @Test func aPrimNameReadsBackAsTheCodeAndSide() {
        let key = Pieces.Key(part: "body.index_finger", side: "left")
        #expect(key.primName == "body__index_finger__left")
        let parts = key.primName.components(separatedBy: "__")
        #expect(parts.dropLast().joined(separator: ".") == "body.index_finger")
        #expect(parts.last == "left")
    }

    @Test(arguments: figures)
    func theFilesStaySmall(_ figure: String) throws {
        let usdz = try FileManager.default.attributesOfItem(
            atPath: Self.resources.appending(path: "\(figure).usdz").path)
        let outline = try FileManager.default.attributesOfItem(
            atPath: Self.resources.appending(path: "\(figure)-outline.json").path)
        #expect((usdz[.size] as? Int ?? .max) < 3_000_000)
        #expect((outline[.size] as? Int ?? .max) < 600_000)
    }

    @Test(arguments: figures)
    func theOutlinesHaveEveryAreaAndTheFacesParts(_ figure: String) throws {
        let catalogue = try catalogue()
        let data = try Data(
            contentsOf: Self.resources.appending(path: "\(figure)-outline.json"))
        let outline = try JSONDecoder().decode(Outliner.FigureOutline.self, from: data)
        #expect(outline.figure == figure)
        #expect(outline.views.map(\.view) == ["front", "back", "face"])
        let areasSeen = Set(outline.views.flatMap(\.areas).map { "\($0.part).\($0.side)" })
        for area in catalogue.areas where area.onModel {
            for side in ["left", "right"] {
                #expect(areasSeen.contains("\(area.code).\(side)"), "\(figure): \(area.code)")
            }
        }
        let face = try #require(outline.views.first { $0.view == "face" })
        let faceParts = Set(face.parts.map(\.part))
        for part in ["body.forehead", "body.eyebrow", "body.eye", "body.nose", "body.cheek"]
            + ["body.upper_lip", "body.lower_lip", "body.corner_of_mouth", "body.jaw_chin"]
        {
            #expect(faceParts.contains(part), "\(figure): \(part) on the face view")
        }
        for view in outline.views {
            #expect(!view.silhouette.isEmpty)
            let points = view.parts.flatMap(\.paths).flatMap { $0 }
            #expect(
                points.allSatisfy {
                    $0.count == 2 && (0...1).contains($0[0]) && (0...1).contains($0[1])
                })
        }
    }
}
