// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A camera looking at the figure: turned about the vertical axis, orthographic, framing a box.
public struct View: Sendable {
    public let name: String
    /// Degrees about y: 0 looks at the front, 180 at the back, 90 from the person's left.
    public let turn: Float
    /// The world point in the middle of the picture, and half the height shown, in world units.
    public let centre: SIMD3<Float>
    public let halfHeight: Float
    /// Degrees about the screen's horizontal axis after the turn: -90 looks up from below.
    public let tilt: Float
    /// When set, only triangles this close to the centre are drawn (close-ups of a hand or foot).
    public let radius: Float?

    public init(
        name: String, turn: Float, tilt: Float = 0, centre: SIMD3<Float>, halfHeight: Float,
        radius: Float? = nil
    ) {
        self.name = name
        self.turn = turn
        self.tilt = tilt
        self.centre = centre
        self.halfHeight = halfHeight
        self.radius = radius
    }

    /// Screen x (right), screen y (up) and depth (larger is nearer the camera).
    public func project(_ point: SIMD3<Float>) -> SIMD3<Float> {
        rotate(point - centre)
    }

    /// A direction in camera space (z towards the camera).
    public func rotate(_ p: SIMD3<Float>) -> SIMD3<Float> {
        let angle = turn * .pi / 180
        let x = p.x * cos(angle) - p.z * sin(angle)
        let z = p.x * sin(angle) + p.z * cos(angle)
        let pitch = tilt * .pi / 180
        return SIMD3(x, p.y * cos(pitch) + z * sin(pitch), -p.y * sin(pitch) + z * cos(pitch))
    }

    /// The standard views of a figure, for the contact sheet.
    public static func standard(_ figure: Figure) -> [View] {
        let middle = SIMD3<Float>(0, 0.2, 0.4)
        let head = figure.joint("head") + SIMD3(0, 0.2, 0.6)
        let hand = (figure.joint("l-hand") + figure.joint("l-finger-3-4")) / 2
        let foot = (figure.joint("l-ankle") + figure.joint("l-foot-2")) / 2
        return [
            View(name: "Front", turn: 0, centre: middle, halfHeight: 8.6),
            View(name: "Back", turn: 180, centre: middle, halfHeight: 8.6),
            View(name: "Their Left", turn: 90, centre: middle, halfHeight: 8.6),
            View(name: "Face", turn: 0, centre: head, halfHeight: 1.5),
            View(name: "Face, Their Left", turn: 60, centre: head, halfHeight: 1.5),
            View(name: "Left Hand, Outside", turn: 90, centre: hand, halfHeight: 1.1, radius: 1.3),
            View(name: "Left Hand, Inside", turn: -90, centre: hand, halfHeight: 1.1, radius: 1.3),
            View(name: "Left Foot", turn: 40, centre: foot, halfHeight: 1.2, radius: 1.5),
            View(
                name: "Left Foot, Sole", turn: 0, tilt: 90, centre: foot, halfHeight: 1.2,
                radius: 1.5),
        ]
    }
}

/// A triangle to draw, with its colour (0...1).
public struct Paint: Sendable {
    public let a: SIMD3<Float>
    public let b: SIMD3<Float>
    public let c: SIMD3<Float>
    public let colour: SIMD3<Float>
    /// Smooth normals at the corners; flat shading when nil.
    public let normals: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)?

    public init(
        _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, colour: SIMD3<Float>,
        normals: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)? = nil
    ) {
        self.a = a
        self.b = b
        self.c = c
        self.colour = colour
        self.normals = normals
    }
}

/// A small z-buffer rasteriser for preview pictures (no GPU, no scene framework needed).
public enum Renderer {
    /// Draws the triangles from one view into a square RGBA picture.
    public static func render(_ paints: [Paint], view: View, size: Int) -> CGImage? {
        // Drawn at twice the size and scaled down, so edges are smooth.
        let large = size * 2
        var depth = [Float](repeating: -.infinity, count: large * large)
        var pixels = [UInt8](repeating: 255, count: large * large * 4)
        let scale = Float(large) / (2 * view.halfHeight)
        let half = Float(large) / 2
        for paint in paints {
            if let radius = view.radius {
                let d = (paint.a + paint.b + paint.c) / 3 - view.centre
                guard (d * d).sum() < radius * radius else { continue }
            }
            let flat = view.rotate(simdNormal(paint.a, paint.b, paint.c))
            guard flat.z > 0 else { continue }
            let normals =
                paint.normals.map { (view.rotate($0.0), view.rotate($0.1), view.rotate($0.2)) }
                ?? (flat, flat, flat)
            let corners = [paint.a, paint.b, paint.c].map { point -> SIMD3<Float> in
                let p = view.project(point)
                return SIMD3(half + p.x * scale, half - p.y * scale, p.z)
            }
            fill(
                corners, normals: normals, colour: paint.colour, size: large, depth: &depth,
                pixels: &pixels)
        }
        guard let full = image(pixels, size: large) else { return nil }
        return downscale(full, to: size)
    }

    /// Soft studio light in camera space: a key light from the upper left, a weaker fill from
    /// the right, light from below the horizon kept dim, and a faint sheen.
    static func shade(_ normal: SIMD3<Float>, _ colour: SIMD3<Float>) -> SIMD3<UInt8> {
        let n = normalised(normal)
        let key = normalised(SIMD3<Float>(-0.45, 0.55, 0.7))
        let fill = normalised(SIMD3<Float>(0.6, 0.1, 0.8))
        let diffuse =
            0.62 * max(0, (n * key).sum()) + 0.28 * max(0, (n * fill).sum())
            + 0.08 * (0.5 + 0.5 * n.y)
        let halfway = normalised(key + SIMD3(0, 0, 1))
        let sheen = 0.12 * pow(max(0, (n * halfway).sum()), 24)
        let lit = colour * (0.24 + diffuse) + SIMD3(repeating: sheen)
        func byte(_ v: Float) -> UInt8 {
            UInt8(max(0, min(255, (pow(max(0, v), 1 / 1.15) * 255).rounded())))
        }
        return SIMD3(byte(lit.x), byte(lit.y), byte(lit.z))
    }

