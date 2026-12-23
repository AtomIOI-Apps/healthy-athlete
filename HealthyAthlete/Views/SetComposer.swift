import SwiftUI
import AthleteKit

/// Numbers to put on the wheels, e.g. when you tap the coach's target.
struct SetPreset: Equatable {
    let id = UUID()
    var weight: Double?
    var reps: Int?
    var rir: Int?
}

/// What's on the wheels, not logged yet.
struct SetDraft {
    /// The exercise these numbers are for; nil before the first prefill.
    var itemID: UUID?
    var weight: Double = 0
    var reps: Int = 8
    var rir: Int = Prefill.defaultRIR
    var isWarmup = false
    /// What the reps suggestion scales from when you change the weight.
    var reference: SetValue?
    /// Once you pick the reps yourself, changing the weight leaves them alone.
    var pickedReps = false
}

/// The logger at the bottom of the workout, always under your thumb. Prefilled from today's
/// previous set, last time or the coach's target, so most sets are one tap.
struct SetComposer: View {
    let item: SessionItem
    let lastTime: [SetValue]
    let preset: SetPreset?
    @Binding var draft: SetDraft
    let onLog: (_ weight: Double, _ reps: Int, _ rir: Int, _ isWarmup: Bool) -> Void

    private var suggestion: SetSuggestion {
        Prefill.suggestion(today: item.orderedSets.map(\.value), lastTime: lastTime, targetRepMin: item.repMin,
                           target: CoachTarget(weight: item.targetWeight, reps: item.targetReps, rir: item.targetRIR))
    }

    private var weightBinding: Binding<Double> {
        Binding(get: { draft.weight }, set: { new in
            var changed = draft
            changed.weight = new
            if !changed.pickedReps, let reference = changed.reference,
               let suggested = Strength.reps(at: new, matching: reference) {
                changed.reps = suggested
            }
            draft = changed
        })
    }

    private var repsBinding: Binding<Int> {
        Binding(get: { draft.reps }, set: { new in
            var changed = draft
            changed.reps = new
            changed.pickedReps = true
            draft = changed
        })
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            SetInputs(weight: weightBinding, reps: repsBinding, rir: $draft.rir,
                      increment: item.exercise?.weightIncrement ?? 5, maxHeight: 200)
            HStack(spacing: 8) {
                warmupButton
                Button { onLog(draft.weight, draft.reps, draft.rir, draft.isWarmup) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.headline.weight(.heavy))
                        Text(draft.isWarmup ? "Log warm-up" : "Log set")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("logSet")
            }
        }
        .onAppear { if draft.itemID != item.id { startExercise() } }
        .onChange(of: item.id) { _, _ in startExercise() }
        .onChange(of: item.sets?.count ?? 0) { _, _ in
            // After a warm-up, keep the values and stay in warm-up mode (you're ramping up).
            // After a working set, prefill the next one.
            if !draft.isWarmup { applySuggestion() }
        }
        .onChange(of: preset) { _, new in
            if let new { apply(new) }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(setLabel)
                .font(.system(.headline, weight: .bold))
                .contentTransition(.numericText())
                .layoutPriority(1)
                .accessibilityIdentifier("composerSet")
            Spacer(minLength: 8)
            if !draft.isWarmup, let beat = suggestion.lastTimeSameSet {
                Text("Last \(Format.set(beat))")
                    .font(.number(.subheadline))
                    .foregroundStyle(Theme.accent)
                    .layoutPriority(1)
                    .accessibilityIdentifier("beatTarget")
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 4)
    }

    private var setLabel: String {
        if draft.isWarmup { return "Warm-up set" }
        let next = item.workingSetCount + 1
        return next > item.targetSets ? "Extra set" : "Set \(next) of \(item.targetSets)"
    }

    private var warmupButton: some View {
        Button {
            Haptics.tap()
            // Leaving warm-up mode goes back to the numbers for the next working set.
            if draft.isWarmup { startExercise() } else { draft.isWarmup = true }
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

    private func startExercise() {
        draft = suggested(isWarmup: false)
    }

    private func applySuggestion() {
        draft = suggested(isWarmup: draft.isWarmup)
    }

    private func suggested(isWarmup: Bool) -> SetDraft {
        let s = suggestion
        return SetDraft(itemID: item.id, weight: s.weight ?? 0, reps: s.reps, rir: s.rir, isWarmup: isWarmup,
                        reference: s.weight.map { SetValue(weight: $0, reps: s.reps, rir: s.rir) })
    }

    private func apply(_ preset: SetPreset) {
        let weight = preset.weight ?? draft.weight
        let reps = preset.reps ?? draft.reps
        let rir = preset.rir.map(RIR.clamp) ?? draft.rir
        draft = SetDraft(itemID: item.id, weight: weight, reps: reps, rir: rir,
                         reference: SetValue(weight: weight, reps: reps, rir: rir))
    }
}
