import SwiftUI
import SwiftData
import AthleteKit

/// The plate sizes you have, the same for every exercise.
enum PlateRack {
    static let key = "plates.available"
    static let standard = encode(Plates.standard)

    static var available: [Double] { decode(UserDefaults.standard.string(forKey: key) ?? standard) }

    static func encode(_ plates: [Double]) -> String {
        plates.sorted(by: >).map(Format.weight).joined(separator: ",")
    }

    static func decode(_ text: String) -> [Double] {
        text.split(separator: ",").compactMap { Double($0) }
    }
}

/// What to put on the bar for the weight on the wheel. Tap for the calculator.
struct PlateRow: View {
    let weight: Double
    let setup: PlateSetup
    let action: () -> Void

    @AppStorage(PlateRack.key) private var rack = PlateRack.standard

    var body: some View {
        let match = Plates.match(weight, setup: setup, available: PlateRack.decode(rack))
        Button(action: action) {
            HStack(spacing: 10) {
                PlateStack(plates: match.nearest?.perSide ?? [], height: 26)
                    .frame(minWidth: 34, alignment: .leading)
                Text(match.text)
                    .font(.number(.subheadline, weight: .semibold))
                    .foregroundStyle(match.isExact ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(match.text)
        .accessibilityHint("Opens the plate calculator")
        .accessibilityIdentifier("plates")
    }
}

/// One end of the bar, seen from the front: the heaviest plate is innermost.
struct PlateStack: View {
    let plates: [Double]
    /// The tallest plate's height; everything else scales with it.
    let height: CGFloat

    /// More than this wouldn't fit across the screen; the text next to it has them all.
    private static let mostShown = 12

    var body: some View {
        HStack(spacing: height * 0.04) {
            bar(length: height * 0.3)
            ForEach(Array(plates.prefix(Self.mostShown).enumerated()), id: \.offset) { _, plate in
                RoundedRectangle(cornerRadius: height * 0.06, style: .continuous)
                    .fill(Theme.accent.opacity(Self.tone(plate)))
                    .frame(width: height * Self.thickness(plate), height: height * Self.size(plate))
            }
            bar(length: height * 0.3)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func bar(length: CGFloat) -> some View {
        Capsule().fill(Color.white.opacity(0.35)).frame(width: length, height: max(3, height * 0.1))
    }

    private static func size(_ plate: Double) -> CGFloat {
        switch plate {
        case 45...: 1
        case 35...: 0.86
        case 25...: 0.72
        case 10...: 0.56
        case 5...: 0.44
        default: 0.34
        }
    }

    private static func thickness(_ plate: Double) -> CGFloat {
        plate >= 45 ? 0.2 : plate >= 25 ? 0.17 : 0.12
    }

    private static func tone(_ plate: Double) -> Double {
        plate >= 45 ? 1 : plate >= 25 ? 0.8 : 0.6
    }
}

/// The calculator: the bar loaded up, how this exercise is loaded, and the plates you have.
struct PlateSheet: View {
    let item: SessionItem
    @Bindable var exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(LiveWorkout.self) private var live
    @AppStorage(PlateRack.key) private var rack = PlateRack.standard

    /// The wheels are on this exercise, so a weight picked here goes on them.
    private var isOnWheels: Bool { live.draft.itemID == item.id }

    private var weight: Double {
        isOnWheels ? live.draft.weight : SetNumbers(WorkoutActions.startingNumbers(for: item)).weight
    }

    var body: some View {
        NavigationStack {
            Form {
                if let setup = exercise.plateSetup {
                    Section { load(Plates.match(weight, setup: setup, available: PlateRack.decode(rack))) }
                }
                Section { PlateSettings(exercise: exercise) }
                if exercise.plateSetup != nil {
                    Section("Plates you have") { sizes }
                }
            }
            .sheetList()
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("platesDone")
                }
            }
        }
        .presentationDetents([.fraction(0.8), .large])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
        .onDisappear {
            try? context.save()
            live.scheduleRefresh()
        }
    }

    private func load(_ match: PlateMatch) -> some View {
        VStack(spacing: 12) {
            Text("\(Format.weight(weight)) lb").font(.number(.largeTitle))
            PlateStack(plates: match.nearest?.perSide ?? [], height: 84)
                .frame(maxWidth: .infinity)
            Text(match.text)
                .font(.number(.title3, weight: .semibold))
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("platesPerSide")
            if !match.isExact, isOnWheels {
                HStack(spacing: 10) {
                    ForEach([match.below, match.above].compactMap(\.self), id: \.weight) { option in
                        Button("Use \(Format.weight(option.weight))") {
                            Haptics.tap()
                            withAnimation(Theme.spring) { live.draft.setWeight(option.weight) }
                        }
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Theme.accent.opacity(0.14), in: Capsule())
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("useWeight-\(Format.weight(option.weight))")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }

    private var sizes: some View {
        let available = PlateRack.decode(rack)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Plates.sizes, id: \.self) { size in
                let isOn = available.contains(size)
                Button {
                    Haptics.tap()
                    withAnimation(Theme.spring) {
                        rack = PlateRack.encode(isOn ? available.filter { $0 != size } : available + [size])
                    }
                } label: {
                    Text(Format.weight(size))
                        .font(.number(.body, weight: .semibold))
                        .foregroundStyle(isOn ? .black : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? Theme.accent : Theme.raised, in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("\(Format.weight(size)) pound plates")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("plate-\(Format.weight(size))")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Form rows for how one exercise is loaded.
struct PlateSettings: View {
    @Bindable var exercise: Exercise

    var body: some View {
        Toggle("Loaded with plates", isOn: Binding(get: { exercise.plateSetup != nil }, set: { exercise.usesPlates = $0 }))
            .accessibilityIdentifier("usesPlates")
        if let setup = exercise.plateSetup {
            Stepper(setup.base > 0 ? "Bar: \(Format.weight(setup.base)) lb" : "Bar: not counted",
                    value: Binding(get: { setup.base }, set: { exercise.barWeight = $0 }), in: 0...150, step: 5)
                .accessibilityIdentifier("barWeight")
            Picker("Plates go on", selection: Binding(get: { setup.sides }, set: { exercise.plateSides = $0 })) {
                Text("Both sides").tag(2)
                Text("One stack").tag(1)
            }
        }
    }
}
