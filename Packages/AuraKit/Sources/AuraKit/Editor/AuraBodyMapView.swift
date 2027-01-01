// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import RealityKit
    import SwiftUI

    /// Which way the figure faces the viewer. "Their left" is the person's own left: the
    /// figure is seen from that side.
    public enum AuraBodyFacing: String, CaseIterable, Sendable, Hashable {
        case front, back, theirLeft, theirRight

        /// The camera's turn around the figure (radians); the figure faces +z, its left is +x.
        var yaw: Float {
            switch self {
            case .front: 0
            case .back: .pi
            case .theirLeft: .pi / 2
            case .theirRight: -.pi / 2
            }
        }

        var title: LocalizedStringKey {
            switch self {
            case .front: "Front"
            case .back: "Back"
            case .theirLeft: "Their Left"
            case .theirRight: "Their Right"
            }
        }
    }

    /// How one piece of the model is drawn.
    public enum AuraBodyPaint: Sendable, Equatable {
        case plain, marked, faded
        case tone(Int)
        /// The heat map: 0…1 on the sequential scale.
        case heat(Double)
    }

    /// One of the two body figures in 3D (N8c.3), turned by dragging, zoomed by pinching, with
    /// a tap on a piece reported as its part and side. The pieces' colours come from `paint`;
    /// `focus` frames one area on one side (or the whole figure when `nil`). The figure files
    /// come from the app (`auraBodyFigures`), so the Watch and widgets never carry them.
    struct AuraBodyMapView: View {
        let figures: AuraBodyFigures
        let figure: String
        let catalogue: Catalogue
        var focus: BodyPlace?
        @Binding var facing: AuraBodyFacing?
        /// Goes up to put the view back to the whole figure from the front.
        var resetToken = 0
        let paint: (_ part: String, _ side: String) -> AuraBodyPaint
        var onTap: ((_ part: String, _ side: String) -> Void)?

        @State private var scene = AuraBodyScene()
        @State private var failed = false
        @State private var dragStart: SIMD2<Float>?
        @State private var pinchStart: Float?
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            if failed {
                ContentUnavailableView(
                    "The 3D Figure Could Not Be Shown", systemImage: "figure.stand",
                    description: Text("The list gives the same choices."))
            } else {
                realityView
            }
        }

        private var realityView: some View {
            RealityView { content in
                content.camera = .virtual
                guard let url = figures.model(figure), await scene.load(url) else {
                    failed = true
                    return
                }
                content.add(scene.root)
                content.add(scene.camera)
                scene.frame(focus: nil, catalogue: catalogue, animated: false)
                await scene.makeTappable()
            } update: { _ in
                scene.apply(paint, dark: colorScheme == .dark)
                if scene.focus != focus {
                    scene.frame(focus: focus, catalogue: catalogue, animated: !reduceMotion)
                }
            } placeholder: {
                ProgressView()
            }
            .gesture(
                SpatialTapGesture().targetedToAnyEntity().onEnded { value in
                    guard let piece = AuraBodyScene.piece(of: value.entity) else { return }
                    onTap?(piece.part, piece.side)
                }
            )
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        let start = dragStart ?? SIMD2(scene.yaw, scene.pitch)
                        dragStart = start
                        // A full drag across 300 points turns the figure about half a turn.
                        scene.yaw = start.x - Float(value.translation.width) / 300 * .pi
                        scene.pitch = min(
                            0.9, max(-0.9, start.y + Float(value.translation.height) / 400 * .pi))
                        scene.place(animated: false)
                        if facing != nil { facing = nil }
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        let start = pinchStart ?? scene.zoom
                        pinchStart = start
                        scene.zoom = min(4, max(0.6, start * Float(value.magnification)))
                        scene.place(animated: false)
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            .onChange(of: facing) {
                guard let facing else { return }
                scene.yaw = facing.yaw
                scene.pitch = 0
                scene.place(animated: !reduceMotion)
            }
            .onChange(of: resetToken) {
                scene.yaw = 0
                scene.pitch = 0
                scene.zoom = 1
                scene.place(animated: !reduceMotion)
            }
        }
    }

    /// The figure's entities and the camera. Not observed: the view drives it directly.
    @MainActor final class AuraBodyScene {
        struct Piece {
            let entity: ModelEntity
            let part: String
            let side: String
        }

        let root = Entity()
        let camera = Entity()
        private(set) var pieces: [Piece] = []
        private var painted: [ObjectIdentifier: AuraBodyPaint] = [:]
        private var darkPainted: Bool?
        private(set) var focus: BodyPlace?
        private var centre = SIMD3<Float>.zero
        private var radius: Float = 1
        var yaw: Float = 0
        var pitch: Float = 0
        var zoom: Float = 1
        private let fieldOfView: Float = 30

        init() {
            var lens = PerspectiveCameraComponent()
            lens.fieldOfViewInDegrees = fieldOfView
            lens.near = 0.05
            lens.far = 500
            camera.components.set(lens)
            // A soft key light from above and to one side, travelling with the camera.
            let light = Entity()
            light.components.set(DirectionalLightComponent(color: .white, intensity: 2200))
            light.orientation =
                simd_quatf(angle: -0.35, axis: [1, 0, 0])
                * simd_quatf(angle: 0.3, axis: [0, 1, 0])
            camera.addChild(light)
        }

        /// The part and side a piece's entity stands for (`body__palm__left`).
        static func piece(of entity: Entity) -> (part: String, side: String)? {
            let words = entity.name.components(separatedBy: "__")
            guard words.count >= 3, let side = words.last, side == "left" || side == "right"
            else { return nil }
            return (words.dropLast().joined(separator: "."), side)
        }

        func load(_ url: URL) async -> Bool {
            guard let model = try? await Entity(contentsOf: url) else { return false }
            root.addChild(model)
            var found: [Piece] = []
            func walk(_ entity: Entity) {
                if let mesh = entity as? ModelEntity, let piece = Self.piece(of: mesh) {
                    found.append(Piece(entity: mesh, part: piece.part, side: piece.side))
                }
                for child in entity.children { walk(child) }
            }
            walk(model)
            pieces = found
            return !found.isEmpty
        }

        /// Collision shapes from each piece's own mesh, so a tap lands on the part under it.
        func makeTappable() async {
            for piece in pieces {
                guard let mesh = piece.entity.model?.mesh,
                    let shape = try? await ShapeResource.generateStaticMesh(from: mesh)
                else { continue }
                piece.entity.components.set(CollisionComponent(shapes: [shape], isStatic: true))
                piece.entity.components.set(InputTargetComponent())
                // iPad (N19, X-204): the piece under the pointer or a hovering Apple Pencil is
                // highlighted, so it is clear which one a tap marks. A touch with the Pencil is a
                // tap, as with a finger.
                piece.entity.components.set(HoverEffectComponent())
            }
        }

        func apply(_ paint: (String, String) -> AuraBodyPaint, dark: Bool) {
            let redrawAll = darkPainted != dark
            darkPainted = dark
            for piece in pieces {
                let id = ObjectIdentifier(piece.entity)
                let wanted = paint(piece.part, piece.side)
                guard redrawAll || painted[id] != wanted else { continue }
                painted[id] = wanted
                piece.entity.model?.materials = [Self.material(wanted, dark: dark)]
            }
        }

        static func material(_ paint: AuraBodyPaint, dark: Bool) -> SimpleMaterial {
            let rgb: AuraBodyColours.RGB =
                switch paint {
                case .plain: AuraBodyColours.plain
                case .marked: AuraBodyColours.marked
                case .faded: AuraBodyColours.faded(dark: dark)
                case .tone(let index):
                    AuraBodyColours.tones[index % AuraBodyColours.tones.count]
                case .heat(let level): AuraBodyColours.heat(level)
                }
            let colour = UIColor(
                red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
            return SimpleMaterial(color: colour, roughness: 0.8, isMetallic: false)
        }

        /// Frames the whole figure, or one area on one side.
        func frame(focus: BodyPlace?, catalogue: Catalogue, animated: Bool) {
            self.focus = focus
            let chosen = pieces.filter { piece in
                guard let focus else { return true }
                let area = catalogue.clinicalArea(of: piece.part)
                let side = catalogue.sideKind(of: focus.part).hasSide ? piece.side : nil
                return area == focus.part && side == focus.side
            }
            var bounds: BoundingBox?
            for piece in chosen {
                let box = piece.entity.visualBounds(relativeTo: nil)
                bounds = bounds.map { $0.union(box) } ?? box
            }
            guard let bounds else { return }
            centre = bounds.center
            radius = max(length(bounds.extents) / 2, 0.01)
            zoom = 1
            if focus != nil {
                // Turn towards the side the area faces, so it is in view.
                if let side = focus?.side, catalogue.sideKind(of: focus?.part ?? "") == .paired {
                    yaw = side == "left" ? .pi / 4 : -.pi / 4
                }
            }
            place(animated: animated)
        }

        /// Puts the camera on its orbit around the framed centre.
        func place(animated: Bool) {
            let half = fieldOfView / 2 * .pi / 180
            let distance = radius / sin(half) / zoom * 1.05
            let direction = SIMD3<Float>(
                sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
            let target = Entity()
            target.look(at: centre, from: centre + direction * distance, relativeTo: nil)
            if animated {
                camera.move(
                    to: target.transform, relativeTo: nil, duration: 0.45,
                    timingFunction: .easeInOut)
            } else {
                camera.transform = target.transform
            }
        }
    }
#endif
