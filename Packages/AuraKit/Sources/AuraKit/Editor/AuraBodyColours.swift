// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import SwiftUI

/// The body map's colours (N8c, decided 2026-12-30): a neutral figure; marked places in the
/// app's accent colour; zoomed into an area, its finer parts in four calm tones (no two that
/// touch alike) with the rest of the body faded; the heat map and the PDF in one sequential
/// scale. Shared by the 3D map, the flat pictures and the report.
public enum AuraBodyColours {
    /// An sRGB colour, 0…1, usable in SwiftUI, RealityKit and Core Graphics alike.
    public struct RGB: Sendable, Equatable {
        public let red: Double
        public let green: Double
        public let blue: Double

        public init(_ red: Double, _ green: Double, _ blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        public var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }

        func mixed(with other: RGB, _ t: Double) -> RGB {
            RGB(
                red + (other.red - red) * t, green + (other.green - green) * t,
                blue + (other.blue - blue) * t)
        }
    }

    /// The plain figure: a soft warm grey that reads on light and dark backgrounds.
    public static let plain = RGB(0.85, 0.83, 0.80)
    /// Marked: the app's accent colour (AccentColor, #4A6A8A).
    public static let marked = RGB(0x4A / 255, 0x6A / 255, 0x8A / 255)
    /// Sand, sage, lavender, peach: calm, clearly apart from each other and from the accent.
    public static let tones = [
        RGB(0.93, 0.85, 0.71), RGB(0.74, 0.85, 0.74), RGB(0.83, 0.79, 0.93),
        RGB(0.96, 0.78, 0.71),
    ]

    /// The rest of the body while zoomed in: the figure pushed towards the background.
    public static func faded(dark: Bool) -> RGB {
        dark ? RGB(0.30, 0.30, 0.32) : RGB(0.94, 0.93, 0.92)
    }

    /// One of the four tones, by the table the build tool made (`body-model tones`).
    public static func tone(of part: String) -> RGB {
        tones[(toneIndex[part] ?? 0) % tones.count]
    }

    /// The tone of each finer part: no two parts of one area that touch on either figure share
    /// one. Made by `tools/body-model` (`body-model tones`); run it again when the parts change.
    public static let toneIndex: [String: Int] = [
        "body.top_of_head": 0, "body.back_of_head": 1, "body.forehead": 0, "body.temple": 1,
        "body.eyebrow": 2, "body.eyelid": 0, "body.eye": 0, "body.ear": 2, "body.nose": 0,
        "body.cheek": 1, "body.upper_lip": 2, "body.lower_lip": 0, "body.corner_of_mouth": 3,
        "body.jaw_chin": 2, "body.throat": 0, "body.back_of_neck": 2, "body.shoulder": 0,
        "body.upper_arm": 1, "body.elbow": 0, "body.forearm": 2, "body.wrist": 0, "body.palm": 1,
        "body.back_of_hand": 2, "body.thumb": 0, "body.index_finger": 0, "body.middle_finger": 3,
        "body.ring_finger": 0, "body.little_finger": 3, "body.chest": 0, "body.abdomen": 1,
        "body.side_of_trunk": 2, "body.upper_back": 0, "body.lower_back": 1, "body.pelvis": 0,
        "body.buttock": 3, "body.hip": 0, "body.thigh": 1, "body.knee": 0, "body.shin": 1,
        "body.calf": 2, "body.ankle": 0, "body.heel": 1, "body.sole": 0, "body.top_of_foot": 2,
        "body.big_toe": 1, "body.other_toes": 3,
    ]

    /// The heat map's sequential scale, light to deep (one hue family, evenly stepped in
    /// lightness), so more seizures always reads as darker. Level 0…1; 0 means none (the plain
    /// figure is used for none).
    public static let heatStops = [
        RGB(0.97, 0.89, 0.76), RGB(0.94, 0.74, 0.53), RGB(0.87, 0.55, 0.35),
        RGB(0.73, 0.36, 0.22), RGB(0.53, 0.20, 0.13),
    ]

    public static func heat(_ level: Double) -> RGB {
        let t = min(max(level, 0), 1) * Double(heatStops.count - 1)
        let index = min(Int(t), heatStops.count - 2)
        return heatStops[index].mixed(with: heatStops[index + 1], t - Double(index))
    }
}
