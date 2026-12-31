// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import Foundation

/// Gives every skin face a body part from the catalogue (`body.palm`) and a side (`left` or
/// `right`, from which side of the middle its centre lies). First the MakeHuman bone with the most
/// weight says roughly where the face is; then rules measured from the figure's own joints and
/// landmarks decide the finer part (palm or back of the hand, shin or calf, chest or upper back,
/// forehead or top of the head). Tuned by looking at the preview pictures.
public struct Labeller: Sendable {
    public let figure: Figure
    private let eye: SIMD3<Float>
    private let mouthY: Float
    private let mouthCornerX: Float
    private let browTop: Float
    private let earX: Float
    private let earFrontZ: Float
    private let earBackZ: Float

    public init(figure: Figure) {
        self.figure = figure
        eye = figure.joint("l-eye")
        var lower: [Float] = []
        var upper: [Float] = []
        var corner: Float = 0
        var brow: Float = figure.joint("l-eye").y + 0.25
        var headX: Float = 0
        for face in figure.skin {
            let c = figure.centre(face)
            guard c.x >= 0 else { continue }
            switch figure.bone(face) {
            case "oris01", "oris07.L": lower.append(c.y)
            case "oris05", "oris03.L": upper.append(c.y)
            case "oculi01.L": brow = max(brow, c.y)
            case "head": headX = max(headX, c.x)
            default: break
            }
            if ["oris03.L", "oris07.L"].contains(figure.bone(face)) { corner = max(corner, c.x) }
        }
        mouthY = ((lower.max() ?? eye.y - 0.7) + (upper.min() ?? eye.y - 0.6)) / 2
        mouthCornerX = corner
        browTop = brow
        earX = headX - 0.2
        earFrontZ = eye.z - 0.85
        earBackZ = eye.z - 1.45
    }

    /// The part and side of a skin face.
    public func label(_ face: [Int]) -> (part: String, side: String) {
        let c = figure.centre(face)
        let side = c.x >= 0 ? "left" : "right"
        // Rules are written for the left half; the right half is its mirror.
        let q = SIMD3(abs(c.x), c.y, c.z)
        var n = figure.normal(face)
        n.x = c.x >= 0 ? n.x : -n.x
        let bone = figure.bone(face).replacingOccurrences(of: ".R", with: ".L")
        return (part(bone: bone, q: q, n: n), side)
    }

    private func j(_ name: String) -> SIMD3<Float> {
        figure.joint(name)
    }

    private func distance(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        let d = a - b
        return (d * d).sum().squareRoot()
    }

    private func part(bone: String, q: SIMD3<Float>, n: SIMD3<Float>) -> String {
        let name = bone.replacingOccurrences(of: ".L", with: "")
        if isShoulder(q: q, bone: name) { return "body.shoulder" }
        switch name {
        case _ where name.hasPrefix("finger"):
            return
                [
                    "1": "body.thumb", "2": "body.index_finger", "3": "body.middle_finger",
                    "4": "body.ring_finger", "5": "body.little_finger",
                ][
                    String(name.dropFirst("finger".count).prefix(1))] ?? "body.palm"
        case _ where name.hasPrefix("metacarpal"), "wrist":
            return hand(q: q, n: n)
        case "lowerarm01", "lowerarm02", "upperarm01", "upperarm02":
            if distance(q, j("l-elbow")) < 0.55 { return "body.elbow" }
            if name.hasPrefix("lowerarm") {
                return distance(q, j("l-hand")) < 0.3 ? "body.wrist" : "body.forearm"
            }
            return "body.upper_arm"
        case "shoulder01":
            return "body.shoulder"
        case "clavicle":
            if q.x > j("l-clavicle").x + 0.55 * (j("l-shoulder").x - j("l-clavicle").x) {
                return "body.shoulder"
            }
            return trunk(q: q, n: n)
        case _ where name.hasPrefix("toe1"):
            return "body.big_toe"
        case _ where name.hasPrefix("toe"):
            return "body.other_toes"
        case "foot":
            return foot(q: q, n: n)
        case "lowerleg01", "lowerleg02":
            if distance(q, j("l-knee")) < 0.6 { return "body.knee" }
            if q.y < j("l-ankle").y + 0.25 { return "body.ankle" }
            return q.z > lowerLegAxisZ(at: q.y) ? "body.shin" : "body.calf"
        case "upperleg01", "upperleg02", "pelvis":
            return upperLeg(q: q, n: n, bone: name)
        case "breast", "spine01", "spine02", "spine03", "spine04", "spine05", "root":
            return trunk(q: q, n: n)
        case "neck01", "neck02", "neck03":
            return q.z > j("neck").z + 0.15 ? "body.throat" : "body.back_of_neck"
        default:
            return head(bone: name, q: q, n: n)
        }
    }

    /// The round of the shoulder: near the shoulder joint, on the outer side of the collarbone.
    private func isShoulder(q: SIMD3<Float>, bone: String) -> Bool {
        guard ["upperarm01", "clavicle", "spine01", "spine02", "breast"].contains(bone) else {
            return false
        }
        let shoulder = j("l-shoulder")
        return distance(q, shoulder) < 0.85 && q.x > shoulder.x - 0.3
    }

    // MARK: Hand and foot

    private func hand(q: SIMD3<Float>, n: SIMD3<Float>) -> String {
        let along = normalised(j("l-finger-3-1") - j("l-hand"))
        if ((q - j("l-hand")) * along).sum() < 0.02 { return "body.wrist" }
        // The palm faces the way the fingers curl: across the knuckles, crossed with along.
        let across = normalised(j("l-finger-2-1") - j("l-finger-5-1"))
        var palm = normalised(cross(along, across))
        let thumbTip = j("l-finger-1-4") - j("l-hand")
        if (palm * thumbTip).sum() < 0 { palm = -palm }
        return (n * palm).sum() > 0 ? "body.palm" : "body.back_of_hand"
    }

