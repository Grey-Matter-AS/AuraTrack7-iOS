// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import BodyModelKit
import CoreGraphics
import Foundation

/// body-model <command> <MakeHuman folder> <output folder>
///   bones   preview pictures coloured by MakeHuman bone (to tune the split)
///   parts   preview pictures coloured by area and part, with a check that no part is missing
///   build   figure_1.usdz, figure_2.usdz, their flat outlines (JSON) and the preview sheets
let arguments = CommandLine.arguments
guard arguments.count == 4 else {
    print("usage: body-model bones|parts|build <MakeHuman folder> <output folder>")
    exit(2)
}
let command = arguments[1]
let input = URL(filePath: arguments[2], directoryHint: .isDirectory)
let output = URL(filePath: arguments[3], directoryHint: .isDirectory)

/// The repository root, from this file's place in it (tools/body-model/Sources/body-model).
let repository = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

func paints(_ pieces: Pieces, colour: (Pieces.Key) -> SIMD3<Float>) -> [Paint] {
    let normals = pieces.vertexNormals()
    let p = pieces.positions
    return pieces.keys.flatMap { key in
        let shade = colour(key)
        return (pieces.triangles[key] ?? []).map { t in
            let (a, b, c) = (Int(t.x), Int(t.y), Int(t.z))
            return Paint(
                p[a], p[b], p[c], colour: shade, normals: (normals[a], normals[b], normals[c]))
        }
    }
}

func sheet(_ paints: [Paint], views: [View], name: String) throws {
    let tiles = views.compactMap { view in
        Renderer.render(paints, view: view, size: 700).map { (view.name, $0) }
    }
    try Renderer.contactSheet(tiles, columns: 4, tile: 700, to: output.appending(path: name))
}

