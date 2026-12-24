import Foundation

/// Weight, reps and reps in reserve for a set you haven't done yet.
public struct SetNumbers: Codable, Hashable, Sendable {
    public let weight: Double
    public let reps: Int
    public let rir: Int

    public init(weight: Double, reps: Int, rir: Int) {
        self.weight = min(Limits.weight.upperBound, max(Limits.weight.lowerBound, weight))
        self.reps = Prefill.clamp(reps, Limits.reps)
        self.rir = RIR.clamp(rir)
    }

    public init(_ suggestion: SetSuggestion) {
        self.init(weight: suggestion.weight ?? suggestion.startingWeight ?? 0, reps: suggestion.reps, rir: suggestion.rir)
    }

    /// As a starting point for the wheels.
    public var suggestion: SetSuggestion {
        SetSuggestion(weight: weight, reps: reps, rir: rir, lastTimeSameSet: nil)
    }
}

public enum UpcomingSets {
    /// The numbers for every planned set that isn't logged yet, the next one first.
    ///
    /// Numbers you picked stay as they are. The others are suggested as if the sets before them
    /// went to plan, so a heavier set 2 also makes set 3 heavier until you pick set 3 yourself.
    /// - `machine`: the one these sets go on. See `Machines`.
    /// - `picked`: by position among the working sets, 0 = the first.
    /// - `current`: what's on the wheels for the next set; nil when they're for something else.
    public static func numbers(
        today: [SetValue],
        targetSets: Int,
        machine: String? = nil,
        picked: [Int: SetNumbers],
        current: SetNumbers?,
        suggest: ([SetValue]) -> SetSuggestion
    ) -> [SetNumbers] {
        let next = today.filter { !$0.isWarmup }.count
        guard next < targetSets else { return [] }
        var sets = today
        return (next..<targetSets).map { index in
            let numbers = (index == next ? current : nil) ?? picked[index] ?? SetNumbers(suggest(sets))
            sets.append(SetValue(weight: numbers.weight, reps: numbers.reps, rir: numbers.rir, machine: machine))
            return numbers
        }
    }
}
