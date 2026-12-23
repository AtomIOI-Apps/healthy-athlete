import Foundation

/// What the set composer should show before you log the next set.
public struct SetSuggestion: Equatable, Sendable {
    /// nil = no history and no earlier set today; the user has to enter a weight.
    public var weight: Double?
    public var reps: Int
    public var rir: Int
    /// Last time's working set at the same position, shown as the number to beat.
    public var lastTimeSameSet: SetValue?
    /// Where the weight wheel starts when `weight` is nil: only a place to turn from, never a
    /// number to match, because it comes from another machine.
    public var startingWeight: Double?

    public init(weight: Double?, reps: Int, rir: Int, lastTimeSameSet: SetValue?) {
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.lastTimeSameSet = lastTimeSameSet
    }
}

public enum Prefill {
    public static let defaultRIR = 2

    /// Rules, for the next *working* set:
    /// - Weight: today's most recent working set, else last time's set at this position,
    ///   else last time's final working set, else nil.
    /// - Reps: last time's same-position reps when the weight matches (the number to beat),
    ///   else today's previous reps, else the template's bottom of range.
    /// - RIR: today's previous RIR, else last time's same set, else `defaultRIR`.
    /// - The coach's target fills in for an exercise you've never logged.
    public static func suggestion(
        today: [SetValue],
        lastTime: [SetValue],
        targetRepMin: Int,
        target: CoachTarget? = nil
    ) -> SetSuggestion {
        let todayWorking = today.filter { !$0.isWarmup }
        let lastWorking = lastTime.filter { !$0.isWarmup }
        let index = todayWorking.count
        let lastSame: SetValue? = index < lastWorking.count ? lastWorking[index] : nil
        let previous = todayWorking.last
        let firstEver = todayWorking.isEmpty && lastWorking.isEmpty ? target : nil

        let weight = previous?.weight ?? lastSame?.weight ?? lastWorking.last?.weight ?? firstEver?.weight

        let reps: Int
        if let lastSame, let weight, abs(lastSame.weight - weight) < 0.001 {
            reps = lastSame.reps
        } else if let previous {
            reps = previous.reps
        } else if let fallback = lastWorking.last, let weight, abs(fallback.weight - weight) < 0.001 {
            reps = fallback.reps
        } else {
            reps = firstEver?.reps ?? targetRepMin
        }

        let rir = previous?.rir ?? lastSame?.rir ?? firstEver?.rir ?? defaultRIR

        return SetSuggestion(
            weight: weight,
            reps: clamp(reps, Limits.reps),
            rir: RIR.clamp(rir),
            lastTimeSameSet: lastSame
        )
    }

    /// Step weight by the exercise's increment, never below 0, snapped to the increment
    /// so 183 + 5 becomes 185 rather than 188.
    public static func step(_ weight: Double, by increment: Double, up: Bool) -> Double {
        guard increment > 0 else { return weight }
        let snapped = (weight / increment).rounded() * increment
        let next: Double
        if abs(snapped - weight) > 0.001 {
            // Off-grid: move to the nearest grid value in the requested direction.
            next = up ? (weight / increment).rounded(.up) * increment
                      : (weight / increment).rounded(.down) * increment
        } else {
            next = snapped + (up ? increment : -increment)
        }
        return min(Limits.weight.upperBound, max(0, next))
    }

    static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }
}
