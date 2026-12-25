import Foundation
import SwiftData
import AthleteKit

/// Sample data for `-demo` launches (UI tests / CI screenshots). Never touches the real store.
@MainActor
enum DemoData {
    /// `-demoWeekday 4` makes a `-demo` launch act as if it's Wednesday (1 = Sunday).
    static let weekday: Int? = {
        guard ProcessInfo.processInfo.arguments.contains("-demo") else { return nil }
        let day = UserDefaults.standard.integer(forKey: "demoWeekday")
        return (1...7).contains(day) ? day : nil
    }()

    static func seed(_ context: ModelContext) {
        let bench = Exercise(name: "Bench Press", defaultRestSeconds: 180)
        bench.pinnedCue = "Shoulder blades pinned, feet planted"
        bench.nextTimeNote = "Try 190 for the first set"
        bench.nextTimeNoteWrittenAt = Date().addingTimeInterval(-3 * 86_400)
        let row = Exercise(name: "Chest-Supported Row", defaultRestSeconds: 120)
        let incline = Exercise(name: "Incline DB Press", defaultRestSeconds: 120)
        let lateral = Exercise(name: "Lateral Raise", defaultRestSeconds: 90, weightIncrement: 2.5)
        let squat = Exercise(name: "Back Squat", defaultRestSeconds: 180)
        let rdl = Exercise(name: "Romanian Deadlift", defaultRestSeconds: 150)
        [bench, row, incline, lateral, squat, rdl].forEach { context.insert($0) }

        let upper = WorkoutTemplate(name: "Upper A", position: 0)
        let lower = WorkoutTemplate(name: "Lower A", position: 1)
        context.insert(upper)
        context.insert(lower)
        let upperPlan: [(Exercise, Int, Int, Int, Int)] = [
            (bench, 3, 6, 10, 180), (row, 3, 8, 12, 120), (incline, 3, 8, 12, 120), (lateral, 3, 12, 20, 90),
        ]
        for (i, p) in upperPlan.enumerated() {
            let item = TemplateItem(position: i, exercise: p.0, targetSets: p.1, repMin: p.2, repMax: p.3, restSeconds: p.4)
            context.insert(item)
            item.template = upper
        }
        for (i, ex) in [squat, rdl].enumerated() {
            let item = TemplateItem(position: i, exercise: ex, restSeconds: ex.defaultRestSeconds)
            context.insert(item)
            item.template = lower
        }

        // A coach-published plan (what CoachPlanApply produces).
        try? CoachPlanApply.apply(CoachPlan(note: "Week of Dec 21", templates: [
            CoachTemplate(key: "mon-full-upper", name: "Mon · Full Upper", items: [
                CoachPlanItem(exercise: "Bench Press", sets: 3, repMin: 6, repMax: 10, restSeconds: 180,
                              target: CoachTarget(weight: 190, reps: 8, rir: 1, note: "Top set. Then 180-185 x 7-8 @1-2. Rack at first form break")),
                CoachPlanItem(exercise: "chest-supported row", sets: 3, repMin: 8, repMax: 12, restSeconds: 120,
                              target: CoachTarget(weight: 145, reps: 10, rir: 2, note: "pause at the top")),
            ]),
            CoachTemplate(key: "wed-leg-pull", name: "Wed · Leg Pull", items: [
                CoachPlanItem(exercise: "Trap Bar Deadlift", sets: 2, repMin: 5, repMax: 8, restSeconds: 180,
                              target: CoachTarget(weight: 325, reps: 7, rir: 2)),
                CoachPlanItem(exercise: "Leg Curl", sets: 2, repMin: 10, repMax: 12, restSeconds: 90),
            ]),
        ]), in: context)

        // Two finished Upper A sessions, a week apart.
        for daysAgo in [-10.0, -3.0] {
            let start = Date().addingTimeInterval(daysAgo * 86_400)
            let s = WorkoutSession(name: "Upper A", template: upper)
            s.startedAt = start
            s.endedAt = start.addingTimeInterval(55 * 60)
            context.insert(s)
            let benchWeight: Double = daysAgo < -5 ? 180 : 185
            let plans: [(Exercise, [(Double, Int, Int)])] = [
                (bench, [(benchWeight, 9, 2), (benchWeight, 8, 1), (benchWeight, daysAgo < -5 ? 7 : 8, 1)]),
                // The first session's row was on another machine.
                (row, daysAgo < -5 ? [(110, 12, 2), (110, 11, 1), (110, 10, 1)] : [(140, 12, 2), (140, 11, 2), (140, 10, 1)]),
                (incline, [(60, 11, 2), (60, 10, 2), (60, 9, 1)]),
                (lateral, [(20, 15, 2), (20, 14, 1), (20, 13, 1)]),
            ]
            for (i, plan) in plans.enumerated() {
                let item = SessionItem(position: i, exercise: plan.0, restSeconds: plan.0.defaultRestSeconds)
                context.insert(item)
                item.session = s
                if plan.0 === row { item.machine = daysAgo < -5 ? "Hoist" : "Hammer Strength" }
                for (j, set) in plan.1.enumerated() {
                    let logged = LoggedSet(weight: set.0, reps: set.1, rir: set.2, isWarmup: false,
                                           completedAt: start.addingTimeInterval(Double(i * 12 + j * 3) * 60))
                    logged.machine = item.machine
                    context.insert(logged)
                    logged.item = item
                }
            }
        }

        // An active session with one warm-up and one working set logged 95 s ago.
        let active = WorkoutActions.start(template: upper, in: context)
        active.startedAt = Date().addingTimeInterval(-9 * 60)
        if let first = active.orderedItems.first {
            first.targetWeight = 190; first.targetReps = 8; first.targetRIR = 1
            first.targetNote = "Top set. Then 180-185 x 7-8 @1-2. Rack at first form break"
            let warm = LoggedSet(weight: 95, reps: 10, rir: nil, isWarmup: true, completedAt: Date().addingTimeInterval(-6 * 60))
            let work = LoggedSet(weight: 185, reps: 10, rir: 1, isWarmup: false, completedAt: Date().addingTimeInterval(-95))
            context.insert(warm); warm.item = first
            context.insert(work); work.item = first
        }
        if ProcessInfo.processInfo.arguments.contains("-demo-recap") {
            seedRecap(active, lifts: [bench, row, incline, lateral], in: context)
        }
        if ProcessInfo.processInfo.arguments.contains("-demo-muscles") {
            seedLegDay([squat, rdl, Exercise(name: "Sled Drag")], in: context)
        }
        try? context.save()
    }

