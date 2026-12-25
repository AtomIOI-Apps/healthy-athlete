import AthleteKit
import SwiftData
import SwiftUI

/// Opens the 3D example. Shown under the name of the exercise you're on.
struct FormButton: View {
    let exerciseName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Form", systemImage: "figure.strengthtraining.traditional")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Proper form for \(exerciseName)")
        .accessibilityIdentifier("form-\(exerciseName)")
    }
}

/// How to do an exercise: the movement in 3D, the muscles it works and what to watch for.
struct FormSheet: View {
    @Bindable var exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = FormPlayback()
    @State private var showsPicker = false

    var body: some View {
        NavigationStack {
            Group {
                if let example = exercise.example {
                    ScrollView { content(example) }
                        .onChange(of: example.id, initial: true) { playback.start(example, playing: !reduceMotion) }
                } else {
                    ContentUnavailableView {
                        Label("No example yet", systemImage: "figure.strengthtraining.traditional")
                    } description: {
                        Text("Choose the movement closest to \(exercise.name).")
                    } actions: {
                        Button("Choose example") { showsPicker = true }
                    }
                }
            }
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { showsPicker = true } label: { Image(systemName: "arrow.left.arrow.right") }
                        .tint(.primary)
                        .accessibilityLabel("Choose another example")
                        .accessibilityIdentifier("formChoose")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("formDone")
                }
            }
            .navigationDestination(isPresented: $showsPicker) { FormPicker(exercise: exercise) }
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.sheet)
    }

    private func content(_ example: ExerciseExample) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            FormStage(example: example, playback: playback, tilts: false)
                .frame(height: 380)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if ExerciseName.key(example.title) != ExerciseName.key(exercise.name) {
                        Text("Shown: \(example.title)")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(14)
                    }
                }
            if !example.isHold { FormScrubber(example: example, playback: playback) }
            FormMuscles(example: example)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(example.cues.enumerated()), id: \.offset) { index, cue in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.number(.subheadline))
                            .foregroundStyle(.black)
                            .frame(width: 26, height: 26)
                            .background(Theme.accent, in: Circle())
                            .accessibilityHidden(true)
                        Text(cue).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Label {
                    Text("Avoid: \(example.avoid.prefix(1).lowercased() + example.avoid.dropFirst())")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").frame(width: 26)
                }
                .foregroundStyle(Theme.cue)
                .padding(.top, 2)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .padding(16)
    }
}

/// Play and pause, and a slider to stop at any point of the rep.
private struct FormScrubber: View {
    let example: ExerciseExample
    let playback: FormPlayback

    var body: some View {
        HStack(spacing: 14) {
            Button {
                Haptics.tap()
                playback.isPlaying.toggle()
            } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Theme.raised, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("formPlay")
            Slider(value: Binding(get: { playback.position }, set: { playback.scrub(to: $0, of: example) }), in: 0...1)
                .accessibilityLabel("Position in the rep")
                .accessibilityIdentifier("formPosition")
        }
    }
}

/// The muscles that light up on the figure, main ones first.
private struct FormMuscles: View {
    let example: ExerciseExample

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            line(example.main, "Main", Theme.accent)
            if !example.helping.isEmpty { line(example.helping, "Helping", FormColors.helping) }
        }
        .font(.subheadline)
    }

    private func line(_ muscles: [String], _ title: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title).foregroundStyle(.secondary)
            Text(muscles.map { Self.names[$0] ?? $0.capitalized }.joined(separator: ", "))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private static let names = [
        "frontDelts": "Front delts", "sideDelts": "Side delts", "rearDelts": "Rear delts", "upperBack": "Upper back",
        "lowerBack": "Lower back", "adductors": "Inner thighs",
    ]
}

/// Picks the example by hand, for names the app doesn't know or gets wrong.
struct FormPicker: View {
    let exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var query = ""

    private var examples: [ExerciseExample] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return FormLibrary.all
            .filter { trimmed.isEmpty || $0.title.localizedCaseInsensitiveContains(trimmed) }
            .sorted { $0.title < $1.title }
    }

    var body: some View {
        List {
            if exercise.formID != nil {
                Button("Go by the exercise's name") { pick(nil) }
                    .listRowBackground(Theme.card)
            }
            ForEach(examples) { example in
                Button { pick(example.id) } label: {
                    HStack {
                        Text(example.title).foregroundStyle(.primary)
                        Spacer()
                        if example.id == exercise.example?.id {
                            Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        }
                    }
                }
                .tint(.primary)
                .listRowBackground(Theme.card)
                .accessibilityIdentifier("example-\(example.id)")
            }
        }
        .sheetList()
        .searchable(text: $query, prompt: "Search")
        .navigationTitle("Choose example")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pick(_ id: String?) {
        Haptics.tap()
        exercise.formID = id
        try? context.save()
        dismiss()
    }
}

/// The example at the top of an exercise's own screen. Opens the full instructions.
struct FormPreview: View {
    let example: ExerciseExample
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = FormPlayback()

    var body: some View {
        VStack(spacing: 0) {
            FormStage(example: example, playback: playback, tilts: false)
                .frame(height: 260)
            Button(action: onOpen) {
                HStack {
                    Label("How to do it", systemImage: "figure.strengthtraining.traditional")
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 18)
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("openForm")
        }
        .onChange(of: example.id, initial: true) { playback.start(example, playing: !reduceMotion) }
    }
}
