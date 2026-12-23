import SwiftUI
import UIKit
import AthleteKit

/// Weight, reps and RIR as three wheels. Spin to change, tap a neighbor to step,
/// tap the weight or reps in the middle to type it.
struct SetInputs: View {
    @Binding var weight: Double
    @Binding var reps: Int
    @Binding var rir: Int
    let increment: Double
    /// Taller than 132 shows more of each wheel, where there's room.
    var maxHeight: CGFloat = 132

    /// A weight between two steps that needs its own place on the wheel.
    @State private var offGridWeight: Double?
    @State private var typing: NumberPad.Field?

    var body: some View {
        WeightedRow(spacing: 8) {
            column("LB", width: 1.35) {
                Wheel(values: WeightScale.values(increment: increment, including: offGridWeight),
                      selection: $weight, name: "Weight in pounds", identifier: "weightWheel",
                      label: { $0 > 0 ? Format.weight($0) : "BW" },
                      onTapSelected: { open(.weight) })
            }
            column("REPS", width: 1) {
                Wheel(values: Array(Limits.reps), selection: $reps, name: "Reps", identifier: "repsWheel",
                      label: { "\($0)" }, onTapSelected: { open(.reps) })
            }
            column("RIR", width: 0.8) {
                Wheel(values: RIR.values, selection: $rir, name: "Reps in reserve", identifier: "rirWheel",
                      label: RIR.label)
            }
        }
        .frame(minHeight: 132, maxHeight: maxHeight)
        .onAppear { keepOffGrid(weight) }
        .onChange(of: weight) { _, new in keepOffGrid(new) }
        .sheet(item: $typing) { field in
            NumberPad(weight: $weight, reps: $reps, field: field)
        }
    }

    private func open(_ field: NumberPad.Field) {
        Haptics.tap()
        typing = field
    }

    private func keepOffGrid(_ value: Double) {
        if !WeightScale.contains(value, increment: increment) { offGridWeight = value }
    }

    private func column<Content: View>(_ title: String, width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.32),
                                       .init(color: .black, location: 0.68), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .topLeading) {
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 10)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            .background {
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous).fill(Color.white.opacity(0.06))
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .frame(height: 46)
                    .padding(.horizontal, 5)
            }
            .layoutValue(key: WeightedRow.Share.self, value: width)
    }
}

/// A row that splits its width by each child's share.
private struct WeightedRow: Layout {
    struct Share: LayoutValueKey { static let defaultValue: CGFloat = 1 }

    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let total = subviews.reduce(0) { $0 + $1[Share.self] }
        let available = bounds.width - spacing * CGFloat(max(0, subviews.count - 1))
        var x = bounds.minX
        for subview in subviews {
            let width = available * subview[Share.self] / total
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

/// A big keypad for weight and reps. There's no cursor: typing replaces the number,
/// delete takes off the last digit.
struct NumberPad: View {
    enum Field: String, Identifiable {
        case weight, reps
        var id: String { rawValue }
    }

    @Binding var weight: Double
    @Binding var reps: Int
    @State var field: Field

    @Environment(\.dismiss) private var dismiss
    @State private var entry: NumberEntry

    init(weight: Binding<Double>, reps: Binding<Int>, field: Field) {
        _weight = weight
        _reps = reps
        _field = State(initialValue: field)
        _entry = State(initialValue: Self.entry(for: field, weight: weight.wrappedValue, reps: reps.wrappedValue))
    }

    private static func entry(for field: Field, weight: Double, reps: Int) -> NumberEntry {
        switch field {
        case .weight: NumberEntry(value: weight, allowsDecimal: true, maximum: Limits.weight.upperBound)
        case .reps: NumberEntry(value: Double(reps), allowsDecimal: false, maximum: Double(Limits.reps.upperBound))
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                tile(.weight, title: "LB", value: weight > 0 ? Format.weight(weight) : "BW")
                tile(.reps, title: "REPS", value: "\(reps)")
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach([[1, 2, 3], [4, 5, 6], [7, 8, 9]], id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { digitKey($0) } }
                }
                GridRow {
                    key(".", identifier: "keyPoint") { entry.typeDecimalPoint() }
                        .opacity(entry.allowsDecimal ? 1 : 0)
                        .disabled(!entry.allowsDecimal)
                    digitKey(0)
                    key("⌫", identifier: "keyDelete") { entry.deleteLast() }
                        .accessibilityLabel("Delete")
                }
            }
            Button(field == .weight ? "Next: reps" : "Done") {
                Haptics.tap()
                if field == .weight { switchTo(.reps) } else { dismiss() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("keyNext")
        }
        .padding(.horizontal, 18)
        .padding(.top, 26)
        .padding(.bottom, 8)
        .presentationDetents([.height(480)])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }

    private func tile(_ tileField: Field, title: String, value: String) -> some View {
        let isActive = tileField == field
        return Button {
            Haptics.tap()
            switchTo(tileField)
        } label: {
            VStack(spacing: 0) {
                Text(title).font(.caption2.bold()).foregroundStyle(.secondary)
                Text(isActive ? (entry.text.isEmpty ? "–" : entry.text) : value)
                    .font(.number(.largeTitle))
                    .foregroundStyle(isActive ? (entry.isUntouched ? Theme.accent.opacity(0.6) : Theme.accent) : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous)
                    .strokeBorder(isActive ? Theme.accent : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(PressableStyle())
    }

    private func digitKey(_ digit: Int) -> some View {
        key("\(digit)", identifier: "key\(digit)") { entry.type(digit: digit) }
    }

    private func key(_ text: String, identifier: String, action: @escaping () -> Bool) -> some View {
        Button {
            if action() { Haptics.tap() } else { Haptics.rejected() }
            commit()
        } label: {
            Text(text)
                .font(.number(.title, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Theme.raised, in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(identifier)
    }

    private func switchTo(_ newField: Field) {
        guard newField != field else { return }
        field = newField
        entry = Self.entry(for: newField, weight: weight, reps: reps)
    }

    private func commit() {
        switch field {
        case .weight: weight = entry.value
        case .reps: if entry.value >= 1 { reps = Int(entry.value) }
        }
    }
}
