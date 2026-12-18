import SwiftUI
import SwiftData
import AthleteKit

/// An edit waiting for "Just today" / "Update template".
struct PendingEdit: Identifiable {
    let id = UUID()
    let title: String
    let edits: [PlanEdit]
}

struct ActiveWorkoutView: View {
    @Bindable var session: WorkoutSession
    @Binding var isPresented: Bool

    @Environment(\.modelContext) private var context
    @State private var focusedItemID: UUID?
    @State private var pendingEdit: PendingEdit?
    @State private var swapItem: SessionItem?
    @State private var targetsItem: SessionItem?
    @State private var notesExercise: Exercise?
    @State private var editingSet: LoggedSet?
    @State private var showAddExercise = false
    @State private var confirmFinish = false

    private var items: [SessionItem] { session.orderedItems }

    /// The exercise whose logger is open: the one you tapped, else the first one short of its target.
    private var activeItemID: UUID? {
        if let focusedItemID, items.contains(where: { $0.id == focusedItemID }) { return focusedItemID }
        return (items.first { $0.workingSetCount < $0.targetSets } ?? items.last)?.id
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LastSetLine(lastSetAt: session.lastSet?.completedAt, restSeconds: session.lastSet?.item?.restSeconds)
                        .padding(.vertical, 4)
                }

                ForEach(items) { item in
                    ExerciseSection(
                        item: item,
                        session: session,
                        isActive: item.id == activeItemID,
                        onFocus: { focusedItemID = item.id },
                        onEditSet: { editingSet = $0 },
                        menu: { menu(for: item) }
                    )
                }

                Section {
                    Button { showAddExercise = true } label: {
                        Label("Add exercise", systemImage: "plus")
                    }
                    .accessibilityIdentifier("addExercise")
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { isPresented = false } label: { Image(systemName: "chevron.down") }
                        .accessibilityLabel("Minimize")
                        .accessibilityIdentifier("closeWorkout")
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(session.name).font(.headline)
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text(Format.duration(ctx.date.timeIntervalSince(session.startedAt)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Finish") { confirmFinish = true }
                        .bold()
                        .accessibilityIdentifier("finishWorkout")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
            .confirmationDialog(pendingEdit?.title ?? "", isPresented: Binding(
                get: { pendingEdit != nil }, set: { if !$0 { pendingEdit = nil } }
            ), titleVisibility: .visible, presenting: pendingEdit) { pending in
                Button("Just today") { apply(pending, .today) }
                Button("Today + update template") { apply(pending, .todayAndTemplate) }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Finish workout?", isPresented: $confirmFinish, titleVisibility: .visible) {
                if session.allSets.isEmpty {
                    Button("Discard workout", role: .destructive) {
                        isPresented = false
                        WorkoutActions.discard(session, in: context)
                    }
                } else {
                    Button("Finish workout") {
                        isPresented = false
                        WorkoutActions.finish(session, in: context)
                    }
                    Button("Discard workout", role: .destructive) {
                        isPresented = false
                        WorkoutActions.discard(session, in: context)
                    }
                }
                Button("Keep going", role: .cancel) {}
            }
            .sheet(isPresented: $showAddExercise) {
                ExercisePickerView(excluded: Set(items.compactMap { $0.exercise?.id })) { exercise in
                    let new = PlanItem(exerciseID: exercise.id, restSeconds: exercise.defaultRestSeconds)
                    request(PendingEdit(title: "Add \(exercise.name)", edits: [.add(new, after: nil)]))
                    focusedItemID = new.id
                }
            }
            .sheet(item: $swapItem) { item in
                ExercisePickerView(excluded: Set(items.compactMap { $0.exercise?.id })) { exercise in
                    if let from = item.exercise?.id {
                        request(PendingEdit(title: "Swap \(item.displayName) → \(exercise.name)",
                                            edits: [.swap(exerciseID: from, to: exercise.id)]))
                    }
                }
            }
            .sheet(item: $targetsItem) { item in
                TargetsEditor(title: item.displayName, sets: item.targetSets, repMin: item.repMin,
                              repMax: item.repMax, restSeconds: item.restSeconds) { sets, lo, hi, rest in
                    guard let id = item.exercise?.id else { return }
                    request(PendingEdit(title: "Change \(item.displayName) targets", edits: [
                        .setTargetSets(exerciseID: id, sets: sets),
                        .setRepRange(exerciseID: id, min: lo, max: hi),
                        .setRest(exerciseID: id, seconds: rest),
                    ]))
                }
            }
            .sheet(item: $notesExercise) { exercise in
                NavigationStack { ExerciseDetailView(exercise: exercise, showsDoneButton: true) }
            }
            .sheet(item: $editingSet) { set in
                EditSetView(set: set)
            }
        }
    }

    @ViewBuilder
    private func menu(for item: SessionItem) -> some View {
        if let exID = item.exercise?.id {
            Button { request(PendingEdit(title: "Add a set to \(item.displayName)", edits: [.setTargetSets(exerciseID: exID, sets: item.targetSets + 1)])) } label: {
                Label("Add set (\(item.targetSets + 1))", systemImage: "plus.circle")
            }
            Button { request(PendingEdit(title: "Remove a set from \(item.displayName)", edits: [.setTargetSets(exerciseID: exID, sets: item.targetSets - 1)])) } label: {
                Label("Remove set (\(item.targetSets - 1))", systemImage: "minus.circle")
            }
            .disabled(item.targetSets <= 1)
            Button { targetsItem = item } label: { Label("Reps & rest…", systemImage: "slider.horizontal.3") }
            Button { notesExercise = item.exercise } label: { Label("Notes & history…", systemImage: "note.text") }
            Divider()
            Button { swapItem = item } label: { Label("Swap exercise…", systemImage: "arrow.left.arrow.right") }
                .disabled(!(item.sets ?? []).isEmpty)
            Button { request(PendingEdit(title: "Move \(item.displayName) up", edits: [.moveUp(exerciseID: exID)])) } label: {
                Label("Move up", systemImage: "arrow.up")
            }
            .disabled(item.id == items.first?.id)
            Button { request(PendingEdit(title: "Move \(item.displayName) down", edits: [.moveDown(exerciseID: exID)])) } label: {
                Label("Move down", systemImage: "arrow.down")
            }
            .disabled(item.id == items.last?.id)
            Divider()
            Button(role: .destructive) {
                let logged = (item.sets ?? []).count
                let title = logged > 0 ? "Remove \(item.displayName) and its \(logged) logged set(s)?" : "Remove \(item.displayName)"
                request(PendingEdit(title: title, edits: [.remove(exerciseID: exID)]))
            } label: {
                Label("Remove exercise", systemImage: "trash")
            }
        }
    }

    /// Without a template there's nothing to update, so apply straight away.
    private func request(_ pending: PendingEdit) {
        if session.template == nil {
            apply(pending, .today)
        } else {
            pendingEdit = pending
        }
    }

    private func apply(_ pending: PendingEdit, _ scope: EditScope) {
        for edit in pending.edits {
            WorkoutActions.apply(edit, scope: scope, to: session, in: context)
        }
        pendingEdit = nil
    }
}

private struct ExerciseSection<MenuContent: View>: View {
    let item: SessionItem
    let session: WorkoutSession
    let isActive: Bool
    let onFocus: () -> Void
    let onEditSet: (LoggedSet) -> Void
    @ViewBuilder let menu: () -> MenuContent

