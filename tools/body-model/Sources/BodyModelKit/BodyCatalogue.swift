// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// The body part of the app's catalogue (`docs/spec/catalogue.json`): the clinical areas and
/// the parts in each, so the model is cut to exactly the codes the app stores.
public struct BodyCatalogue: Sendable {
    public struct Area: Sendable, Decodable {
        public let code: String
        public let onModel: Bool
        public let parts: [String]
    }

    public struct Part: Sendable, Decodable {
        public let code: String
        public let area: String?
        public let sides: String
        public let onModel: Bool
    }

    private struct File: Decodable {
        let bodyAreas: [Area]
        let bodyParts: [Part]
    }

    public let areas: [Area]
    public let parts: [Part]

    public init(json data: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: data)
        areas = file.bodyAreas
        parts = file.bodyParts
    }

    /// The parts that must be on the model.
    public var modelParts: [Part] {
        parts.filter { $0.onModel && $0.area != nil }
    }

    public func area(of part: String) -> String? {
        parts.first { $0.code == part }?.area
    }

    /// One soft colour per clinical area, picked by hand so that areas that touch never share a
    /// colour family (arm and hand, trunk and leg, head and face).
    public static let areaColours: [String: SIMD3<Float>] = [
        "body.area.upper_face": rgb(0xE8826B),  // coral
        "body.area.lower_face": rgb(0xE8B64F),  // honey
        "body.area.tongue": rgb(0xC85A6E),  // rose red
        "body.area.head_neck": rgb(0x9A7CC4),  // lavender
        "body.area.hand": rgb(0x3FA796),  // teal
        "body.area.arm": rgb(0x5FA8E0),  // sky
        "body.area.trunk": rgb(0x8CBF7E),  // sage
        "body.area.leg": rgb(0x6E7FD6),  // periwinkle
        "body.area.foot": rgb(0xD987A8),  // dusty rose
    ]

    /// How each part in an area is shaded, by its place in the area's list: lighter (towards
    /// white) or deeper, alternating, so parts listed next to each other (mostly neighbours on the
    /// body, like the fingers) stand apart.
    static let partShades: [Float] = [0, 0.32, -0.3, 0.46, -0.42, 0.18, -0.16, 0.4]

    static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(
            Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255,
            Float(hex & 0xFF) / 255)
    }

    /// Part colours chosen by `body-model palette` from the parts that touch on both figures
    /// (see `Contrast.choose`); a part not listed falls back to a shade of its area's colour.
    public static let partColours: [String: SIMD3<Float>] = [
        "body.top_of_head": rgb(0x9B9CEF),
        "body.back_of_head": rgb(0xEDD5F0),
        "body.forehead": rgb(0xBC5F6B),
        "body.temple": rgb(0xB76A33),
        "body.eyebrow": rgb(0xFAD3D5),
        "body.eyelid": rgb(0xB76A33),
        "body.eye": rgb(0xDE816C),
        "body.ear": rgb(0xA266AA),
        "body.nose": rgb(0x8E8215),
        "body.cheek": rgb(0xE6E1AF),
        "body.upper_lip": rgb(0xB26E26),
        "body.lower_lip": rgb(0x8E8215),
        "body.corner_of_mouth": rgb(0xF4D8C0),
        "body.jaw_chin": rgb(0xB26E26),
        "body.throat": rgb(0x8E7890),
        "body.back_of_neck": rgb(0x946BB7),
        "body.shoulder": rgb(0x148BBC),
        "body.upper_arm": rgb(0xCFDFFD),
        "body.elbow": rgb(0x5A7EC8),
        "body.forearm": rgb(0x38B6DD),
        "body.wrist": rgb(0x299668),
        "body.palm": rgb(0xB9ECD0),
        "body.back_of_hand": rgb(0x60898B),
        "body.thumb": rgb(0x299668),
        "body.index_finger": rgb(0x299668),
        "body.middle_finger": rgb(0xABECEF),
        "body.ring_finger": rgb(0x299668),
        "body.little_finger": rgb(0x87DFE4),
        "body.chest": rgb(0x2D9666),
        "body.abdomen": rgb(0xDAE3C2),
        "body.side_of_trunk": rgb(0x798A2B),
        "body.upper_back": rgb(0x2D9666),
        "body.lower_back": rgb(0xC6E8D3),
        "body.pelvis": rgb(0x2D9666),
        "body.buttock": rgb(0xC7D697),
        "body.hip": rgb(0xDFD9FA),
        "body.thigh": rgb(0x4983C6),
        "body.knee": rgb(0xDFD9FA),
        "body.shin": rgb(0x6FAAF0),
        "body.calf": rgb(0x817B99),
        "body.ankle": rgb(0xFBD3D5),
        "body.heel": rgb(0xBD5F6A),
        "body.sole": rgb(0xFBD3D5),
        "body.top_of_foot": rgb(0xAB639D),
        "body.big_toe": rgb(0xBD5F6A),
        "body.other_toes": rgb(0xF1B9E4),
    ]

    /// The colour of an area, or of a part.
    public func colour(for code: String) -> SIMD3<Float> {
        if let colour = Self.areaColours[code] { return colour }
        if let colour = Self.partColours[code] { return colour }
        guard let area = area(of: code), let base = Self.areaColours[area],
            let index = areas.first(where: { $0.code == area })?.parts.firstIndex(of: code)
        else { return SIMD3(0.6, 0.6, 0.62) }
        let shade = Self.partShades[index % Self.partShades.count]
        return shade >= 0
            ? base + (SIMD3(repeating: 1) - base) * shade
            : base * (1 + shade * 0.75)
    }
}
