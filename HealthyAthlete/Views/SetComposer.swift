import SwiftUI
import AthleteKit

/// Numbers to put on the wheels, e.g. when you tap the coach's target.
struct SetPreset: Equatable {
    let id = UUID()
    var weight: Double?
    var reps: Int?
    var rir: Int?
}

/// The logger at the bottom of the workout, always under your thumb. Prefilled from today's
/// previous set or last time, so most sets are one tap.
struct SetComposer: View {
    let item: SessionItem
    let lastTime: [SetValue]
    let preset: SetPreset?
    let onLog: (_ weight: Double, _ reps: Int, _ rir: Int, _ isWarmup: Bool) -> Void

    @State private var weight: Double = 0
    @State private var reps: Int = 8
    @State private var rir: Int = Prefill.defaultRIR
    @State private var isWarmup = false
    /// What the reps suggestion scales from when you change the weight.
    @State private var reference: SetValue?
    /// Once you pick the reps yourself, changing the weight leaves them alone.
    @State private var pickedReps = false

    private var suggestion: SetSuggestion {
        Prefill.suggestion(today: item.orderedSets.map(\.value), lastTime: lastTime, targetRepMin: item.repMin)
    }

    private var weightBinding: Binding<Double> {
        Binding(get: { weight }, set: { new in
            weight = new
            if !pickedReps, let reference, let suggested = Strength.reps(at: new, matching: reference) {
                reps = suggested
            }
        })
    }

    private var repsBinding: Binding<Int> {
        Binding(get: { reps }, set: { reps = $0; pickedReps = true })
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            SetInputs(weight: weightBinding, reps: repsBinding, rir: $rir,
                      increment: item.exercise?.weightIncrement ?? 5)
            HStack(spacing: 8) {
                warmupButton
                Button { onLog(weight, reps, rir, isWarmup) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark").font(.headline.weight(.heavy))
                        Text(isWarmup ? "Log warm-up" : "Log set")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("logSet")
            }
        }
        .onAppear(perform: applySuggestion)
        .onChange(of: item.id) { _, _ in
            isWarmup = false
            applySuggestion()
        }
        .onChange(of: item.sets?.count ?? 0) { _, _ in
            // After a warm-up, keep the values and stay in warm-up mode (you're ramping up).
            // After a working set, prefill the next one.
            if !isWarmup { applySuggestion() }
        }
        .onChange(of: preset) { _, new in
            if let new { apply(new) }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.displayName)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .accessibilityIdentifier("composerExercise")
                Text(setLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("composerSet")
            }
            Spacer(minLength: 8)
            if !isWarmup, let beat = suggestion.lastTimeSameSet {
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Last time").font(.caption).foregroundStyle(.secondary)
                    Text(Format.set(beat))
                        .font(.number(.headline))
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("beatTarget")
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private var setLabel: String {
        if isWarmup { return "Warm-up set" }
        let next = item.workingSetCount + 1
        return next > item.targetSets ? "Extra set" : "Set \(next) of \(item.targetSets)"
    }

    private var warmupButton: some View {
        Button {
            Haptics.tap()
            isWarmup.toggle()
            if !isWarmup { applySuggestion() }
        } label: {
            Image(systemName: isWarmup ? "flame.fill" : "flame")
                .font(.title3.weight(.semibold))
                .foregroundStyle(isWarmup ? .black : .secondary)
                .frame(width: 60, height: 56)
                .background(isWarmup ? Theme.cue : Theme.raised,
                            in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Warm-up set")
        .accessibilityAddTraits(isWarmup ? .isSelected : [])
        .accessibilityIdentifier("warmupToggle")
    }

    private func applySuggestion() {
        let s = suggestion
        weight = s.weight ?? 0
        reps = s.reps
        rir = s.rir
        reference = s.weight.map { SetValue(weight: $0, reps: s.reps, rir: s.rir) }
        pickedReps = false
    }

    private func apply(_ preset: SetPreset) {
        isWarmup = false
        if let weight = preset.weight { self.weight = weight }
        if let reps = preset.reps { self.reps = reps }
        if let rir = preset.rir { self.rir = RIR.clamp(rir) }
        reference = SetValue(weight: weight, reps: reps, rir: rir)
        pickedReps = false
    }
}
