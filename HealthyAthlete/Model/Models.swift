import Foundation
import SwiftData
import AthleteKit

// CloudKit-ready shape (for future sync): every property has a default, every
// relationship is optional, no unique constraints. Weights are pounds.

@Model
final class Exercise {
    var id: UUID = UUID()
    var name: String = ""
    /// Always shown on the exercise ("elbows tucked").
    var pinnedCue: String = ""
    /// Shown once, in the next workout ("try 190").
    var nextTimeNote: String = ""
    var nextTimeNoteWrittenAt: Date?
    var defaultRestSeconds: Int = 120
    var weightIncrement: Double = 5
    /// Whether to work out plates for it; nil = go by the name. See `plateSetup`.
    var usesPlates: Bool?
    /// The bar or sled; nil = the usual one for the name.
    var barWeight: Double?
    /// 2 = both ends of a bar, 1 = one stack; nil = go by the name.
    var plateSides: Int?
    /// The 3D example you chose for it; nil = go by the name. See `example`.
    var formID: String?
    /// Your own pick of what it trains; nil = go by the name. See `muscles`.
    var musclesData: Data?
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \TemplateItem.exercise)
    var templateItems: [TemplateItem]? = []
    @Relationship(deleteRule: .nullify, inverse: \SessionItem.exercise)
    var sessionItems: [SessionItem]? = []

    init(name: String, defaultRestSeconds: Int = 120, weightIncrement: Double = 5) {
        self.id = UUID()
        self.name = name
        self.defaultRestSeconds = defaultRestSeconds
        self.weightIncrement = weightIncrement
        self.createdAt = Date()
    }
}

@Model
final class WorkoutTemplate {
    var id: UUID = UUID()
    var name: String = ""
    var position: Int = 0
    var createdAt: Date = Date()
    /// Non-empty = managed by the coach's published plan (stable plan key). Replaced on each plan update.
    var coachKey: String = ""

    @Relationship(deleteRule: .cascade, inverse: \TemplateItem.template)
    var items: [TemplateItem]? = []
    @Relationship(deleteRule: .nullify, inverse: \WorkoutSession.template)
    var sessions: [WorkoutSession]? = []

    init(name: String, position: Int = 0) {
        self.id = UUID()
        self.name = name
        self.position = position
        self.createdAt = Date()
    }

    var orderedItems: [TemplateItem] { (items ?? []).sorted { $0.position < $1.position } }
}

@Model
final class TemplateItem {
    var id: UUID = UUID()
    var position: Int = 0
    var targetSets: Int = 3
    var repMin: Int = 6
    var repMax: Int = 10
    var restSeconds: Int = 120
    // Coach's target for this exercise (from a published plan); nil/empty = none.
    var targetWeight: Double?
    var targetReps: Int?
    var targetRIR: Int?
    var targetNote: String = ""
    var exercise: Exercise?
    var template: WorkoutTemplate?

    init(position: Int, exercise: Exercise?, targetSets: Int = 3, repMin: Int = 6, repMax: Int = 10, restSeconds: Int = 120, id: UUID = UUID()) {
        self.id = id
        self.position = position
        self.exercise = exercise
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
    }
}

@Model
final class WorkoutSession {
    var id: UUID = UUID()
    var name: String = ""
    var startedAt: Date = Date()
    var endedAt: Date?
    var template: WorkoutTemplate?

    @Relationship(deleteRule: .cascade, inverse: \SessionItem.session)
    var items: [SessionItem]? = []

    init(name: String, template: WorkoutTemplate?) {
        self.id = UUID()
        self.name = name
        self.template = template
        self.startedAt = Date()
    }

    var orderedItems: [SessionItem] { (items ?? []).sorted { $0.position < $1.position } }
    var isActive: Bool { endedAt == nil }
    var plannedSetCount: Int { (items ?? []).reduce(0) { $0 + $1.targetSets } }
    /// Planned sets logged; extra sets beyond an exercise's target don't count twice.
    var plannedSetsDone: Int { (items ?? []).reduce(0) { $0 + min($1.workingSetCount, $1.targetSets) } }
    var allSets: [LoggedSet] { (items ?? []).flatMap { $0.sets ?? [] } }
    var lastSet: LoggedSet? { allSets.max { $0.completedAt < $1.completedAt } }
}

@Model
final class SessionItem {
    var id: UUID = UUID()
    var position: Int = 0
    /// Snapshot so history still reads correctly if the exercise is renamed or deleted.
    var exerciseName: String = ""
    var targetSets: Int = 3
    var repMin: Int = 6
    var repMax: Int = 10
    var restSeconds: Int = 120
    // Coach's target for this exercise (from a published plan); nil/empty = none.
    var targetWeight: Double?
    var targetReps: Int?
    var targetRIR: Int?
    var targetNote: String = ""
    /// The machine the next set goes on; nil = not named. Each logged set keeps its own.
    var machine: String?
    /// See `pickedSets`.
    var pickedSetsData: Data?
    var exercise: Exercise?
    var session: WorkoutSession?

