import Foundation

/// How far a muscle has recovered. An estimate from sets and time, not a measurement.
public struct MuscleStatus: Equatable, Sendable {
    public enum Level: Equatable, Sendable { case worked, recovering, fresh }

    /// The last workout that trained it; nil when there's none in the last `Recovery.days` days.
    public var lastWorked: Date?
    /// Sets in that workout. Half ones come from exercises where it only helps.
    public var lastSets: Double = 0
    /// When it should be fresh again. In the past once it is.
    public var readyAt: Date?
    /// 1 = just trained hard, 0 = fresh.
    public var fatigue: Double = 0

    public init() {}

    public var level: Level { fatigue <= 0 ? .fresh : fatigue > 0.5 ? .worked : .recovering }
}

public enum Recovery {
    /// How far back to look.
    public static let days = 14

    public struct Workout: Equatable, Sendable {
        /// When its last set was done.
        public var date: Date
        /// Working sets by what they train.
        public var exercises: [(map: MuscleMap, sets: Int)]

        public init(date: Date, exercises: [(map: MuscleMap, sets: Int)]) {
            self.date = date
            self.exercises = exercises
        }

        public static func == (a: Workout, b: Workout) -> Bool {
            a.date == b.date && a.exercises.elementsEqual(b.exercises) { $0.map == $1.map && $0.sets == $1.sets }
        }

        public func sets(for muscle: Muscle) -> Double {
            exercises.reduce(0) { $0 + $1.map.share(of: muscle) * Double($1.sets) }
        }
    }

    private static let hour: TimeInterval = 3600
    private static let mostHours = 96.0

    /// Hours a muscle needs after this many sets: 3 sets take a day and a half, 6 two and a half, 10 or more four.
    static func hours(sets: Double) -> Double {
        sets > 0 ? min(mostHours, 12 + 8 * sets) : 0
    }

    /// Every muscle, trained or not.
    public static func status(after workouts: [Workout], now: Date) -> [Muscle: MuscleStatus] {
        let start = now.addingTimeInterval(-Double(days) * 24 * hour)
        let recent = workouts.filter { $0.date > start && $0.date <= now }.sorted { $0.date < $1.date }
        return Dictionary(uniqueKeysWithValues: Muscle.allCases.map { ($0, status(of: $0, after: recent, now: now)) })
    }

    private static func status(of muscle: Muscle, after workouts: [Workout], now: Date) -> MuscleStatus {
        var status = MuscleStatus()
        var needed = 0.0
        for workout in workouts {
            let sets = workout.sets(for: muscle)
            guard sets > 0 else { continue }
            // Training it again before it's fresh adds to what was left.
            let left = max(0, (status.readyAt ?? workout.date).timeIntervalSince(workout.date) / hour)
            needed = min(mostHours, left + hours(sets: sets))
            status.lastWorked = workout.date
            status.lastSets = sets
            status.readyAt = workout.date.addingTimeInterval(needed * hour)
        }
        if let readyAt = status.readyAt {
            // Against two days at least, so a muscle that only helped a little doesn't look trained hard.
            status.fatigue = min(1, max(0, readyAt.timeIntervalSince(now) / hour / max(needed, 48)))
        }
        return status
    }
}

extension Format {
    /// "4", or "4.5" when helping sets count half.
    public static func setCount(_ sets: Double) -> String {
        "\(weight(sets)) \(sets == 1 ? "set" : "sets")"
    }

    /// "Fresh", or about how long until it is: "Fresh in 14 hours", "Fresh in 2 days".
    public static func recovery(_ status: MuscleStatus, now: Date) -> String {
        guard status.level != .fresh, let readyAt = status.readyAt else { return "Fresh" }
        let hours = max(1, Int((readyAt.timeIntervalSince(now) / 3600).rounded(.up)))
        if hours < 24 { return "Fresh in \(hours) \(hours == 1 ? "hour" : "hours")" }
        let days = Int((Double(hours) / 24).rounded())
        return "Fresh in \(days) \(days == 1 ? "day" : "days")"
    }
}