    /// `-demo-muscles`: legs yesterday, so some muscles are halfway, and an exercise the app doesn't know.
    private static func seedLegDay(_ lifts: [Exercise], in context: ModelContext) {
        let start = Date().addingTimeInterval(-30 * 3600)
        let session = WorkoutSession(name: "Lower A", template: nil)
        session.startedAt = start
        session.endedAt = start.addingTimeInterval(50 * 60)
        context.insert(session)
        for (i, lift) in lifts.enumerated() {
            if lift.modelContext == nil { context.insert(lift) }
            let item = SessionItem(position: i, exercise: lift)
            context.insert(item)
            item.session = session
            for j in 0..<3 {
                let logged = LoggedSet(weight: 225, reps: 8, rir: 2, isWarmup: false,
                                       completedAt: start.addingTimeInterval(Double(i * 12 + j * 3) * 60))
                context.insert(logged)
                logged.item = item
            }
        }
    }

    /// `-demo-recap`: six more weeks of history and a workout that's ready to finish.
    private static func seedRecap(_ active: WorkoutSession, lifts: [Exercise], in context: ModelContext) {
        func log(_ sets: [(Double, Int)], on item: SessionItem, from start: Date) {
            for (i, set) in sets.enumerated() {
                let logged = LoggedSet(weight: set.0, reps: set.1, rir: 1, isWarmup: false,
                                       completedAt: start.addingTimeInterval(Double(i) * 150))
                context.insert(logged)
                logged.item = item
                logged.machine = item.machine
            }
        }
        let weeks: [[(Double, Int)]] = [
            [(165, 8), (130, 10), (50, 10), (17.5, 14)],
            [(165, 10), (130, 11), (50, 12), (17.5, 15)],
            [(170, 9), (135, 10), (55, 9), (17.5, 17)],
            [(175, 8), (135, 11), (55, 10), (20, 13)],
            [(175, 9), (135, 12), (55, 12), (20, 14)],
            [(180, 8), (140, 11), (60, 10), (20, 14)],
        ]
        for (week, sets) in weeks.enumerated() {
            let start = Date().addingTimeInterval(-Double(17 + 7 * (weeks.count - 1 - week)) * 86_400)
            let session = WorkoutSession(name: "Upper A", template: active.template)
            session.startedAt = start
            session.endedAt = start.addingTimeInterval(55 * 60)
            context.insert(session)
            for (i, lift) in lifts.enumerated() {
                let item = SessionItem(position: i, exercise: lift)
                item.machine = active.orderedItems[i].machine
                context.insert(item)
                item.session = session
                log([sets[i], (sets[i].0, sets[i].1 - 1)], on: item, from: start.addingTimeInterval(Double(i) * 720))
            }
        }
        // Bench: heavier and best. Row: a little down. Incline: heavier for fewer reps. Raise: level.
        active.startedAt = Date().addingTimeInterval(-52 * 60)
        let today: [[(Double, Int)]] = [[(190, 9)], [(140, 11), (140, 10)], [(65, 7), (60, 9)], [(20, 15), (20, 13)]]
        for (item, sets) in zip(active.orderedItems, today) {
            log(sets, on: item, from: Date().addingTimeInterval(Double(item.position - 5) * 480))
        }
    }
}
