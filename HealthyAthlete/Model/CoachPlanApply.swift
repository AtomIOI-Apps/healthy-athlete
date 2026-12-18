import Foundation
import SwiftData
import AthleteKit

/// Mirrors a coach's published plan into "From Coach" templates (`coachKey` set).
/// The coach's version wins: each new plan rewrites those templates completely. The
/// user's own templates are never touched. Sessions keep their history, because they
/// copy their items at start and only point to the template (nullify on delete).
@MainActor
enum CoachPlanApply {
    static func apply(_ plan: CoachPlan, in context: ModelContext) {
        let templates = (try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
        var coachTemplates: [String: WorkoutTemplate] = [:]
        for t in templates where !t.coachKey.isEmpty {
            if coachTemplates[t.coachKey] == nil {
                coachTemplates[t.coachKey] = t
            } else {
                context.delete(t)  // stray duplicate
            }
        }

        // Exercises are matched by name so "last time" history stays connected.
        var exercises: [String: Exercise] = [:]
        for e in (try? context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [] {
            let key = ExerciseName.key(e.name)
            if exercises[key] == nil { exercises[key] = e }
        }

        for (index, t) in plan.templates.enumerated() {
            let template: WorkoutTemplate
            if let existing = coachTemplates.removeValue(forKey: t.key) {
                template = existing
            } else {
                template = WorkoutTemplate(name: t.name, position: index)
                template.coachKey = t.key
                context.insert(template)
            }
            template.name = t.name
            template.position = index

            for old in template.items ?? [] { context.delete(old) }
            template.items = []
            for (position, p) in t.items.enumerated() {
                let key = ExerciseName.key(p.exercise)
                let exercise: Exercise
                if let found = exercises[key] {
                    exercise = found
                } else {
                    exercise = Exercise(name: p.exercise, defaultRestSeconds: p.restSeconds)
                    context.insert(exercise)
                    exercises[key] = exercise
                }
                let item = TemplateItem(position: position, exercise: exercise, targetSets: p.sets,
                                        repMin: p.repMin, repMax: p.repMax, restSeconds: p.restSeconds)
                item.targetWeight = p.target?.weight
                item.targetReps = p.target?.reps
                item.targetRIR = p.target?.rir
                item.targetNote = p.target?.note ?? ""
                context.insert(item)
                item.template = template
            }
        }

        // Dropped from the plan: remove the template (logged sessions keep their data).
        for leftover in coachTemplates.values { context.delete(leftover) }
        try? context.save()
    }

    /// Coach plan gone (disconnect): turn Coach templates into ordinary ones so nothing is lost.
    static func detach(in context: ModelContext) {
        let templates = (try? context.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
        for t in templates where !t.coachKey.isEmpty { t.coachKey = "" }
        try? context.save()
    }
}
