import SwiftUI
import AthleteKit

/// The logger at the bottom of the workout, always under your thumb. Prefilled from today's
/// previous set, last time or the coach's target, so most sets are one tap.
struct SetComposer: View {
    let item: SessionItem
    let onLog: () -> Void
    let onPlates: () -> Void

    @Environment(LiveWorkout.self) private var live

    private var draft: SetDraft { live.draft }

    private var weight: Binding<Double> {
        Binding(get: { live.draft.weight }, set: { live.draft.setWeight($0) })
    }

    private var reps: Binding<Int> {
        Binding(get: { live.draft.reps }, set: { live.draft.setReps($0) })
    }

    private var rir: Binding<Int> {
        Binding(get: { live.draft.rir }, set: { live.draft.setRIR($0) })
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            SetInputs(weight: weight, reps: reps, rir: rir,
                      increment: item.exercise?.weightIncrement ?? 5, maxHeight: 200)
            if let setup = item.exercise?.plateSetup {
                PlateRow(weight: draft.weight, setup: setup, action: onPlates)
            }
            HStack(spacing: 8) {
                warmupButton
                Button(action: onLog) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.headline.weight(.heavy))
                        Text(draft.isWarmup ? "Log warm-up" : "Log set")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("logSet")
            }
        }
        .onAppear { live.prefill(for: item) }
        .onChange(of: item.id) { _, _ in live.prefill(for: item) }
        .onChange(of: item.sets?.count ?? 0) { _, _ in live.prefill(for: item) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(item.nextSetLabel(isWarmup: draft.isWarmup))
                .font(.system(.headline, weight: .bold))
                .contentTransition(.numericText())
                .layoutPriority(1)
                .accessibilityIdentifier("composerSet")
            Spacer(minLength: 8)
            let suggestion = WorkoutActions.suggestion(for: item)
            if !draft.isWarmup, let beat = suggestion.lastTimeSameSet {
                Text("Last \(Format.set(beat))")
                    .font(.number(.subheadline))
                    .foregroundStyle(Theme.accent)
                    .layoutPriority(1)
                    .accessibilityIdentifier("beatTarget")
            } else if !draft.isWarmup, suggestion.startingWeight != nil {
                Text(item.machine.map { "First time on \($0)" } ?? "First time on this machine")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("firstTimeOnMachine")
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 4)
    }

    private var warmupButton: some View {
        Button {
            Haptics.tap()
            // Leaving warm-up mode goes back to the numbers for the next working set.
            if draft.isWarmup { live.resetDraft(for: item) } else { live.draft.isWarmup = true }
        } label: {
            Image(systemName: draft.isWarmup ? "flame.fill" : "flame")
                .font(.title3.weight(.semibold))
                .foregroundStyle(draft.isWarmup ? .black : .secondary)
                .frame(width: 56, height: 56)
                .background(draft.isWarmup ? Theme.cue : Theme.raised, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Warm-up set")
        .accessibilityAddTraits(draft.isWarmup ? .isSelected : [])
        .accessibilityIdentifier("warmupToggle")
    }
}
