import UIKit

/// One feel per meaning, so you can tell what happened without looking.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notice = UINotificationFeedbackGenerator()

    /// A key, a chip, a small adjustment.
    static func tap() { light.impactOccurred() }

    /// A key that did nothing (limit reached).
    static func rejected() { rigid.impactOccurred(intensity: 0.5) }

    /// Set logged: a solid thunk with a soft echo, like a plate landing.
    static func logged() {
        heavy.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { light.impactOccurred(intensity: 0.6) }
    }

    /// Best set yet, or workout finished.
    static func celebrate() {
        heavy.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { notice.notificationOccurred(.success) }
    }

    /// Rest is over.
    static func restOver() { notice.notificationOccurred(.warning) }
}
