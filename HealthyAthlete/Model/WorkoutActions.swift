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
        context.insert(set)
        set.item = item
        try? context.save()
        RestNotifications.schedule(after: item.restSeconds, exerciseName: item.displayName)
        return set
    }

    static func delete(_ set: LoggedSet, in context: ModelContext) {
        context.delete(set)
        try? context.save()
    }

    // MARK: History

    /// Last finished session's sets for this exercise, excluding the current session.
    static func lastPerformance(of exercise: Exercise?, excluding session: WorkoutSession?) -> SessionItem? {
        guard let exercise else { return nil }
        let candidates = (exercise.sessionItems ?? []).filter { $0.session != nil }
        let records = candidates.map { item in
            PerformanceRecord(sessionID: item.session!.id,
                              sessionStartedAt: item.session!.startedAt,
                              sessionFinished: item.session!.endedAt != nil,
                              sets: item.orderedSets.map(\.value))
        }
        guard let best = History.lastPerformance(in: records, excludingSession: session?.id) else { return nil }
        return candidates.first { $0.session?.id == best.sessionID }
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
                    item.clearTarget()  // the coach's target was for the old exercise
                }
            } else {
                let item = SessionItem(position: index, exercise: exercise(p.exerciseID, context),
                                       targetSets: p.targetSets, repMin: p.repMin, repMax: p.repMax,
                                       restSeconds: p.restSeconds, id: p.id)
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