    @Environment(\.modelContext) private var context

    var body: some View {
        let lastItem = WorkoutActions.lastPerformance(of: item.exercise, excluding: session)
        let lastSets = lastItem?.orderedSets.map(\.value) ?? []

        Section {
            if let exercise = item.exercise {
                if !exercise.pinnedCue.isEmpty {
                    Label(exercise.pinnedCue, systemImage: "pin.fill")
                        .font(.subheadline)
                        .foregroundStyle(.yellow)
                }
                if Notes.showAsReminder(note: exercise.nextTimeNote, writtenAt: exercise.nextTimeNoteWrittenAt,
                                        sessionStartedAt: session.startedAt) {
                    HStack(alignment: .top) {
                        Label(exercise.nextTimeNote, systemImage: "lightbulb.fill")
                            .font(.subheadline)
                            .foregroundStyle(.cyan)
                        Spacer()
                        Button("Got it") { WorkoutActions.setNextTimeNote("", on: exercise, in: context) }
                            .buttonStyle(.borderless)
                            .font(.subheadline.bold())
                    }
                } else if !exercise.nextTimeNote.isEmpty {
                    Label("Next time: \(exercise.nextTimeNote)", systemImage: "arrow.uturn.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let target = item.coachTargetText {
                Label(target, systemImage: "person.fill.checkmark")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)  // coach notes run up to ~100 chars; never truncate
                    .accessibilityIdentifier("coachTarget-\(item.displayName)")
            }

            if let lastItem, let date = lastItem.session?.startedAt {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last time · \(date.formatted(.relative(presentation: .named)))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(Format.sets(lastSets))
                        .font(.subheadline.monospacedDigit())
                        .accessibilityIdentifier("lastTime-\(item.displayName)")
                }
            }

            ForEach(Array(item.orderedSets.enumerated()), id: \.element.id) { _, set in
                SetRow(set: set, number: workingNumber(of: set))
                    .contentShape(Rectangle())
                    .onTapGesture { onEditSet(set) }
                    .swipeActions {
                        Button(role: .destructive) { WorkoutActions.delete(set, in: context) } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
            }

            if isActive {
                SetComposer(item: item, lastTime: lastSets) { weight, reps, rir, warm in
                    WorkoutActions.logSet(on: item, weight: weight, reps: reps, rir: rir, isWarmup: warm, in: context)
                }
            } else {
                Button(action: onFocus) {
                    Label(item.workingSetCount >= item.targetSets ? "Log another set" : "Log set",
                          systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderless)
            }
        } header: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                    Text("\(item.workingSetCount)/\(item.targetSets) sets · \(item.targetText) · rest \(Format.duration(TimeInterval(item.restSeconds)))")
                        .font(.caption)
                        .textCase(nil)
                }
                Spacer()
                Menu {
                    menu()
                } label: {
                    Image(systemName: "ellipsis.circle").font(.title3)
                }
                .accessibilityIdentifier("menu-\(item.displayName)")
            }
        }
    }

    private func workingNumber(of set: LoggedSet) -> Int? {
        guard !set.isWarmup else { return nil }
        let working = item.orderedSets.filter { !$0.isWarmup }
        return (working.firstIndex { $0.id == set.id } ?? 0) + 1
    }
}

struct SetRow: View {
    let set: LoggedSet
    /// nil = warm-up
    let number: Int?

    var body: some View {
        HStack(spacing: 12) {
            Text(number.map(String.init) ?? "W")
                .font(.subheadline.bold().monospacedDigit())
                .foregroundStyle(number == nil ? Color.secondary : Theme.accent)
                .frame(width: 24)
            Text(set.weight > 0 ? "\(Format.weight(set.weight)) lb" : "BW")
                .font(.body.monospacedDigit())
                .frame(minWidth: 70, alignment: .leading)
            Text("× \(set.reps)").font(.body.monospacedDigit())
            if let rir = set.rir {
                Text("@\(RIR.label(rir))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(set.completedAt.clockTime)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .opacity(number == nil ? 0.7 : 1)
    }
}
