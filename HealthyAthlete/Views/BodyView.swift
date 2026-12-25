import SwiftUI
import SceneKit
import AthleteKit

/// The 3D body. Drag sideways to turn it, tap a muscle to pick it.
struct BodyView: UIViewRepresentable {
    let colors: [Muscle: Color]
    @Binding var selected: Muscle?
    /// Which side faces you. Setting it turns the body around.
    @Binding var showsBack: Bool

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
        private let figure = Figure()
        private var parent: BodyView
        private var angleAtStart: Float = 0
        private var painted: (colors: [Muscle: Color], selected: Muscle?)?
        /// The side it faces, or is on its way to.
        private var showsBack: Bool

        init(_ parent: BodyView) {
            self.parent = parent
            showsBack = parent.showsBack
            super.init()
            scene.rootNode.addChildNode(turntable)
            if let figure { turntable.addChildNode(figure.node) }
            turntable.eulerAngles.y = parent.showsBack ? .pi : 0
            light()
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

        func update(_ new: BodyView) {
            let turn = new.showsBack != showsBack
            showsBack = new.showsBack
            parent = new
            paint()
            if turn { settle(at: new.showsBack ? .pi : 0) }
        }

        /// Repaints only when something changed: it rebuilds the whole surface.
        private func paint() {
            if let painted, painted.colors == parent.colors, painted.selected == parent.selected { return }
            painted = (parent.colors, parent.selected)
            figure?.paint(body: UIColor(white: 0.36, alpha: 1)) { name in
                guard let muscle = Muscle(rawValue: name) else { return nil }
                let color = UIColor(parent.colors[muscle] ?? Theme.fresh)
                return muscle == parent.selected ? color.lighter : color
            }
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
            let muscle = hit.first.flatMap { figure?.muscle(atFace: $0.faceIndex) }.flatMap(Muscle.init(rawValue:))
            guard muscle != nil || parent.selected != nil else { return }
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

private extension UIColor {
    /// Halfway to white.
    var lighter: UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: nil)
        return UIColor(red: (r + 1) / 2, green: (g + 1) / 2, blue: (b + 1) / 2, alpha: 1)
    }
}
