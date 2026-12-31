// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
//
// Makes the dark-mode logo mark (2026-12-31, option 3 "Both, subtle"): blacks lifted slightly and a faint
// edge along the dark plumage. Run: swift make-dark-mark.swift <logo-mark.png> <output folder>;
// the app uses logo-mark-3-both.png as LogoMark's dark appearance (logo-mark-dark.png).
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Stops with a message when a Core Graphics call gives nothing (a missing or broken file).
func need<T>(_ value: T?, _ line: Int = #line) -> T {
    guard let value else { fatalError("make-dark-mark: nothing made at line \(line)") }
    return value
}

let args = CommandLine.arguments
let input = URL(fileURLWithPath: args[1]), out = URL(fileURLWithPath: args[2])

func load(_ url: URL) -> CGImage {
    let src = need(CGImageSourceCreateWithURL(url as CFURL, nil))
    return need(CGImageSourceCreateImageAtIndex(src, 0, nil))
}
func save(_ image: CGImage, _ name: String) {
    let dest = need(
        CGImageDestinationCreateWithURL(
            out.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}
let space = need(CGColorSpace(name: CGColorSpace.sRGB))

/// Straight (not premultiplied) RGBA floats.
struct Pixels {
    var w: Int, h: Int
    var p: [Float]  // r g b a
    init(_ image: CGImage) {
        w = image.width; h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = need(
            CGContext(
                data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        p = [Float](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            let a = Float(bytes[i * 4 + 3]) / 255
            p[i * 4 + 3] = a
            for c in 0..<3 { p[i * 4 + c] = a > 0 ? Float(bytes[i * 4 + c]) / 255 / a : 0 }
        }
    }
    func image() -> CGImage {
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            let a = max(0, min(1, p[i * 4 + 3]))
            bytes[i * 4 + 3] = UInt8((a * 255).rounded())
            for c in 0..<3 {
                bytes[i * 4 + c] = UInt8((max(0, min(1, p[i * 4 + c])) * a * 255).rounded())
            }
        }
        let ctx = need(
            CGContext(
                data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return need(ctx.makeImage())
    }
    func lum(_ i: Int) -> Float {
        0.2126 * p[i * 4] + 0.7152 * p[i * 4 + 1] + 0.0722 * p[i * 4 + 2]
    }
}

func smooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = max(0, min(1, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
}

/// Lifts the blacks to a warm charcoal, keeping the shading: 0 maps to `t`, 1 stays 1, and
/// only dark pixels are touched (the yellow, orange and eye stay).
func lift(_ px: Pixels, _ t: [Float]) -> Pixels {
    var q = px
    for i in 0..<(px.w * px.h) where px.p[i * 4 + 3] > 0 {
        let w = 1 - smooth(0.22, 0.5, px.lum(i))
        for c in 0..<3 {
            let v = px.p[i * 4 + c]
            q.p[i * 4 + c] = v + w * (t[c] + v * (1 - t[c]) - v)
        }
    }
    return q
}

/// A line around the bird: the bird's alpha grown by `r` (soft-edged), minus the bird, under it.
/// With `darkOnly`, only around dark plumage (the tail and back).
func outline(_ px: Pixels, r: Int, colour: [Float], strength: Float, darkOnly: Bool) -> Pixels {
    var source = [Float](repeating: 0, count: px.w * px.h)
    for i in 0..<(px.w * px.h) {
        let a = px.p[i * 4 + 3]
        source[i] = darkOnly ? a * (1 - smooth(0.2, 0.45, px.lum(i))) : a
    }
    var grown = [Float](repeating: 0, count: px.w * px.h)
    let rf = Float(r)
    for y in 0..<px.h {
        for x in 0..<px.w {
            var m: Float = 0
            for dy in -r...r {
                let yy = y + dy
                guard yy >= 0, yy < px.h else { continue }
                for dx in -r...r {
                    let xx = x + dx
                    guard xx >= 0, xx < px.w else { continue }
                    let d = Float(dx * dx + dy * dy).squareRoot()
                    guard d <= rf + 1 else { continue }
                    let fall = max(0, min(1, rf + 1 - d))
                    m = max(m, source[yy * px.w + xx] * fall)
                }
            }
            grown[y * px.w + x] = m
        }
    }
    var q = px
    for i in 0..<(px.w * px.h) {
        let a = px.p[i * 4 + 3]
        let lineA = grown[i] * strength
        // The bird over the line.
        let outA = a + lineA * (1 - a)
        guard outA > 0 else { continue }
        for c in 0..<3 {
            q.p[i * 4 + c] = (px.p[i * 4 + c] * a + colour[c] * lineA * (1 - a)) / outA
        }
        q.p[i * 4 + 3] = outA
    }
    return q
}

let original = Pixels(load(input))
let v1 = lift(original, [0.235, 0.224, 0.212])
let v2 = outline(original, r: 5, colour: [0.62, 0.60, 0.57], strength: 1, darkOnly: false)
let v3 = outline(
    lift(original, [0.16, 0.153, 0.145]), r: 4, colour: [0.55, 0.53, 0.50], strength: 0.85,
    darkOnly: true)
let images = [original.image(), v1.image(), v2.image(), v3.image()]
for (i, name) in ["0-original", "1-charcoal", "2-outline", "3-both"].enumerated() {
    save(images[i], "logo-mark-\(name).png")
}

// The sheet: a row per option; on black and on the grouped dark grey, at 36 and 44 pt (@3x),
// then large; a last column on white for the original.
let titles = ["Original", "1  Charcoal plumage", "2  Fine light outline", "3  Both, subtle"]
let rowH = 420, colW = 400, sheetW = colW * 4 + 520, sheetH = rowH * 4 + 40
let ctx = need(
    CGContext(
        data: nil, width: sheetW, height: sheetH, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
ctx.setFillColor(CGColor(gray: 0.5, alpha: 1));
ctx.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))
ctx.interpolationQuality = .high
func text(_ s: String, _ x: Int, _ y: Int, white: Bool) {
    let font = CTFontCreateWithName("SF Pro Text Semibold" as CFString, 30, nil)
    let attr = NSAttributedString(
        string: s,
        attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String):
                CGColor(gray: white ? 1 : 0, alpha: 1),
        ])
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(CTLineCreateWithAttributedString(attr), ctx)
}
for (row, image) in images.enumerated() {
    let top = sheetH - 20 - (row + 1) * rowH
    let backs: [(CGFloat, Bool)] = [(0, true), (0.11, true)]  // black, #1C1C1E-ish
    for (col, back) in backs.enumerated() {
        let x0 = col * (colW * 2)
        ctx.setFillColor(CGColor(gray: back.0, alpha: 1))
        ctx.fill(CGRect(x: x0, y: top, width: colW * 2, height: rowH))
        // Real sizes: 36 pt and 44 pt at 3x.
        ctx.draw(image, in: CGRect(x: x0 + 30, y: top + 120, width: 108, height: 108))
        ctx.draw(image, in: CGRect(x: x0 + 160, y: top + 110, width: 132, height: 132))
        ctx.draw(image, in: CGRect(x: x0 + 360, y: top + 30, width: 360, height: 360))
        text(titles[row], x0 + 30, top + rowH - 50, white: true)
    }
    // Light mode stays the original.
    let xw = colW * 4
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fill(CGRect(x: xw, y: top, width: 520, height: rowH))
    ctx.draw(images[0], in: CGRect(x: xw + 40, y: top + 120, width: 132, height: 132))
    text("Light: unchanged", xw + 40, top + rowH - 50, white: false)
}
save(need(ctx.makeImage()), "logo-dark-options.png")
print("done")