    @Relationship(deleteRule: .cascade, inverse: \LoggedSet.item)
    var sets: [LoggedSet]? = []

    init(position: Int, exercise: Exercise?, targetSets: Int = 3, repMin: Int = 6, repMax: Int = 10, restSeconds: Int = 120, id: UUID = UUID()) {
        self.id = id
        self.position = position
        self.exercise = exercise
        self.exerciseName = exercise?.name ?? ""
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
    }

    var orderedSets: [LoggedSet] { (sets ?? []).sorted { $0.completedAt < $1.completedAt } }
    var workingSetCount: Int { (sets ?? []).filter { !$0.isWarmup }.count }
    /// Machines with sets in this workout, most recent first; nil = sets without one.
    var machinesUsed: [String?] { Machines.used(in: (sets ?? []).map(\.value)) }
    var isFinished: Bool { workingSetCount >= targetSets }
    var displayName: String { exercise?.name ?? (exerciseName.isEmpty ? "Deleted exercise" : exerciseName) }
}

@Model
final class LoggedSet {
    var id: UUID = UUID()
    var weight: Double = 0
    var reps: Int = 0
    var rir: Int?
    var isWarmup: Bool = false
    var completedAt: Date = Date()
    /// Rest after this set when you changed it on the timer (0 = skipped); nil = the exercise's rest.
    var restOverrideSeconds: Int?
    /// The machine it was done on; nil = not named.
    var machine: String?
    var item: SessionItem?

    init(weight: Double, reps: Int, rir: Int?, isWarmup: Bool, completedAt: Date = Date()) {
        self.id = UUID()
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.isWarmup = isWarmup
        self.completedAt = completedAt
    }

    /// For lists where sets are on different machines.
    var machineLabel: String { machine ?? "Machine not named" }

    /// How long to rest after this set.
    var restSeconds: Int { restOverrideSeconds ?? item?.restSeconds ?? 0 }

    var value: SetValue {
        SetValue(weight: weight, reps: reps, rir: rir, isWarmup: isWarmup, completedAt: completedAt,
                 machine: machine)
    }
}

extension Exercise {
    /// What it trains: your pick, else what the name says. Nil when neither tells.
    var muscles: MuscleMap? {
        get { musclesData.flatMap { try? JSONDecoder().decode(MuscleMap.self, from: $0) } ?? MuscleMap.guess(from: name) }
        set { musclesData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    /// How it's loaded with plates; nil when it isn't.
    var plateSetup: PlateSetup? {
        usesPlates ?? (PlateSetup.guess(from: name) != nil) ? plateDefaults : nil
    }

    /// The setup it has, or would have with plates turned on.
    var plateDefaults: PlateSetup {
        let guess = PlateSetup.guess(from: name) ?? PlateSetup()
        return PlateSetup(base: barWeight ?? guess.base, sides: plateSides ?? guess.sides)
    }
}

extension TemplateItem {
    var coachTargetText: String? {
        Format.coachTarget(weight: targetWeight, reps: targetReps, rir: targetRIR, note: targetNote)
    }

    func clearTarget() {
        targetWeight = nil; targetReps = nil; targetRIR = nil; targetNote = ""
    }
}

extension SessionItem {
    var repRangeText: String { repMin == repMax ? "\(repMin)" : "\(repMin)–\(repMax)" }
    var targetText: String { "\(targetSets) × \(repRangeText)" }

    /// Numbers you chose for sets before getting to them, by position among the working sets (0 = the first).
    var pickedSets: [Int: SetNumbers] {
        get { pickedSetsData.flatMap { try? JSONDecoder().decode([Int: SetNumbers].self, from: $0) } ?? [:] }
        set { pickedSetsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    /// "Set 2 of 3" for the set you're about to do.
    func nextSetLabel(isWarmup: Bool) -> String {
        if isWarmup { return "Warm-up set" }
        let next = workingSetCount + 1
        return next > targetSets ? "Extra set" : "Set \(next) of \(targetSets)"
    }

    var target: CoachTarget { CoachTarget(weight: targetWeight, reps: targetReps, rir: targetRIR) }

    var coachTargetText: String? {
        Format.coachTarget(weight: targetWeight, reps: targetReps, rir: targetRIR, note: targetNote)
    }

    func clearTarget() {
        targetWeight = nil; targetReps = nil; targetRIR = nil; targetNote = ""
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        Exercise.self, WorkoutTemplate.self, TemplateItem.self,
        WorkoutSession.self, SessionItem.self, LoggedSet.self,
    ]
}
