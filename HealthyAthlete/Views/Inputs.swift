import SwiftUI
import UIKit
import AthleteKit

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// − [ 185 ] +  — buttons step by the exercise's increment; tap the number to type.
struct WeightInput: View {
    @Binding var weight: Double
    let increment: Double
    @State private var text = ""

    var body: some View {
        VStack(spacing: 4) {
            Text("LB").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 2) {
                stepButton("minus") { weight = Prefill.step(weight, by: increment, up: false) }
                    .accessibilityIdentifier("weightMinus")
                TextField("0", text: $text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .font(.title2.bold().monospacedDigit())
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 52, maxWidth: 72)
                    .accessibilityIdentifier("weightField")
                stepButton("plus") { weight = Prefill.step(weight, by: increment, up: true) }
                    .accessibilityIdentifier("weightPlus")
            }
        }
        .onAppear { text = Self.text(for: weight) }
        .onChange(of: weight) { _, new in
            if Self.parse(text) != new { text = Self.text(for: new) }
        }
        .onChange(of: text) { _, new in
            let value = min(Limits.weight.upperBound, max(0, Self.parse(new)))
            if value != weight { weight = value }
        }
    }

    private static func text(for weight: Double) -> String { weight == 0 ? "" : Format.weight(weight) }
    private static func parse(_ text: String) -> Double { Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0 }
}

/// − 8 +
struct RepsInput: View {
    @Binding var reps: Int

    var body: some View {
        VStack(spacing: 4) {
            Text("REPS").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 2) {
                stepButton("minus") { reps = max(Limits.reps.lowerBound, reps - 1) }
                    .accessibilityIdentifier("repsMinus")
                Text("\(reps)")
                    .font(.title2.bold().monospacedDigit())
                    .frame(minWidth: 28)
                    .accessibilityIdentifier("repsValue")
                stepButton("plus") { reps = min(Limits.reps.upperBound, reps + 1) }
                    .accessibilityIdentifier("repsPlus")
            }
        }
    }
}

/// The spinning cylinder: a native wheel picker, 0 1 2 3 4 5+ (UIPickerView ticks with haptics).
struct RIRDial: View {
    @Binding var rir: Int

    var body: some View {
        VStack(spacing: 0) {
            Text("RIR").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Picker("RIR", selection: $rir) {
                ForEach(RIR.values, id: \.self) { value in
                    Text(RIR.label(value))
                        .font(.title2.bold().monospacedDigit())
                        .tag(value)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(width: 52, height: 100)
            .clipped()
            .contentShape(Rectangle())
            .accessibilityIdentifier("rirDial")
        }
    }
}

private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol)
            .font(.body.weight(.bold))
            .frame(width: 30, height: 30)
            .contentShape(Rectangle().inset(by: -4)) // keep a ~38pt tap target
            .background(Circle().fill(Color(white: 0.2)))
    }
    .buttonStyle(.borderless) // required inside List rows, or one tap fires every button in the row
}
