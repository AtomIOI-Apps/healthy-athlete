import SwiftUI
import SwiftData
import AthleteKit

/// Search existing exercises or create one by name.
struct ExercisePickerView: View {
    let excluded: Set<UUID>
    let onPick: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var query = ""

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var filtered: [Exercise] {
        trimmed.isEmpty ? exercises : exercises.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }
    private var exactMatch: Bool {
        exercises.contains { $0.name.compare(trimmed, options: .caseInsensitive) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            List {
                if !trimmed.isEmpty && !exactMatch {
                    Button {
                        let exercise = Exercise(name: trimmed)
                        context.insert(exercise)
                        try? context.save()
                        pick(exercise)
                    } label: {
                        Label("Create “\(trimmed)”", systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("createExercise")
                }
                ForEach(filtered) { exercise in
                    let isExcluded = excluded.contains(exercise.id)
                    Button { pick(exercise) } label: {
                        HStack {
                            Text(exercise.name).foregroundStyle(isExcluded ? .secondary : .primary)
                            Spacer()
                            if isExcluded { Text("In workout").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .disabled(isExcluded)
                }
                if exercises.isEmpty && trimmed.isEmpty {
                    Text("Type a name to create your first exercise.")
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or create")
            .navigationTitle("Choose exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
    }

    private func pick(_ exercise: Exercise) {
        dismiss()
        onPick(exercise)
    }
}

/// Sets, rep range and rest for one exercise slot.
struct TargetsEditor: View {
    let title: String
    @State var sets: Int
    @State var repMin: Int
    @State var repMax: Int
    @State var restSeconds: Int
    let onSave: (_ sets: Int, _ repMin: Int, _ repMax: Int, _ rest: Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Stepper("Sets: \(sets)", value: $sets, in: Limits.sets)
                Stepper("Min reps: \(repMin)", value: $repMin, in: Limits.reps)
                    .onChange(of: repMin) { _, v in if repMax < v { repMax = v } }
                Stepper("Max reps: \(repMax)", value: $repMax, in: Limits.reps)
                    .onChange(of: repMax) { _, v in if repMin > v { repMin = v } }
                Stepper("Rest: \(Format.duration(TimeInterval(restSeconds)))", value: $restSeconds, in: Limits.restSeconds, step: 15)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        dismiss()
                        onSave(sets, repMin, repMax, restSeconds)
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Fix a logged set: weight, reps, RIR, warm-up, or delete it.
struct EditSetView: View {
    @Bindable var set: LoggedSet
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var weight: Double = 0
    @State private var reps: Int = 0
    @State private var rir: Int = Prefill.defaultRIR
    @State private var isWarmup = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .center) {
                        WeightInput(weight: $weight, increment: set.item?.exercise?.weightIncrement ?? 5)
                        RepsInput(reps: $reps)
                        Spacer(minLength: 0)
                        RIRDial(rir: $rir)
                    }
                    Toggle("Warm-up", isOn: $isWarmup)
                } footer: {
                    Text("Logged \(set.completedAt.formatted(date: .abbreviated, time: .shortened))")
                }
                Section {
                    Button("Delete set", role: .destructive) {
                        dismiss()
                        WorkoutActions.delete(set, in: context)
                    }
                }
            }
            .navigationTitle(set.item?.displayName ?? "Set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        set.weight = weight
                        set.reps = reps
                        set.rir = rir
                        set.isWarmup = isWarmup
                        try? context.save()
                        dismiss()
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
            .onAppear {
                weight = set.weight
                reps = set.reps
                rir = set.rir ?? Prefill.defaultRIR
                isWarmup = set.isWarmup
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Notes, settings and full history for one exercise.
struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise
    var showsDoneButton = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private var nextTimeBinding: Binding<String> {
        Binding(
            get: { exercise.nextTimeNote },
            set: { text in
                exercise.nextTimeNote = text
                exercise.nextTimeNoteWrittenAt = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Date()
            }
        )
    }

    private var history: [SessionItem] {
        (exercise.sessionItems ?? [])
            .filter { $0.session?.endedAt != nil && !($0.sets ?? []).isEmpty }
            .sorted { ($0.session?.startedAt ?? .distantPast) > ($1.session?.startedAt ?? .distantPast) }
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("Exercise name", text: $exercise.name)
            }
            Section {
                TextField("e.g. elbows tucked, pause at the bottom", text: $exercise.pinnedCue, axis: .vertical)
                    .accessibilityIdentifier("pinnedCueField")
            } header: {
                Text("Form cue (always shown)")
            }
            Section {
                TextField("e.g. try 190 for the first set", text: nextTimeBinding, axis: .vertical)
                    .accessibilityIdentifier("nextTimeField")
            } header: {
                Text("Note for next time (shown once)")
            }
            Section("Settings") {
                Stepper("Default rest: \(Format.duration(TimeInterval(exercise.defaultRestSeconds)))",
                        value: $exercise.defaultRestSeconds, in: Limits.restSeconds, step: 15)
                Picker("Weight step", selection: $exercise.weightIncrement) {
                    ForEach([1.0, 2.5, 5.0, 10.0], id: \.self) { step in
                        Text("\(Format.weight(step)) lb").tag(step)
                    }
                }
            }
            Section("History") {
                if history.isEmpty {
                    Text("No finished workouts with this exercise yet.").foregroundStyle(.secondary)
                }
                ForEach(history) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.session?.startedAt.formatted(date: .abbreviated, time: .omitted) ?? "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(Format.sets(item.orderedSets.map(\.value)))
                            .font(.subheadline.monospacedDigit())
                    }
                }
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { try? context.save(); dismiss() }
                }
            }
        }
        .onDisappear { try? context.save() }
    }
}
