import SwiftUI
import AthleteKit

/// Prefilled from today's previous set / last time, so most sets are a single tap on "Log set".
struct SetComposer: View {
    let item: SessionItem
    let lastTime: [SetValue]
    let onLog: (_ weight: Double, _ reps: Int, _ rir: Int, _ isWarmup: Bool) -> Void

    @State private var weight: Double = 0
    @State private var reps: Int = 8
    @State private var rir: Int = Prefill.defaultRIR
    @State private var isWarmup = false
    @State private var logTick = 0

    private var suggestion: SetSuggestion {
        Prefill.suggestion(today: item.orderedSets.map(\.value), lastTime: lastTime, targetRepMin: item.repMin)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(isWarmup ? "Warm-up" : "Set \(item.workingSetCount + 1)")
                    .font(.subheadline.bold())
                    .lineLimit(1)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if !isWarmup, let beat = suggestion.lastTimeSameSet {
                    Text("Last time: \(Format.set(beat))")
                        .font(.subheadline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("beatTarget")
                }
            }

            HStack(alignment: .center, spacing: 6) {
                WeightInput(weight: $weight, increment: item.exercise?.weightIncrement ?? 5)
                RepsInput(reps: $reps)
                Spacer(minLength: 0)
                RIRDial(rir: $rir)
            }

            HStack(spacing: 12) {
                Button {
                    isWarmup.toggle()
                } label: {
                    Label("Warm-up", systemImage: isWarmup ? "checkmark.circle.fill" : "circle")
                        .font(.subheadline)
                }
                .buttonStyle(.bordered)
                .tint(isWarmup ? Theme.accent : .gray)
                .accessibilityIdentifier("warmupToggle")

                Button {
                    hideKeyboard()
                    onLog(weight, reps, rir, isWarmup)
                    logTick += 1
                } label: {
                    Text("Log set")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(reps < 1)
                .accessibilityIdentifier("logSet")
            }
        }
        .padding(.vertical, 6)
        .sensoryFeedback(.success, trigger: logTick)
        .onAppear(perform: applySuggestion)
        .onChange(of: item.id) { _, _ in applySuggestion() }
        .onChange(of: item.sets?.count ?? 0) { _, _ in
            // After a warm-up, keep the values and stay in warm-up mode (you're ramping up).
            // After a working set, prefill the next one.
            if !isWarmup { applySuggestion() }
        }
        .onChange(of: isWarmup) { _, nowWarmup in
            if !nowWarmup { applySuggestion() }
        }
    }

    private func applySuggestion() {
        let s = suggestion
        weight = s.weight ?? weight
        reps = s.reps
        rir = s.rir
    }
}
