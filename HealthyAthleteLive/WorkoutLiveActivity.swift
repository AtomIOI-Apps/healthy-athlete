import ActivityKit
import AthleteKit
import SwiftUI
import WidgetKit

@main
struct HealthyAthleteLiveBundle: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

/// The workout on the Lock Screen and in the Dynamic Island: set the weight and reps, log the
/// set, watch the rest, all without opening the app.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenWorkout(context: context)
                .activityBackgroundTint(Color(red: 0.03, green: 0.13, blue: 0.09))
                .activitySystemActionForegroundColor(Theme.accent)
                .widgetURL(WorkoutActivityAttributes.openURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    SetTitle(context: context, showsLastTime: false).padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestClock(context: context, size: .island).padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    SetControls(context: context)
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundStyle(Theme.accent)
            } compactTrailing: {
                RestClock(context: context, size: .compact)
            } minimal: {
                RestClock(context: context, size: .minimal)
            }
            .keylineTint(Theme.accent)
            .widgetURL(WorkoutActivityAttributes.openURL)
        }
    }
}

typealias WorkoutContext = ActivityViewContext<WorkoutActivityAttributes>

private extension View {
    /// Rounded digits by size: in the Dynamic Island, `Font.number`'s text styles lose their weight.
    func digits(_ size: CGFloat) -> some View {
        font(.system(size: size, weight: .heavy, design: .rounded)).monospacedDigit()
    }
}

/// iOS cuts off anything taller than 160 points, so the heights here are fixed.
private struct LockScreenWorkout: View {
    let context: WorkoutContext

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 12) {
                SetTitle(context: context, showsLastTime: true)
                Spacer(minLength: 0)
                RestClock(context: context, size: .lockScreen)
            }
            .frame(height: 38)
            SetControls(context: context)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .foregroundStyle(.white)
        .dynamicTypeSize(.large)
    }
}

/// "Bench Press", "Set 2 of 3 · last 185×8 @1".
private struct SetTitle: View {
    let context: WorkoutContext
    let showsLastTime: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(context.state.next?.exercise ?? context.attributes.workoutName)
                .font(.headline)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private var detail: String {
        guard let next = context.state.next else { return "\(context.state.setsDone)/\(context.state.setsPlanned) sets" }
        let last = showsLastTime ? next.lastTime.map { "last \($0)" } : nil
        return [next.setLabel, next.machine, last].compactMap(\.self).joined(separator: " · ")
    }
}

/// Rest left, then "Ready"; the workout's length before the first set.
private struct RestClock: View {
    let context: WorkoutContext
    let size: Size

    /// Digit size; the timer's width follows from it.
    enum Size: CGFloat {
        case lockScreen = 30, island = 24, compact = 15, minimal = 11

        var width: CGFloat { rawValue * 3.1 }
    }

    var body: some View {
        if let rest = context.state.rest {
            // The activity goes stale the moment the rest ends, which redraws it.
            if !context.isStale, rest.end > .now, rest.start < rest.end {
                clock(Text(timerInterval: rest.start...rest.end, countsDown: true))
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Rest left")
            } else if size == .minimal {
                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.accent)
                    .accessibilityLabel("Ready")
            } else {
                Text("Ready")
                    .font(.system(size: size == .compact ? 12 : 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .padding(.horizontal, size == .compact ? 7 : 12)
                    .padding(.vertical, size == .compact ? 2 : 5)
                    .background(Theme.accent, in: Capsule())
            }
        } else {
            clock(Text(context.attributes.startedAt, style: .timer))
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityLabel("Workout time")
        }
    }

    /// Timer text takes all the width it's offered, so it needs a limit.
    private func clock(_ text: Text) -> some View {
        text
            .digits(size.rawValue)
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: size.width, alignment: .trailing)
    }
}

/// Weight and reps, then reps in reserve, log, and rest.
private struct SetControls: View {
    let context: WorkoutContext

    private var draft: SetDraft { context.state.draft }

    var body: some View {
        if context.state.next == nil {
            Text("Every planned set is done. Tap to finish.")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    stepper(value: Format.load(draft.weight), unit: weightUnit,
                            name: "weight", down: .weightDown, up: .weightUp)
                    stepper(value: "\(draft.reps)", unit: draft.reps == 1 ? "REP" : "REPS",
                            name: "reps", down: .repsDown, up: .repsUp)
                }
                HStack(spacing: 8) {
                    if !draft.isWarmup { rirButton }
                    logButton
                    if isResting {
                        restButton("−15", "Remove 15 seconds of rest", .restDown)
                        restButton("+15", "Add 15 seconds of rest", .restUp)
                    }
                }
            }
        }
    }

    /// The plates to load where there are any, else the unit.
    private var weightUnit: String {
        context.state.next?.plates ?? (draft.weight > 0 ? "LB" : "WEIGHT")
    }

    private var isResting: Bool {
        guard let rest = context.state.rest else { return false }
        return !context.isStale && rest.end > .now
    }

    private func stepper(value: String, unit: String, name: String, down: WorkoutCommand, up: WorkoutCommand) -> some View {
        HStack(spacing: 0) {
            stepButton("minus", "Less \(name)", down)
            VStack(spacing: -2) {
                Text(value)
                    .digits(20)
                    .contentTransition(.numericText())
                Text(unit).font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            stepButton("plus", "More \(name)", up)
        }
        .frame(height: 40)
        .background(.white.opacity(0.1), in: Capsule())
    }

    private func stepButton(_ symbol: String, _ label: String, _ command: WorkoutCommand) -> some View {
        Button(intent: WorkoutCommandIntent(command, draft: draft)) {
            Image(systemName: symbol)
                .font(.headline.weight(.bold))
                .frame(width: 48, height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var rirButton: some View {
        Button(intent: WorkoutCommandIntent(.rir, draft: draft)) {
            VStack(spacing: -2) {
                Text(RIR.label(draft.rir)).digits(15)
                Text("RIR").font(.system(size: 9, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            }
            .frame(width: 48, height: 36)
            .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Reps in reserve")
        .accessibilityValue(RIR.label(draft.rir))
    }

    private var logButton: some View {
        Button(intent: WorkoutCommandIntent(.log, draft: draft)) {
            Label(draft.isWarmup ? "Log warm-up" : "Log set", systemImage: "checkmark")
                .font(.headline)
                .foregroundStyle(.black)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 36, maxHeight: 36)
                .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func restButton(_ title: String, _ label: String, _ command: WorkoutCommand) -> some View {
        Button(intent: WorkoutCommandIntent(command, draft: draft)) {
            Text(title)
                .digits(15)
                .frame(width: 48, height: 36)
                .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
