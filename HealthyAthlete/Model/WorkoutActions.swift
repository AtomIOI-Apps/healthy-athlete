import Foundation
import SwiftData
import AthleteKit

/// All writes that a workout makes go through here, so views stay thin.
@MainActor
enum WorkoutActions {

    // MARK: Sessions

    @discardableResult
    static func start(template: WorkoutTemplate?, in context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(name: template?.name ?? "Workout", template: template)
        context.insert(session)
        for (index, t) in (template?.orderedItems ?? []).enumerated() {
            let item = SessionItem(position: index, exercise: t.exercise, targetSets: t.targetSets,
                                   repMin: t.repMin, repMax: t.repMax, restSeconds: t.restSeconds)
            item.targetWeight = t.targetWeight
            item.targetReps = t.targetReps
            item.targetRIR = t.targetRIR
            item.targetNote = t.targetNote
            item.machine = lastMachine(for: t.exercise, excluding: session)
            context.insert(item)
            item.session = session
        }
        try? context.save()
        return session
    }

    static func finish(_ session: WorkoutSession, in context: ModelContext) {
        session.endedAt = Date()
        RestNotifications.cancel()
        try? context.save()
    }

    static func discard(_ session: WorkoutSession, in context: ModelContext) {
        RestNotifications.cancel()
        context.delete(session)
        try? context.save()
    }

    // MARK: Sets

    @discardableResult
    static func logSet(on item: SessionItem, weight: Double, reps: Int, rir: Int?, isWarmup: Bool,
                       in context: ModelContext) -> LoggedSet {
        let set = LoggedSet(weight: weight, reps: reps, rir: rir, isWarmup: isWarmup)
        set.machine = item.machine
        context.insert(set)
        set.item = item
        try? context.save()
        if let session = item.session { refreshRestNotification(for: session) }
        return set
    }

    static func delete(_ set: LoggedSet, in context: ModelContext) {
        let session = set.item?.session
        context.delete(set)
        try? context.save()
        if let session, session.isActive { refreshRestNotification(for: session) }
    }

    // MARK: Rest and what's next

    /// The exercise to do now or after the current rest; nil when every planned set is done.
    static func upNext(in session: WorkoutSession) -> SessionItem? {
        let items = session.orderedItems
        let plan = items.map { PlanProgress(id: $0.id, done: $0.workingSetCount, target: $0.targetSets) }
        let id = NextUp.after(session.lastSet?.item?.id, in: plan)
        return items.first { $0.id == id }
    }

    /// Adds or removes rest for the set you just logged. The plan keeps its own rest time.
    static func adjustRest(by delta: Int, in session: WorkoutSession, focus: SessionItem?, context: ModelContext) {
        guard let last = session.lastSet else { return }
        last.restOverrideSeconds = Rest.adjustedTarget(
            last.restSeconds, elapsed: Date().timeIntervalSince(last.completedAt), by: delta)
        try? context.save()
        refreshRestNotification(for: session, focus: focus)
    }

    static func skipRest(in session: WorkoutSession, context: ModelContext) {
        session.lastSet?.restOverrideSeconds = 0
        try? context.save()
        RestNotifications.cancel()
    }

    /// Points the pending rest notification at the current rest end and the exercise that's
    /// really next: `focus` (the one open on screen) or, without it, the next one in the plan.
    static func refreshRestNotification(for session: WorkoutSession, focus: SessionItem? = nil) {
        guard session.isActive, let last = session.lastSet, last.restSeconds > 0 else {
            RestNotifications.cancel()
            return
        }
        let body: String
        if let next = focus ?? upNext(in: session) {
            body = next.isFinished ? "Next: \(next.displayName)"
                : "Next: \(next.displayName), set \(next.workingSetCount + 1) of \(next.targetSets)"
        } else {
            body = "That was your last planned set."
        }
        RestNotifications.schedule(at: last.completedAt.addingTimeInterval(TimeInterval(last.restSeconds)), body: body)
    }

    // MARK: History

    /// The numbers to start from for the exercise's next working set on its machine.
    static func suggestion(for item: SessionItem) -> SetSuggestion {
        suggester(for: item)(item.orderedSets.map(\.value))
    }