do {
    let catalogueURL = repository.appending(path: "docs/spec/catalogue.json")
    guard let catalogueData = FileManager.default.contents(atPath: catalogueURL.path) else {
        throw SourceError.missing(catalogueURL.path)
    }
    let catalogue = try BodyCatalogue(json: catalogueData)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let inputs = try Inputs(folder: input)
    var looks: [(String, CGImage)] = []
    if command == "palette" {
        // Chooses part colours from the parts that touch on both figures; prints the table.
        var touching: Set<[String]> = []
        for code in ["figure_1", "figure_2"] {
            let pieces = Pieces(figure: try inputs.figure(code), catalogue: catalogue)
            for (a, b, _) in Contrast.touching(pieces) where a.side == b.side {
                touching.insert([a.part, b.part].sorted())
            }
        }
        let parts = catalogue.modelParts.map(\.code)
        var areaOf: [String: String] = [:]
        for part in catalogue.parts { areaOf[part.code] = part.area }
        let chosen = Contrast.choose(
            parts: parts, areaOf: areaOf, areaColours: BodyCatalogue.areaColours,
            touching: touching.map { ($0[0], $0[1]) })
        for part in parts {
            guard let c = chosen[part] else { continue }
            let hex = String(
                format: "0x%02X%02X%02X", Int((c.x * 255).rounded()), Int((c.y * 255).rounded()),
                Int((c.z * 255).rounded()))
            print("        \"\(part)\": rgb(\(hex)),")
        }
        exit(0)
    }
    if command == "tones" {
        // Gives each finer part one of four tones so that no two parts of an area that touch
        // on either figure share one (the zoomed-in view, N8c.3); prints the table for AuraKit.
        var touching: Set<[String]> = []
        for code in ["figure_1", "figure_2"] {
            let pieces = Pieces(figure: try inputs.figure(code), catalogue: catalogue)
            for (a, b, _) in Contrast.touching(pieces) where a.side == b.side {
                touching.insert([a.part, b.part].sorted())
            }
        }
        var tones: [String: Int] = [:]
        for area in catalogue.areas.map(\.code) {
            let parts = catalogue.modelParts.filter { $0.area == area }.map(\.code)
            func colour(_ index: Int) -> Bool {
                guard index < parts.count else { return true }
                for tone in 0..<4 {
                    let clash = parts[..<index].contains {
                        tones[$0] == tone && touching.contains([$0, parts[index]].sorted())
                    }
                    guard !clash else { continue }
                    tones[parts[index]] = tone
                    if colour(index + 1) { return true }
                }
                tones[parts[index]] = nil
                return false
            }
            guard colour(0) else { throw SourceError.missing("four tones for \(area)") }
        }
        for part in catalogue.modelParts.map(\.code) {
            if let tone = tones[part] { print("        \"\(part)\": \(tone),") }
        }
        exit(0)
    }
    for code in ["figure_1", "figure_2"] {
        let figure = try inputs.figure(code)
        let pieces = Pieces(figure: figure, catalogue: catalogue)
        let partColour: (String, String) -> SIMD3<Float> = { part, side in
            catalogue.colour(for: part) * (side == "right" ? 0.88 : 1)
        }
        let areaColour: (String, String) -> SIMD3<Float> = { area, side in
            catalogue.colour(for: area) * (side == "right" ? 0.88 : 1)
        }
        switch command {
        case "bones":
            let shaded = figure.skin.flatMap { face -> [Paint] in
                let colour = Palette.colour(for: figure.bone(face))
                return Mesh.triangles(face).map {
                    Paint(
                        figure.positions[$0.0], figure.positions[$0.1], figure.positions[$0.2],
                        colour: colour)
                }
            }
            try sheet(shaded, views: View.standard(figure), name: "\(code)-bones.png")
        case "parts":
            let missing = catalogue.modelParts.flatMap { part in
                ["left", "right"].map { Pieces.Key(part: part.code, side: $0) }
            }.filter { pieces.triangles[$0] == nil }
            print(code, "pieces", pieces.keys.count, "missing", missing.map(\.primName))
            try sheet(
                paints(pieces) { partColour($0.part, $0.side) }, views: View.standard(figure),
                name: "\(code)-parts.png")
        case "contrast":
            // Every pair of touching parts (left side; the right mirrors it), weakest first.
            let pairs = Contrast.touching(pieces).filter {
                $0.0.side == "left" && $0.1.side == "left"
            }
            let rows = pairs.map { a, b, _ in
                (
                    a.part, b.part,
                    Contrast.deltaE(
                        Contrast.lab(catalogue.colour(for: a.part)),
                        Contrast.lab(catalogue.colour(for: b.part)))
                )
            }.sorted { $0.2 < $1.2 }
            print(code, "touching pairs", rows.count, "below 20:", rows.filter { $0.2 < 20 }.count)
            for row in rows where row.2 < 25 {
                print(String(format: "  %5.1f  %@ | %@", row.2, row.0, row.1))
            }
        case "build":
            let usdz = try Exporter.write(pieces, to: output)
            let size = (try? FileManager.default.attributesOfItem(atPath: usdz.path)[.size]) ?? 0
            print(code, usdz.lastPathComponent, size, "bytes")
            let outline = Outliner.outline(pieces)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let json = try encoder.encode(outline)
            try json.write(to: output.appending(path: "\(code)-outline.json"))
            print(code, "outline", json.count, "bytes")
            // Pictures for approval: the plain figure, areas in 3D, and the flat outlines.
            let plain = paints(pieces) { _ in SIMD3(0.84, 0.84, 0.86) }
            let name = code == "figure_1" ? "Figure 1" : "Figure 2"
            for view in View.standard(figure).prefix(4) {
                if let image = Renderer.render(plain, view: view, size: 700) {
                    looks.append(("\(name), \(view.name)", image))
                }
            }
            try sheet(
                paints(pieces) { key in areaColour(pieces.area(of: key).part, key.side) },
                views: Array(View.standard(figure).prefix(4)), name: "\(code)-areas.png")
            var flat: [(String, CGImage)] = []
            for view in outline.views {
                for level in ["areas", "parts"] {
                    let shapes = level == "areas" ? view.areas : view.parts
                    let image = Renderer.drawOutline(
                        shapes, silhouette: view.silhouette, size: 700
                    ) { shape in
                        level == "areas"
                            ? areaColour(shape.part, shape.side)
                            : partColour(shape.part, shape.side)
                    }
                    if let image { flat.append(("Flat \(view.view), \(level)", image)) }
                }
            }
            try Renderer.contactSheet(
                flat, columns: 6, tile: 700, to: output.appending(path: "\(code)-flat.png"))
        default:
            print("unknown command \(command)")
            exit(2)
        }
    }
    if !looks.isEmpty {
        try Renderer.contactSheet(
            looks, columns: 4, tile: 700, to: output.appending(path: "figures.png"))
    }
} catch {
    print("body-model: \(error)")
    exit(1)
}