    private static func downscale(_ image: CGImage, to size: Int) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        return context.makeImage()
    }

    private static func simdNormal(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>)
        -> SIMD3<Float>
    {
        normalised(cross(b - a, c - a))
    }

    private static func fill(
        _ p: [SIMD3<Float>], normals: (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>),
        colour: SIMD3<Float>, size: Int, depth: inout [Float], pixels: inout [UInt8]
    ) {
        let minX = max(0, Int(min(p[0].x, p[1].x, p[2].x).rounded(.down)))
        let maxX = min(size - 1, Int(max(p[0].x, p[1].x, p[2].x).rounded(.up)))
        let minY = max(0, Int(min(p[0].y, p[1].y, p[2].y).rounded(.down)))
        let maxY = min(size - 1, Int(max(p[0].y, p[1].y, p[2].y).rounded(.up)))
        guard minX <= maxX, minY <= maxY else { return }
        let area = edge(p[0], p[1], p[2].x, p[2].y)
        guard abs(area) > 1e-6 else { return }
        for y in minY...maxY {
            for x in minX...maxX {
                let px = Float(x) + 0.5
                let py = Float(y) + 0.5
                let w0 = edge(p[1], p[2], px, py) / area
                let w1 = edge(p[2], p[0], px, py) / area
                let w2 = 1 - w0 - w1
                guard w0 >= 0, w1 >= 0, w2 >= 0 else { continue }
                let z = w0 * p[0].z + w1 * p[1].z + w2 * p[2].z
                let index = y * size + x
                guard z > depth[index] else { continue }
                depth[index] = z
                let normal = w0 * normals.0 + w1 * normals.1 + w2 * normals.2
                let shaded = shade(normal, colour)
                pixels[index * 4] = shaded.x
                pixels[index * 4 + 1] = shaded.y
                pixels[index * 4 + 2] = shaded.z
                pixels[index * 4 + 3] = 255
            }
        }
    }

    private static func edge(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ x: Float, _ y: Float)
        -> Float
    {
        (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
    }

    private static func image(_ pixels: [UInt8], size: Int) -> CGImage? {
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data) else { return nil }
        return CGImage(
            width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Lays pictures out in a grid with a caption under each, and writes a PNG.
    public static func contactSheet(
        _ tiles: [(caption: String, image: CGImage)], columns: Int, tile: Int, to url: URL
    ) throws {
        let rows = (tiles.count + columns - 1) / columns
        let captionHeight = 36
        let width = columns * tile
        let height = rows * (tile + captionHeight)
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw SourceError.missing("drawing context") }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        let font = CTFontCreateWithName("Helvetica" as CFString, 20, nil)
        for (index, item) in tiles.enumerated() {
            let column = index % columns
            let row = index / columns
            let top = height - row * (tile + captionHeight)
            let frame = CGRect(
                x: column * tile, y: top - tile, width: tile, height: tile)
            context.draw(item.image, in: frame)
            let text = NSAttributedString(
                string: item.caption,
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
                        gray: 0, alpha: 1),
                ])
            let line = CTLineCreateWithAttributedString(text)
            context.textPosition = CGPoint(x: column * tile + 10, y: top - tile - 26)
            CTLineDraw(line, context)
        }
        guard let picture = context.makeImage() else {
            throw SourceError.missing("contact sheet image")
        }
        try writePNG(picture, to: url)
    }

    /// Draws flat outlines (0...1, y down) filled with colours, and the silhouette's edge, as the
    /// app's heat map and PDF page will.
    public static func drawOutline(
        _ shapes: [Outliner.Shape], silhouette: [[[Float]]], size: Int,
        colour: (Outliner.Shape) -> SIMD3<Float>
    ) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
        // Flip so y runs down, as in the outline file.
        context.translateBy(x: 0, y: CGFloat(size))
        context.scaleBy(x: CGFloat(size), y: -CGFloat(size))
        func path(_ loops: [[[Float]]]) -> CGPath {
            let path = CGMutablePath()
            for loop in loops where loop.count >= 3 {
                path.move(to: CGPoint(x: CGFloat(loop[0][0]), y: CGFloat(loop[0][1])))
                for point in loop.dropFirst() {
                    path.addLine(to: CGPoint(x: CGFloat(point[0]), y: CGFloat(point[1])))
                }
                path.closeSubpath()
            }
            return path
        }
        for shape in shapes {
            let c = colour(shape)
            context.setFillColor(
                red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: 1)
            context.addPath(path(shape.paths))
            context.fillPath(using: .evenOdd)
            context.setStrokeColor(gray: 1, alpha: 0.8)
            context.setLineWidth(0.6 / CGFloat(size))
            context.addPath(path(shape.paths))
            context.strokePath()
        }
        context.setStrokeColor(gray: 0.2, alpha: 1)
        context.setLineWidth(1.5 / CGFloat(size))
        context.addPath(path(silhouette))
        context.strokePath()
        return context.makeImage()
    }

    public static func writePNG(_ image: CGImage, to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw SourceError.missing("PNG writer for \(url.path)") }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SourceError.missing("PNG written to \(url.path)")
        }
    }
}
