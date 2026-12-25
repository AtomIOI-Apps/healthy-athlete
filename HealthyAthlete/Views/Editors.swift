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
            .sheetList()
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
            .sheetList()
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
        .presentationBackground(Theme.sheet)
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
    @State private var machine: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SetInputs(weight: $weight, reps: $reps, rir: $rir,
                              increment: set.item?.exercise?.weightIncrement ?? 5)
                        .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
                    Toggle("Warm-up", isOn: $isWarmup)
                    if machines.contains(where: { $0 != nil }) {
                        Picker("Machine", selection: $machine) {
                            ForEach(machines, id: \.self) { Text($0 ?? Self.unnamed).tag($0) }
                        }
                        .accessibilityIdentifier("setMachine")
                    }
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
            .sheetList()
            .navigationTitle(set.item?.displayName ?? "Set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        set.weight = weight
                        set.reps = reps
                        // A set logged without RIR stays that way unless you set one.
                        if set.rir != nil || rir != Prefill.defaultRIR { set.rir = rir }
                        set.isWarmup = isWarmup
                        set.machine = machine
                        try? context.save()
                        Haptics.logged()
                        dismiss()
                    }
                }
            }
            .onAppear {
                weight = set.weight
                reps = set.reps
                rir = set.rir ?? Prefill.defaultRIR
                isWarmup = set.isWarmup
                // The list has one spelling per machine, so pick that one.
                machine = machines.first { Machines.same($0, set.machine) } ?? set.machine
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.sheet)
    }

    private static var unnamed: String { "Not named" }

    private var machines: [String?] { self.set.item.map { WorkoutActions.machines(for: $0) } ?? [] }
}

/// Set the weight and reps of a planned set before you get to it.
struct UpcomingSetSheet: View {
    let set: UpcomingSet

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(LiveWorkout.self) private var live
    /// The same rules as the logger: a new weight suggests reps until you pick them.
    @State private var draft: SetDraft

    init(set: UpcomingSet) {
        self.set = set
        _draft = State(initialValue: SetDraft(itemID: set.item.id, loggedSets: set.index, suggestion: set.numbers.suggestion))
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Set \(set.index + 1) of \(set.item.targetSets)").font(.title3.bold())
                    Text(set.lastTime.map { "\(set.item.displayName) · last \(Format.set($0))" } ?? set.item.displayName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if set.isPicked {
                    Button("Reset") { save(nil) }
                        .font(.system(.body, weight: .semibold))
                        .accessibilityHint("Goes back to the suggested numbers")
                        .accessibilityIdentifier("resetUpcoming")
                }
            }
            SetInputs(weight: Binding(get: { draft.weight }, set: { draft.setWeight($0) }),
                      reps: Binding(get: { draft.reps }, set: { draft.setReps($0) }),
                      rir: Binding(get: { draft.rir }, set: { draft.setRIR($0) }),
                      increment: set.item.exercise?.weightIncrement ?? 5, maxHeight: 180)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            Button("Save") { save(draft.numbers) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("saveUpcoming")
        }
        .padding(20)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("upcomingSheet")
        .presentationDetents([.height(360)])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
        .presentationContentInteraction(.scrolls)
    }

    private func save(_ numbers: SetNumbers?) {
        Haptics.tap()
        withAnimation(Theme.spring) { live.pick(numbers, forSetAt: set.index, of: set.item, in: context) }
        dismiss()
    }
}

/// Jot down one thing to remember the next time you do this exercise.
struct NextTimeNoteSheet: View {
    let exercise: Exercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Note for next time").font(.title3.bold())
                Text(exercise.name).font(.subheadline).foregroundStyle(.secondary)
            }
            TextField("e.g. try 190, seat on 4", text: $text, axis: .vertical)
                .lineLimit(2...4)
                .focused($isFocused)
                .padding(14)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
                .accessibilityIdentifier("quickNoteField")
            Button("Save") {
                WorkoutActions.setNextTimeNote(text, on: exercise, in: context)
                Haptics.tap()
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("quickNoteSave")
        }
        .padding(20)
        .padding(.top, 8)
        .presentationDetents([.height(270)])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
        .onAppear {
            text = exercise.nextTimeNote
            isFocused = true
        }
    }
}

/// Notes, settings and full history for one exercise.
struct ExerciseDetailView: View {
    @Bindable var exercise: Exercise
    var showsDoneButton = false
    @State private var showsForm = false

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
            Section {
                if let example = exercise.example {
                    FormPreview(example: example) { showsForm = true }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.black.opacity(0.35))
                } else {
                    Button("Choose a 3D example") { showsForm = true }
                }
            }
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
            Section("Plates") {
                PlateSettings(exercise: exercise)
            }
            Section {
                NavigationLink { MusclePicker(exercise: exercise) } label: {
                    LabeledContent("Muscles", value: exercise.muscles.map(MusclePicker.summary) ?? "Not set")
                }
                .accessibilityIdentifier("muscles")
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
                        ForEach(item.machinesUsed.reversed(), id: \.self) { machine in
                            let sets = Format.sets(Machines.sets(item.orderedSets.map(\.value), on: machine))
                            Text([machine, sets].compactMap(\.self).joined(separator: ": "))
                                .font(.subheadline.monospacedDigit())
                        }
                    }
                }
            }
        }
        .themedList(Theme.exercises)
        .sheet(isPresented: $showsForm) { FormSheet(exercise: exercise) }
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
