// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation
import ModelIO

/// Writes a figure as USD through Model I/O: a root `body`, one node per clinical area and side
/// (`body__area__hand__left`), and in it one mesh per part and side (`body__palm__left`), with
/// smooth normals, in metres, standing on y = 0 and facing +z. No material: the app colours
/// pieces itself.
public enum Exporter {
    public static func asset(_ pieces: Pieces) -> MDLAsset {
        let figure = pieces.figure
        let normals = pieces.vertexNormals()
        let ground = figure.joint("ground").y
        let scale: Float = 0.1
        func place(_ p: SIMD3<Float>) -> SIMD3<Float> {
            SIMD3(p.x * scale, (p.y - ground) * scale, p.z * scale)
        }

        let allocator = MDLMeshBufferDataAllocator()
        let descriptor = MDLVertexDescriptor()
        descriptor.attributes[0] = MDLVertexAttribute(
            name: MDLVertexAttributePosition, format: .float3, offset: 0, bufferIndex: 0)
        descriptor.attributes[1] = MDLVertexAttribute(
            name: MDLVertexAttributeNormal, format: .float3, offset: 12, bufferIndex: 0)
        descriptor.layouts[0] = MDLVertexBufferLayout(stride: 24)

        let root = MDLObject()
        root.name = "body"
        var areaNodes: [Pieces.Key: MDLObject] = [:]
        for key in pieces.keys {
            guard let triangles = pieces.triangles[key] else { continue }
            var local: [Int32: UInt16] = [:]
            var vertexData: [Float] = []
            var indices: [UInt16] = []
            for triangle in triangles {
                for corner in [triangle.x, triangle.y, triangle.z] {
                    if let index = local[corner] {
                        indices.append(index)
                        continue
                    }
                    let index = UInt16(local.count)
                    local[corner] = index
                    let p = place(pieces.positions[Int(corner)])
                    let n = normals[Int(corner)]
                    vertexData += [p.x, p.y, p.z, n.x, n.y, n.z]
                    indices.append(index)
                }
            }
            let vertexBuffer = allocator.newBuffer(
                with: vertexData.withUnsafeBufferPointer { Data(buffer: $0) }, type: .vertex)
            let indexBuffer = allocator.newBuffer(
                with: indices.withUnsafeBufferPointer { Data(buffer: $0) }, type: .index)
            let submesh = MDLSubmesh(
                indexBuffer: indexBuffer, indexCount: indices.count, indexType: .uInt16,
                geometryType: .triangles, material: nil)
            let mesh = MDLMesh(
                vertexBuffer: vertexBuffer, vertexCount: local.count, descriptor: descriptor,
                submeshes: [submesh])
            mesh.name = key.primName

            let areaKey = pieces.area(of: key)
            let node: MDLObject
            if let existing = areaNodes[areaKey] {
                node = existing
            } else {
                node = MDLObject()
                node.name = areaKey.primName
                areaNodes[areaKey] = node
                root.addChild(node)
            }
            node.addChild(mesh)
        }
        let asset = MDLAsset(bufferAllocator: allocator)
        asset.add(root)
        return asset
    }

    /// Writes the figure as text USD with Model I/O, adds the stage's unit (Model I/O does not
    /// write `metersPerUnit`), converts it to binary with Apple's `usdcat`, packs `<code>.usdz`
    /// with `usdzip` and checks it with `usdchecker` (all three in macOS).
    public static func write(_ pieces: Pieces, to folder: URL) throws -> URL {
        let code = pieces.figure.code
        let usda = folder.appending(path: "\(code).usda")
        let usdc = folder.appending(path: "\(code).usdc")
        let usdz = folder.appending(path: "\(code).usdz")
        for url in [usda, usdc, usdz] { try? FileManager.default.removeItem(at: url) }
        try asset(pieces).export(to: usda)
        var text = try String(contentsOf: usda, encoding: .utf8)
        guard let range = text.range(of: "upAxis = \"Y\"") else {
            throw SourceError.missing("upAxis in \(usda.path)")
        }
        text.replaceSubrange(range, with: "metersPerUnit = 1\n    upAxis = \"Y\"")
        text = text.replacingOccurrences(
            of: "string creator = \"Model IO export preview 1.10\"",
            with: "string creator = \"AuraTrack7 tools/body-model from MakeHuman CC0\"")
        try text.write(to: usda, atomically: true, encoding: .utf8)
        try run(
            "/usr/bin/usdcat", [usda.lastPathComponent, "-o", usdc.lastPathComponent], in: folder)
        try run("/usr/bin/usdzip", [usdz.lastPathComponent, usdc.lastPathComponent], in: folder)
        try run("/usr/bin/usdchecker", [usdz.lastPathComponent], in: folder)
        try FileManager.default.removeItem(at: usda)
        try FileManager.default.removeItem(at: usdc)
        return usdz
    }

    static func run(_ tool: String, _ arguments: [String], in folder: URL) throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.currentDirectoryURL = folder
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SourceError.missing("\(tool) \(arguments.joined(separator: " ")) succeeded")
        }
    }
}
