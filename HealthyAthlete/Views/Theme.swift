import SwiftUI
import AthleteKit

enum Theme {
    static let accent = Color(red: 1.0, green: 0.55, blue: 0.15)
    static let done = Color(red: 0.30, green: 0.85, blue: 0.48)
    static let record = Color(red: 1.0, green: 0.82, blue: 0.30)
    static let cue = Color(red: 1.0, green: 0.84, blue: 0.40)
    static let note = Color(red: 0.45, green: 0.83, blue: 0.98)

    static let background = Color(red: 0.035, green: 0.035, blue: 0.045)
    static let card = Color(red: 0.095, green: 0.095, blue: 0.11)
    static let raised = Color(red: 0.16, green: 0.16, blue: 0.18)
    static let hairline = Color.white.opacity(0.07)

    static let cardRadius: CGFloat = 22
    static let controlRadius: CGFloat = 16
    static let spring = Animation.spring(response: 0.36, dampingFraction: 0.82)
}

extension Font {
    /// Rounded digits that don't jitter as they change.
    static func number(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}

extension View {
    func card(highlighted: Bool = false) -> some View {
        background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(highlighted ? Theme.accent.opacity(0.45) : Theme.hairline)
            }
    }

    /// The app's look for system lists and forms. Apply to the List or Form itself.
    func themedList() -> some View {
        scrollContentBackground(.hidden).background(Theme.background)
    }
}

/// Dips under your finger. The base for every custom button.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The one big action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.65), value: configuration.isPressed)
    }
}

extension Date {
    /// "6:42 PM" in the user's locale.
    var clockTime: String { formatted(date: .omitted, time: .shortened) }
}

extension SessionItem {
    var repRangeText: String { repMin == repMax ? "\(repMin)" : "\(repMin)–\(repMax)" }
    var targetText: String { "\(targetSets) × \(repRangeText)" }
}