    /// Suggests the set after the given ones. Looks up the history once, so it's cheap to call again.
    static func suggester(for item: SessionItem) -> ([SetValue]) -> SetSuggestion {
        let machine = item.machine, repMin = item.repMin, target = item.target
        let lastTime = lastPerformance(of: item.exercise, on: machine, excluding: item.session)?.sets ?? []
        let elsewhere = priorSets(of: item.exercise, excluding: item.session)
        return { today in
            Machines.suggestion(on: machine, today: today, lastTime: lastTime, elsewhere: elsewhere,
                                targetRepMin: repMin, target: target)
        }
    }

    /// What the wheels start at for the exercise's next working set: the numbers you picked
    /// ahead of time, else the suggested ones.
    static func startingNumbers(for item: SessionItem) -> SetSuggestion {
        item.pickedSets[item.workingSetCount]?.suggestion ?? suggestion(for: item)
    }

    /// Keeps numbers for a set you haven't got to yet; nil goes back to the suggested ones.
    static func pick(_ numbers: SetNumbers?, forSetAt index: Int, of item: SessionItem, in context: ModelContext) {
        item.pickedSets[index] = numbers
        try? context.save()
    }

    /// Last finished session's sets for this exercise on this machine, excluding the current session.
    static func lastPerformance(of exercise: Exercise?, on machine: String?,
                                excluding session: WorkoutSession?) -> PerformanceRecord? {
        History.lastPerformance(in: (exercise?.sessionItems ?? []).compactMap { performance($0) },
                                excludingSession: session?.id, machine: machine)
    }

    /// Every set of this exercise from finished sessions other than `session`.
    static func priorSets(of exercise: Exercise?, excluding session: WorkoutSession?) -> [SetValue] {
        (exercise?.sessionItems ?? [])
            .filter { $0.session?.endedAt != nil && $0.session?.id != session?.id }
            .flatMap { ($0.sets ?? []).map(\.value) }
    }

    private static func performance(_ item: SessionItem) -> PerformanceRecord? {
        guard let session = item.session else { return nil }
        return PerformanceRecord(sessionID: session.id, sessionStartedAt: session.startedAt,
                                 sessionFinished: session.endedAt != nil, sets: item.orderedSets.map(\.value))
    }

    /// For the recap: one per machine used in this workout, in the order you used them.
    /// Empty when the exercise has no working set.
    static func progress(of item: SessionItem) -> [(machine: String?, progress: ExerciseProgress)] {
        guard let today = performance(item) else { return [] }
        let others = (item.exercise?.sessionItems ?? []).compactMap { performance($0) }
        return Machines.used(in: today.workingSets).reversed().compactMap { machine in
            ExerciseProgress(today: today.on(machine), others: others.map { $0.on(machine) }).map { (machine, $0) }
        }
    }

    // MARK: Machines

    /// The machine you used most recently for this exercise, which a new workout starts on.
    static func lastMachine(for exercise: Exercise?, excluding session: WorkoutSession?) -> String? {
        Machines.used(in: priorSets(of: exercise, excluding: session)).first ?? nil
    }

    /// Every machine this exercise has been done on, most recent first, plus the one chosen now.
    static func machines(for item: SessionItem) -> [String?] {
        let all = (item.exercise?.sessionItems ?? []).flatMap { ($0.sets ?? []).map(\.value) }
        let used = Machines.used(in: all)
        return used.contains { Machines.same($0, item.machine) } ? used : [item.machine] + used
    }

    /// The next sets go on `machine`. Sets already logged stay on theirs; numbers you picked ahead
    /// were for the old machine, so they go.
    static func setMachine(_ machine: String?, on item: SessionItem, in context: ModelContext) {
        item.machine = machine
        item.pickedSets = [:]
        try? context.save()
    }

    /// Renames a machine everywhere this exercise used it. `old` nil names the sets that have none;
    /// a `new` that's already in use combines the two.
    static func renameMachine(_ old: String?, to new: String, of exercise: Exercise, in context: ModelContext) {
        for item in exercise.sessionItems ?? [] {
            if Machines.same(item.machine, old) { item.machine = new }
            for set in item.sets ?? [] where Machines.same(set.machine, old) { set.machine = new }
        }
        try? context.save()
    }

    // MARK: Notes

    static func setNextTimeNote(_ text: String, on exercise: Exercise, in context: ModelContext) {
        exercise.nextTimeNote = text.trimmingCharacters(in: .whitespacesAndNewlines)
        exercise.nextTimeNoteWrittenAt = exercise.nextTimeNote.isEmpty ? nil : Date()
        try? context.save()
    }

