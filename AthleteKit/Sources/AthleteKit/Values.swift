import Foundation

/// A logged set as plain data. The app's SwiftData `LoggedSet` maps to this.
/// Weight is always pounds. Weight 0 means bodyweight.
public struct SetValue: Codable, Hashable, Sendable {
    public var weight: Double
    public var reps: Int
    /// Reps in reserve, 0...RIR.max (RIR.max means "5+"). nil = not recorded.
    public var rir: Int?
    public var isWarmup: Bool
    public var completedAt: Date
    /// See `Machines`. nil = not named.
    public var machine: String?

    public init(weight: Double, reps: Int, rir: Int? = nil, isWarmup: Bool = false, completedAt: Date = Date(),
                machine: String? = nil) {
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.isWarmup = isWarmup
        self.completedAt = completedAt
        self.machine = machine
    }
}

/// One exercise's sets from one session, used to find "last time".
public struct PerformanceRecord: Equatable, Sendable {
    public var sessionID: UUID
    public var sessionStartedAt: Date
    public var sessionFinished: Bool
    public var sets: [SetValue]

    public init(sessionID: UUID, sessionStartedAt: Date, sessionFinished: Bool, sets: [SetValue]) {
        self.sessionID = sessionID
        self.sessionStartedAt = sessionStartedAt
        self.sessionFinished = sessionFinished
        self.sets = sets
    }

    public var workingSets: [SetValue] { sets.filter { !$0.isWarmup } }

    /// The same workout with only the sets from one machine.
    public func on(_ machine: String?) -> PerformanceRecord {
        var record = self
        record.sets = Machines.sets(sets, on: machine)
        return record
    }
}

public enum RIR {
    /// The dial runs 0...max; max is shown as "5+". Estimates above ~5 RIR are guesses.
    public static let max = 5
    public static let values = Array(0...max)

    public static func label(_ value: Int) -> String {
        value >= max ? "\(max)+" : "\(Swift.max(0, value))"
    }

    public static func clamp(_ value: Int) -> Int {
        Swift.min(max, Swift.max(0, value))
    }
}

public enum Limits {
    public static let sets = 1...10
    public static let reps = 1...100
    public static let restSeconds = 0...900
    public static let weight = 0.0...2000.0
}
