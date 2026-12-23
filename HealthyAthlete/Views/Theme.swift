import SwiftUI
import AthleteKit

enum Theme {
    /// Mint: buttons, the current set, anything to act on. Text on top of it is black.
    static let accent = Color(red: 0.46, green: 0.93, blue: 0.74)
    /// Leaf green, for finished sets and exercises.
    static let done = Color(red: 0.45, green: 0.82, blue: 0.36)
    /// The washes: forest behind workouts, sea green for history, fern for exercises.
    static let forest = Color(red: 0.08, green: 0.62, blue: 0.40)
    static let history = Color(red: 0.08, green: 0.58, blue: 0.62)
    static let exercises = Color(red: 0.18, green: 0.64, blue: 0.24)
    static let record = Color(red: 1.0, green: 0.82, blue: 0.30)
    static let cue = Color(red: 1.0, green: 0.84, blue: 0.40)
    static let note = Color(red: 0.45, green: 0.83, blue: 0.98)

    /// Fills sit on the color wash, so they're see-through rather than gray.
    static let card = Color.white.opacity(0.09)
    static let raised = Color.white.opacity(0.12)
    /// Half-height sheets are solid, so the bright controls behind them don't show through.
    static let sheet = Color(red: 0.11, green: 0.11, blue: 0.12)

    static let cardRadius: CGFloat = 26
    static let controlRadius: CGFloat = 18
    static let spring = Animation.spring(response: 0.36, dampingFraction: 0.82)
}

extension Font {
    /// Rounded digits that don't jitter as they change.
    static func number(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}

/// Black with a soft wash of color at the top. Each tab has its own hue.
struct ColorWash: View {
    let tint: Color

    var body: some View {
        ZStack {
            Color.black
            GeometryReader { geometry in
                let size = max(geometry.size.width, 1)
                RadialGradient(colors: [tint.opacity(0.55), .clear], center: UnitPoint(x: 0.1, y: 0),
                               startRadius: 0, endRadius: size * 1.05)
                RadialGradient(colors: [tint.opacity(0.4), .clear], center: UnitPoint(x: 1, y: 0.02),
                               startRadius: 0, endRadius: size * 0.8)
                    .hueRotation(.degrees(-28))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension View {
    /// Content cards are plain fills. Glass is kept for what floats above them.
    func card(highlighted: Bool = false) -> some View {
        background(highlighted ? Theme.raised : Theme.card,
                   in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    /// The app's look for a tab's list. Apply to the List or Form itself.
    func themedList(_ tint: Color = Theme.forest) -> some View {
        scrollContentBackground(.hidden).background { ColorWash(tint: tint) }
    }

    /// For lists in sheets, which bring their own background.
    func sheetList() -> some View { scrollContentBackground(.hidden) }

    /// Liquid Glass on iOS 26 and later, a blur before that. Only for controls that float over content.
    @ViewBuilder
    func floatingGlass(in shape: some InsettableShape) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay { shape.strokeBorder(.white.opacity(0.1)) }
        }
    }

    /// Pins a floating bar to the bottom; iOS 26 also softens the content scrolling under it.
    @ViewBuilder
    func floatingBottomBar<Bar: View>(@ViewBuilder content: () -> Bar) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom, spacing: 0, content: content)
        } else {
            safeAreaInset(edge: .bottom, spacing: 0, content: content)
        }
    }

    /// The tinted main action in a navigation bar.
    @ViewBuilder
    func prominentBarButton() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            bold()
        }
    }
}

/// Lets neighboring glass shapes render together; does nothing before iOS 26.
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        if #available(iOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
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
            .font(.system(.title3, weight: .semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Theme.accent.gradient, in: Capsule())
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
