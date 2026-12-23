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
    @State private var showFinish = false
    @State private var isResting = true
    /// The list of every exercise, until you tap one.
    @State private var showsOverview = false
    @State private var noteExercise: Exercise?
    @State private var preset: SetPreset?

    private var items: [SessionItem] { session.orderedItems }

    /// The exercise that's open: the one you tapped, else whatever is next.
    /// nil once every planned set is done.
    private var activeItem: SessionItem? {
        items.first { $0.id == focusedItemID } ?? WorkoutActions.upNext(in: session)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // Kept while the list is up, so numbers you've already picked are still there after.
                if let item = activeItem {
                    focusPanel(item)
                        .opacity(showsOverview ? 0 : 1)
                        .scaleEffect(showsOverview ? 0.96 : 1)
                        .allowsHitTesting(!showsOverview)
                        .accessibilityHidden(showsOverview)
                }
                if showsOverview || activeItem == nil {
                    overview.transition(.opacity)
                }
            }
            .background { ColorWash(tint: washTint).animation(.easeInOut(duration: 0.8), value: washTint) }
            .onChange(of: activeItem?.id) { _, _ in
                WorkoutActions.refreshRestNotification(for: session, focus: activeItem)
            }
            .task(id: restEnd) { await followRest() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { isPresented = false } label: { Image(systemName: "chevron.down") }
                        .tint(.primary)
                        .accessibilityLabel("Minimize")
                        .accessibilityIdentifier("closeWorkout")
                }
                if activeItem != nil {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: toggleOverview) { Image(systemName: showsOverview ? "xmark" : "list.bullet") }
                            .tint(.primary)
                            .accessibilityLabel(showsOverview ? "Back to your set" : "All exercises")
                            .accessibilityIdentifier("showWorkout")
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(session.name).font(.headline)
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text("\(Format.duration(ctx.date.timeIntervalSince(session.startedAt))) · \(session.plannedSetsDone)/\(session.plannedSetCount) sets")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Finish") { showFinish = true }
                        .prominentBarButton()
                        .accessibilityIdentifier("finishWorkout")
                }
            }
            .confirmationDialog(pendingEdit?.title ?? "", isPresented: Binding(
                get: { pendingEdit != nil }, set: { if !$0 { pendingEdit = nil } }
            ), titleVisibility: .visible, presenting: pendingEdit) { pending in
                Button("Just today") { apply(pending, .today) }
                Button("Today + update template") { apply(pending, .todayAndTemplate) }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showFinish) {
                FinishSheet(session: session) {
                    Haptics.celebrate()
                    showFinish = false
                    isPresented = false
                    WorkoutActions.finish(session, in: context)
                } onDiscard: {
                    showFinish = false
                    isPresented = false
                    WorkoutActions.discard(session, in: context)
                }
            }
            .sheet(item: $noteExercise) { NextTimeNoteSheet(exercise: $0) }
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

    // MARK: One exercise

    /// Everything for the set you're on, in one panel: the plan, today's sets, the rest timer and the logger.
    private func focusPanel(_ item: SessionItem) -> some View {
        VStack(spacing: 12) {
            // Stacked, so the finished exercise slides out while the next one slides in.
            ZStack(alignment: .top) {
                ExerciseCard(
                    item: item,
                    session: session,
                    onFold: toggleOverview,
                    onEditSet: { editingSet = $0 },
                    onNote: { noteExercise = $0 },
                    onUseTarget: { preset = $0 },
                    menu: { menu(for: item) }
                )
                .id(item.id)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
                .layoutPriority(-1)
            VStack(spacing: 12) {
                if let last = session.lastSet {
                    RestIsland(lastSetAt: last.completedAt, restSeconds: last.restSeconds) { delta in
                        WorkoutActions.adjustRest(by: delta, in: session, focus: activeItem, context: context)
                    } onSkip: {
                        WorkoutActions.skipRest(in: session, context: context)
                    }
                }
                logger(item)
            }
            // The wheels need a fixed height, so very large text sizes stop growing here.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .padding(14)
        .background(Theme.card, in: panelShape)
        .clipShape(panelShape)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        // The note sheet's keyboard would squeeze the panel behind it.
        .ignoresSafeArea(.keyboard)
    }

    private var panelShape: RoundedRectangle { RoundedRectangle(cornerRadius: 34, style: .continuous) }

    private func logger(_ item: SessionItem) -> some View {
        let lastSets = WorkoutActions.lastPerformance(of: item.exercise, excluding: session)?
            .orderedSets.map(\.value) ?? []
        return SetComposer(item: item, lastTime: lastSets, preset: preset) { weight, reps, rir, isWarmup in
            log(on: item, weight: weight, reps: reps, rir: rir, isWarmup: isWarmup)
        }
    }

    // MARK: Every exercise

    private var overview: some View {
        ScrollView {
            VStack(spacing: 10) {
                ForEach(items) { item in
                    ExerciseRow(item: item, isCurrent: item.id == activeItem?.id,
                                onOpen: { open(item) }, menu: { menu(for: item) })
                }
                addExerciseButton
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .floatingBottomBar {
            if !items.isEmpty && activeItem == nil {
                VStack(spacing: 10) {
                    Text("Every planned set is done").font(.headline)
                    Button("Finish workout") { showFinish = true }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .padding(14)
                .floatingGlass(in: panelShape)
                .padding(.horizontal, 10)
            }
        }
    }

    private var addExerciseButton: some View {
        Button { showAddExercise = true } label: {
            Label("Add exercise", systemImage: "plus")
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("addExercise")
    }

    // MARK: Rest

    private var restEnd: Date? {
        session.lastSet.map { $0.completedAt.addingTimeInterval(TimeInterval($0.restSeconds)) }
    }

    /// Dim forest while you rest, bright mint when it's time to lift, readable from across the room.
    private var washTint: Color {
        session.lastSet == nil || isResting ? Theme.forest : Theme.accent
    }

    private func followRest() async {
        let wait = restEnd?.timeIntervalSinceNow ?? 0
        isResting = wait > 0
        guard wait > 0 else { return }
        try? await Task.sleep(for: .seconds(wait))
        if !Task.isCancelled { isResting = false }
    }

    private func open(_ item: SessionItem) {
        Haptics.tap()
        withAnimation(Theme.spring) {
            focusedItemID = item.id
            showsOverview = false
        }
    }

    private func toggleOverview() {
        Haptics.tap()
        withAnimation(Theme.spring) { showsOverview.toggle() }
    }

    private func log(on item: SessionItem, weight: Double, reps: Int, rir: Int, isWarmup: Bool) {
        withAnimation(Theme.spring) {
            let set = WorkoutActions.logSet(on: item, weight: weight, reps: reps, rir: rir, isWarmup: isWarmup, in: context)
            // Stay until the exercise is done, then move on to whatever is next.
            focusedItemID = item.isFinished && !isWarmup ? nil : item.id
            let sets = item.orderedSets
            let record = Strength.recordIndex(today: sets.map(\.value),
                                              prior: WorkoutActions.priorSets(of: item.exercise, excluding: session))
            if let record, sets[record].id == set.id { Haptics.celebrate() } else { Haptics.logged() }
        }
    }

    // MARK: Editing the plan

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
        withAnimation(Theme.spring) {
            for edit in pending.edits {
                WorkoutActions.apply(edit, scope: scope, to: session, in: context)
            }
        }
        pendingEdit = nil
        WorkoutActions.refreshRestNotification(for: session, focus: activeItem)
    }
}

/// What you did, before you call it done.
private struct FinishSheet: View {
    let session: WorkoutSession
    let onFinish: () -> Void
    let onDiscard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    private var working: [SetValue] { session.allSets.map(\.value).filter { !$0.isWarmup } }
    private var setsLeft: Int { max(0, session.plannedSetCount - session.plannedSetsDone) }

    /// Exercises where today has the best set so far.
    private var records: [String] {
        session.orderedItems.filter { item in
            Strength.recordIndex(today: item.orderedSets.map(\.value),
                                 prior: WorkoutActions.priorSets(of: item.exercise, excluding: session)) != nil
        }.map(\.displayName)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text(session.name).font(.system(.title2, weight: .bold))
            HStack(spacing: 10) {
                stat("Time", Format.duration(Date().timeIntervalSince(session.startedAt)))
                stat("Sets", "\(working.count)")
                stat("Pounds", Int(Format.volume(working)).formatted())
            }
            if !records.isEmpty {
                Label("Best yet: \(records.joined(separator: ", "))", systemImage: "trophy.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.record)
            }
            if setsLeft > 0 {
                Text("\(setsLeft) planned \(setsLeft == 1 ? "set" : "sets") left")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !session.allSets.isEmpty {
                Button("Finish workout", action: onFinish)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("confirmFinish")
            }
            HStack {
                Button("Discard", role: .destructive) { confirmDiscard = true }
                    .foregroundStyle(.red)
                Spacer()
                Button("Keep going") { dismiss() }
            }
            .font(.system(.body, weight: .semibold))
            .padding(.horizontal, 8)
        }
        .padding(20)
        .padding(.top, 10)
        .presentationDetents([.height(390)])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive, action: onDiscard)
        } message: {
            Text("Its logged sets are deleted.")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.number(.title2)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}