    private func foot(q: SIMD3<Float>, n: SIMD3<Float>) -> String {
        let ankle = j("l-ankle")
        if q.y > ankle.y - 0.15 { return "body.ankle" }
        if n.y < -0.6 { return "body.sole" }
        if q.z < ankle.z + 0.1 { return "body.heel" }
        if distance(q, ankle) < 0.45 { return "body.ankle" }
        return "body.top_of_foot"
    }

    // MARK: Legs and trunk

    private func lowerLegAxisZ(at y: Float) -> Float {
        let knee = j("l-knee")
        let ankle = j("l-ankle")
        let t = max(0, min(1, (knee.y - y) / max(knee.y - ankle.y, 0.01)))
        return knee.z + (ankle.z - knee.z) * t - 0.1
    }

    private func upperLeg(q: SIMD3<Float>, n: SIMD3<Float>, bone: String) -> String {
        let hip = j("l-upper-leg")
        if distance(q, j("l-knee")) < 0.6 { return "body.knee" }
        if n.z < -0.25 && q.y > hip.y - 1.6 { return "body.buttock" }
        if q.y > hip.y - 0.9 && n.x > 0.55 { return "body.hip" }
        if bone == "pelvis" || (q.y > hip.y - 0.45 && q.x < hip.x) {
            return n.z < 0 ? "body.buttock" : "body.pelvis"
        }
        return "body.thigh"
    }

    private func trunk(q: SIMD3<Float>, n: SIMD3<Float>) -> String {
        let chestBottom = j("spine-2").y + 0.35
        let waist = j("spine-4").y
        if n.x > 0.75 && q.y < j("l-shoulder").y - 0.8 && q.y > waist {
            return "body.side_of_trunk"
        }
        if n.z >= 0 {
            if q.y > chestBottom { return "body.chest" }
            if q.y > waist + 0.1 { return "body.abdomen" }
            return "body.pelvis"
        }
        if q.y > chestBottom { return "body.upper_back" }
        if q.y > waist - 0.2 { return "body.lower_back" }
        return "body.buttock"
    }

    // MARK: Head and face

    private func head(bone: String, q: SIMD3<Float>, n: SIMD3<Float>) -> String {
        switch bone {
        case "eye": return "body.eye"
        case "orbicularis03", "orbicularis04": return "body.eyelid"
        case "oculi01": return "body.eyebrow"
        case "oris01", "oris05", "oris03", "oris07":
            if isMouthCorner(q) { return "body.corner_of_mouth" }
            return q.y > mouthY ? "body.upper_lip" : "body.lower_lip"
        case "risorius03", "levator05":
            if isMouthCorner(q) { return "body.corner_of_mouth" }
            return q.y > mouthY ? "body.cheek" : "body.jaw_chin"
        case "jaw":
            return n.y < -0.55 || q.y < mouthY - 0.42 ? "body.throat" : "body.jaw_chin"
        default:
            break
        }
        // The head bone: the rest of the face and skull, by landmarks.
        let front = q.z > earFrontZ
        if isNose(q: q, n: n) { return "body.nose" }
        if bone == "levator06" { return q.x < 0.17 ? "body.upper_lip" : "body.cheek" }
        if q.x > earX && q.y < eye.y + 0.3 && q.y > eye.y - 0.75 && q.z < earFrontZ + 0.2
            && q.z > earBackZ
        {
            return "body.ear"
        }
        if q.y < mouthY - 0.15 {
            if front { return n.y < -0.55 ? "body.throat" : "body.jaw_chin" }
            return "body.back_of_neck"
        }
        if !front {
            return q.y > eye.y + 0.75 && n.y > 0.5 ? "body.top_of_head" : "body.back_of_head"
        }
        if n.y > 0.6 || q.y > browTop + 0.9 { return "body.top_of_head" }
        if q.y > eye.y + 0.15, q.y < browTop - 0.02, abs(q.x - eye.x) < 0.2, n.z > 0.45 {
            return "body.eyebrow"
        }
        if q.y > browTop - 0.05 {
            return q.x > eye.x + 0.2 ? "body.temple" : "body.forehead"
        }
        if q.x > eye.x + 0.22 && q.y > eye.y - 0.15 { return "body.temple" }
        if q.y > eye.y - 0.12 && q.x < 0.11 && q.y < eye.y + 0.08 { return "body.nose" }
        if q.y > eye.y + 0.08 && q.x < 0.11 { return "body.forehead" }
        return q.y > mouthY ? "body.cheek" : "body.jaw_chin"
    }

    private func isMouthCorner(_ q: SIMD3<Float>) -> Bool {
        let dx = q.x - mouthCornerX
        let dy = q.y - mouthY
        return dx * dx + dy * dy < 0.08 * 0.08
    }

    private func isNose(q: SIMD3<Float>, n: SIMD3<Float>) -> Bool {
        guard q.y < eye.y - 0.1, q.y > mouthY + 0.12 else { return false }
        let halfWidth: Float = q.y < mouthY + 0.35 ? 0.2 : 0.13
        return q.x < halfWidth && q.z > eye.z - 0.02
    }
}

func normalised(_ v: SIMD3<Float>) -> SIMD3<Float> {
    let length = (v * v).sum().squareRoot()
    return length > 0 ? v / length : v
}

func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
