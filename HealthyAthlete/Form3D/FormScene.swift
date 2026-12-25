import AthleteKit
import SceneKit
import SwiftUI

/// Where the example is in its rep, and whether it's running.
@MainActor @Observable
final class FormPlayback {
    var isPlaying = true
    /// 0 = the start of the movement, 1 = the far end.
    private(set) var position = 0.0
    @ObservationIgnored private var time = 0.0

    func start(_ example: ExerciseExample, playing: Bool) {
        time = 0
        position = Double(example.start)
        isPlaying = playing
    }

    func advance(by seconds: Double, of example: ExerciseExample) {
        guard isPlaying else { return }
        time += seconds
        let out = example.tempo.position(at: time)
        position = example.start == 0 ? out : 1 - out
    }

    /// Stops at a position you chose, and carries on from there later.
    func scrub(to new: Double, of example: ExerciseExample) {
        isPlaying = false
        position = new
        time = example.tempo.time(at: example.start == 0 ? new : 1 - new)
    }
}

/// The example in 3D. Drag to turn it, pinch to get closer.
struct FormStage: UIViewRepresentable {
    let example: ExerciseExample
    let playback: FormPlayback
    /// Off in a scrolling list, where dragging up and down scrolls.
    var tilts = true

    func makeCoordinator() -> Coordinator { Coordinator(playback: playback) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "formStage"
        let coordinator = context.coordinator
        view.scene = coordinator.scene
        view.pointOfView = coordinator.camera
        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.pan))
        pan.delegate = coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: coordinator, action: #selector(Coordinator.pinch)))
        coordinator.run()
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        view.accessibilityLabel = "\(example.title), 3D example"
        context.coordinator.tilts = tilts
        context.coordinator.show(example)
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) { coordinator.stop() }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let scene = SCNScene()
        let camera = SCNNode()
        var tilts = true
        private let playback: FormPlayback
        private let figure = Figure()
        /// The camera circles the figure: `turn` left and right, `tilt` up and down.
        private let turn = SCNNode()
        private let tilt = SCNNode()
        private let equipment = SCNNode()
        private let floor = SCNNode()
        private var example: ExerciseExample?
        private var poses: [Figure.Pose] = []
        private var moving: [(node: SCNNode, track: [FormLibrary.Placement])] = []
        private var shown = -1.0
        private var link: CADisplayLink?
        private var distance: Float = 4
        private var zoom: Float = 1
        private var angles = SIMD2<Float>.zero
        private var zoomAtStart: Float = 1

        init(playback: FormPlayback) {
            self.playback = playback
            super.init()
            if let figure { scene.rootNode.addChildNode(figure.node) }
            scene.rootNode.addChildNode(equipment)
            scene.rootNode.addChildNode(floor)
            scene.rootNode.addChildNode(turn)
            turn.addChildNode(tilt)
            tilt.addChildNode(camera)
            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 26
            camera.camera?.zNear = 0.1
            camera.camera?.zFar = 40
            light()
        }

        // MARK: Setting up

        /// The lights turn with the camera, so the side you look at is never dark.
        private func light() {
            func add(_ type: SCNLight.LightType, _ intensity: CGFloat, _ color: UIColor, from position: SCNVector3) {
                let node = SCNNode()
                node.light = SCNLight()
                node.light?.type = type
                node.light?.intensity = intensity
                node.light?.color = color
                node.position = position
                node.look(at: SCNVector3Zero, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
                turn.addChildNode(node)
            }
            add(.ambient, 260, .white, from: SCNVector3(0, 3, 0.1))
            add(.directional, 850, .white, from: SCNVector3(-1.6, 3.2, 3))
            add(.directional, 280, UIColor(red: 0.75, green: 0.95, blue: 1, alpha: 1), from: SCNVector3(3, 1.2, 1.5))
            // From behind, so the outline stands out from the dark background.
            add(.directional, 600, UIColor(red: 0.6, green: 1, blue: 0.85, alpha: 1), from: SCNVector3(1.5, 2.5, -3))
        }

        func show(_ new: ExerciseExample) {
            guard new.id != example?.id else { return }
            example = new
            poses = figure == nil ? [] : FormLibrary.poses(of: new, bones: Figure.boneCount)
            figure?.paint { name in
                if new.main.contains(name) { return UIColor(Theme.accent) }
                if new.helping.contains(name) { return UIColor(FormColors.helping) }
                return nil
            }
            equipment.childNodes.forEach { $0.removeFromParentNode() }
            moving = []
            for prop in new.props {
                let node = SCNNode(geometry: Self.geometry(prop))
                equipment.addChildNode(node)
                if let offset = prop.track {
                    moving.append((node, FormLibrary.track(at: offset)))
                } else if let at = prop.at, let turn = prop.turn {
                    node.simdPosition = SIMD3(at)
                    node.simdOrientation = simd_quatf(vector: SIMD4(turn))
                    node.simdScale = SIMD3(1, prop.stretch ?? 1, 1)
                }
            }
            let disc = SCNCylinder(radius: 1.15, height: 0.006)
            disc.radialSegmentCount = 72
            disc.firstMaterial = Self.material(UIColor(red: 0.10, green: 0.17, blue: 0.14, alpha: 1), shine: 0)
            floor.geometry = disc
            floor.simdPosition = SIMD3(new.center[0], -0.004, new.center[2])

            turn.simdPosition = SIMD3(new.center)
            angles = SIMD2(new.yaw * .pi / 180, -0.17)
            zoom = 1
            distance = new.size / 2 / tan(13 * .pi / 180) * 1.12
            aim()
            shown = -1
            draw()
        }

        private static func geometry(_ prop: ExerciseExample.Prop) -> SCNGeometry {
            let size = prop.size.map { CGFloat($0) }, shape: SCNGeometry
            switch prop.kind {
            case "box": shape = SCNBox(width: size[0], height: size[1], length: size[2], chamferRadius: min(0.02, (size.min() ?? 0) * 0.35))
            case "pill": shape = SCNCapsule(capRadius: size[0], height: size[1])
            case "ball": shape = SCNSphere(radius: size[0])
            default:
                let rod = SCNCylinder(radius: size[0], height: size[1])
                rod.radialSegmentCount = size[0] > 0.1 ? 48 : 20
                shape = rod
            }
            shape.firstMaterial = switch prop.color {
            case "steel": material(UIColor(white: 0.78, alpha: 1), shine: 0.9)
            case "pad": material(UIColor(red: 0.17, green: 0.20, blue: 0.22, alpha: 1), shine: 0.15)
            case "plate": material(UIColor(red: 0.16, green: 0.42, blue: 0.33, alpha: 1), shine: 0.3)
            case "cable": material(UIColor(white: 0.62, alpha: 1), shine: 0.2)
            default: material(UIColor(red: 0.27, green: 0.31, blue: 0.33, alpha: 1), shine: 0.3)
            }
            return shape
        }

        private static func material(_ color: UIColor, shine: CGFloat) -> SCNMaterial {
            let material = SCNMaterial()
            material.lightingModel = .blinn
            material.diffuse.contents = color
            material.specular.contents = UIColor(white: shine * 0.6, alpha: 1)
            material.shininess = 0.4
            return material
        }

        // MARK: Moving

        func run() {
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        /// The display link keeps its target alive, so it has to be told.
        func stop() {
            link?.invalidate()
            link = nil
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let example else { return }
            // After a hiccup it carries on instead of jumping ahead.
            playback.advance(by: min(0.1, link.targetTimestamp - link.timestamp), of: example)
            draw()
        }

        private func draw() {
            let position = playback.position
            guard position != shown, poses.count > 1 else { return }
            shown = position
            let place = min(1, max(0, position)) * Double(poses.count - 1)
            let step = min(poses.count - 2, Int(place)), part = Float(place - Double(step))
            let from = poses[step], to = poses[step + 1]
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            figure?.apply(Figure.Pose(root: simd_mix(from.root, to.root, SIMD3(repeating: part)),
                                      turns: zip(from.turns, to.turns).map { simd_slerp($0, $1, part) }))
            for (node, track) in moving where track.count > step + 1 {
                let a = track[step], b = track[step + 1]
                node.simdPosition = simd_mix(a.position, b.position, SIMD3(repeating: part))
                node.simdOrientation = simd_slerp(a.turn, b.turn, part)
                node.simdScale = SIMD3(1, a.stretch + (b.stretch - a.stretch) * part, 1)
            }
            SCNTransaction.commit()
        }

        // MARK: Looking around

        private func aim() {
            turn.simdEulerAngles = SIMD3(0, angles.x, 0)
            tilt.simdEulerAngles = SIMD3(angles.y, 0, 0)
            camera.simdPosition = SIMD3(0, 0, distance / zoom)
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            let move = gesture.translation(in: view)
            gesture.setTranslation(.zero, in: view)
            // Across the view is half a turn.
            let perPoint = Float.pi / Float(max(view.bounds.width, 1))
            angles.x -= Float(move.x) * perPoint
            // From just above the floor to nearly overhead.
            if tilts { angles.y = min(-0.02, max(-1.3, angles.y - Float(move.y) * perPoint)) }
            aim()
        }

        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            if gesture.state == .began { zoomAtStart = zoom }
            zoom = min(2.6, max(0.75, zoomAtStart * Float(gesture.scale)))
            aim()
        }

        /// In a list, up and down still scrolls.
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard !tilts, let pan = gesture as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }
}

enum FormColors {
    /// Muscles that help: the accent, but quieter.
    static let helping = Color(red: 0.27, green: 0.56, blue: 0.46)
}
