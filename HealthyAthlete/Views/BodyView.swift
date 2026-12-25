import SwiftUI
import SceneKit
import AthleteKit

/// The 3D body. Drag sideways to turn it, tap a muscle to pick it.
struct BodyView: UIViewRepresentable {
    let colors: [Muscle: Color]
    @Binding var selected: Muscle?
    /// Which side faces you. Setting it turns the body around.
    @Binding var showsBack: Bool

    /// `Body.usdz`: a figure facing +z, about 1.8 tall with its feet at 0. Each muscle is a node
    /// named after its `Muscle` raw value; everything else (head, hands, feet) stays gray.
    private static let figure: SCNNode? = Bundle.main.url(forResource: "Body", withExtension: "usdz")
        .flatMap { try? SCNScene(url: $0) }?.rootNode

    static var isAvailable: Bool { figure != nil }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.update(self)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let scene = SCNScene()
        let camera = SCNNode()
        private let turntable = SCNNode()
        private var muscles: [Muscle: SCNMaterial] = [:]
        private var parent: BodyView
        private var angleAtStart: Float = 0
        private var isColored = false
        /// The side it faces, or is on its way to.
        private var showsBack: Bool

        init(_ parent: BodyView) {
            self.parent = parent
            showsBack = parent.showsBack
            super.init()
            scene.rootNode.addChildNode(turntable)
            if let figure = BodyView.figure?.clone() { dress(figure) }
            turntable.eulerAngles.y = parent.showsBack ? .pi : 0
            light()
        }

        private func dress(_ figure: SCNNode) {
            figure.enumerateHierarchy { node, _ in
                // Clones share their geometry, and so its materials, until it's copied.
                guard let geometry = node.geometry?.copy() as? SCNGeometry else { return }
                let material = SCNMaterial()
                material.lightingModel = .blinn
                material.diffuse.contents = UIColor(white: 0.30, alpha: 1)
                material.specular.contents = UIColor(white: 0.22, alpha: 1)
                material.shininess = 0.25
                geometry.materials = [material]
                node.geometry = geometry
                if let muscle = Self.muscle(of: node) { muscles[muscle] = material }
            }
            turntable.addChildNode(figure)
        }

        private func light() {
            func add(_ type: SCNLight.LightType, _ intensity: CGFloat, _ color: UIColor, from position: SCNVector3) {
                let node = SCNNode()
                node.light = SCNLight()
                node.light?.type = type
                node.light?.intensity = intensity
                node.light?.color = color
                node.position = position
                node.look(at: SCNVector3(0, 1, 0))
                scene.rootNode.addChildNode(node)
            }
            add(.ambient, 260, .white, from: SCNVector3(0, 3, 0))
            add(.directional, 820, .white, from: SCNVector3(-1.6, 3.2, 3))
            add(.directional, 300, UIColor(red: 0.75, green: 0.95, blue: 1, alpha: 1), from: SCNVector3(3, 1.2, 1.5))
            // From behind, so the outline stands out from the dark card.
            add(.directional, 650, UIColor(red: 0.6, green: 1, blue: 0.85, alpha: 1), from: SCNVector3(1.5, 2.5, -3))

            camera.camera = SCNCamera()
            camera.camera?.fieldOfView = 20
            camera.position = SCNVector3(0, 0.92, 5.6)
            scene.rootNode.addChildNode(camera)
        }

        private static func muscle(of node: SCNNode?) -> Muscle? {
            var node = node
            while let current = node {
                if let muscle = current.name.flatMap(Muscle.init(rawValue:)) { return muscle }
                node = current.parent
            }
            return nil
        }

        func update(_ new: BodyView) {
            let turn = new.showsBack != showsBack
            showsBack = new.showsBack
            parent = new
            SCNTransaction.begin()
            SCNTransaction.animationDuration = isColored ? 0.35 : 0
            isColored = true
            for (muscle, material) in muscles {
                let color = UIColor(new.colors[muscle] ?? Theme.fresh)
                material.diffuse.contents = color
                material.emission.contents = muscle == new.selected ? color : UIColor.black
                material.emission.intensity = 0.45
            }
            SCNTransaction.commit()
            if turn { settle(at: new.showsBack ? .pi : 0) }
        }

        // MARK: Turning

        private var facesBack: Bool { cos(turntable.eulerAngles.y) < 0 }

        /// Turns to the nearest angle that looks the same as `angle`.
        private func settle(at angle: Float) {
            let now = turntable.eulerAngles.y
            let turns = ((now - angle) / (2 * .pi)).rounded()
            spin(to: angle + turns * 2 * .pi, duration: 0.6)
        }

        private func spin(to angle: Float, duration: TimeInterval) {
            let action = SCNAction.rotateTo(x: 0, y: CGFloat(angle), z: 0, duration: duration)
            action.timingMode = .easeOut
            turntable.removeAllActions()
            turntable.runAction(action)
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            guard let view = gesture.view else { return }
            // Across the view and back is one full turn.
            let perPoint = Float(2 * CGFloat.pi / max(view.bounds.width, 1))
            switch gesture.state {
            case .began:
                turntable.removeAllActions()
                angleAtStart = turntable.eulerAngles.y
            case .changed:
                turntable.eulerAngles.y = angleAtStart + Float(gesture.translation(in: view).x) * perPoint
                report()
            case .ended, .cancelled:
                // Keeps turning a little, like a flick of a globe.
                let extra = max(-1.8, min(1.8, Float(gesture.velocity(in: view).x) * perPoint * 0.22))
                let end = turntable.eulerAngles.y + extra
                spin(to: end, duration: 0.7)
                report(cos(end) < 0)
            default: break
            }
        }

        private func report(_ back: Bool? = nil) {
            let back = back ?? facesBack
            guard showsBack != back else { return }
            showsBack = back
            parent.showsBack = back
        }

        @objc func tap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? SCNView else { return }
            let hit = view.hitTest(gesture.location(in: view), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
            let muscle = Self.muscle(of: hit.first?.node)
            Haptics.tap()
            parent.selected = muscle == parent.selected ? nil : muscle
        }

        /// Up and down still scrolls the list the body is in.
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }
}