    // MARK: Plan edits ("Just today" / "Update template")

    static func apply(_ edit: PlanEdit, scope: EditScope, to session: WorkoutSession, in context: ModelContext) {
        applyToSession(edit, session, context)
        if scope == .todayAndTemplate, let template = session.template {
            applyToTemplate(edit, template, context)
        }
        try? context.save()
    }

    static func apply(_ edit: PlanEdit, to template: WorkoutTemplate, in context: ModelContext) {
        applyToTemplate(edit, template, context)
        try? context.save()
    }

    private static func exercise(_ id: UUID, _ context: ModelContext) -> Exercise? {
        let descriptor = FetchDescriptor<Exercise>(predicate: #Predicate<Exercise> { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private static func applyToSession(_ edit: PlanEdit, _ session: WorkoutSession, _ context: ModelContext) {
        let current = session.orderedItems
        let plan = current.compactMap { item -> PlanItem? in
            guard let exID = item.exercise?.id else { return nil }
            return PlanItem(id: item.id, exerciseID: exID, targetSets: item.targetSets,
                            repMin: item.repMin, repMax: item.repMax, restSeconds: item.restSeconds)
        }
        let next = plan.applying(edit)
        var remaining = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        for (index, p) in next.enumerated() {
            if let item = remaining.removeValue(forKey: p.id) {
                item.position = index
                item.targetSets = p.targetSets
                item.repMin = p.repMin
                item.repMax = p.repMax
                item.restSeconds = p.restSeconds
                if item.exercise?.id != p.exerciseID, let ex = exercise(p.exerciseID, context) {
                    item.exercise = ex
                    item.exerciseName = ex.name
                    item.machine = lastMachine(for: ex, excluding: session)
                    // The coach's target and the numbers you picked were for the old exercise.
                    item.clearTarget()
                    item.pickedSets = [:]
                }
            } else {
                let item = SessionItem(position: index, exercise: exercise(p.exerciseID, context),
                                       targetSets: p.targetSets, repMin: p.repMin, repMax: p.repMax,
                                       restSeconds: p.restSeconds, id: p.id)
                item.machine = lastMachine(for: item.exercise, excluding: session)
                context.insert(item)
                item.session = session
            }
        }
        // Items whose exercise was deleted (not in the plan) are left alone; only
        // items the edit actually removed are deleted.
        let planIDs = Set(plan.map(\.id))
        for leftover in remaining.values where planIDs.contains(leftover.id) {
            context.delete(leftover)
        }
        for (offset, orphan) in remaining.values.filter({ !planIDs.contains($0.id) }).enumerated() {
            orphan.position = next.count + offset
        }
    }

    private static func applyToTemplate(_ edit: PlanEdit, _ template: WorkoutTemplate, _ context: ModelContext) {
        let current = template.orderedItems
        let plan = current.compactMap { item -> PlanItem? in
            guard let exID = item.exercise?.id else { return nil }
            return PlanItem(id: item.id, exerciseID: exID, targetSets: item.targetSets,
                            repMin: item.repMin, repMax: item.repMax, restSeconds: item.restSeconds)
        }
        var next = plan.applying(edit)
        // A new item gets its own id in the template.
        if case let .add(added, _) = edit, let i = next.firstIndex(where: { $0.id == added.id }) {
            next[i].id = UUID()
        }
        var remaining = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        for (index, p) in next.enumerated() {
            if let item = remaining.removeValue(forKey: p.id) {
                item.position = index
                item.targetSets = p.targetSets
                item.repMin = p.repMin
                item.repMax = p.repMax
                item.restSeconds = p.restSeconds
                if item.exercise?.id != p.exerciseID {
                    item.exercise = exercise(p.exerciseID, context)
                    item.clearTarget()
                }
            } else {
                let item = TemplateItem(position: index, exercise: exercise(p.exerciseID, context),
                                        targetSets: p.targetSets, repMin: p.repMin, repMax: p.repMax,
                                        restSeconds: p.restSeconds, id: p.id)
                context.insert(item)
                item.template = template
            }
        }
        let planIDs = Set(plan.map(\.id))
        for leftover in remaining.values where planIDs.contains(leftover.id) {
            context.delete(leftover)
        }
        for (offset, orphan) in remaining.values.filter({ !planIDs.contains($0.id) }).enumerated() {
            orphan.position = next.count + offset
        }
    }
}
