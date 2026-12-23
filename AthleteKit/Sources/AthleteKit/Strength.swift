import Foundation

/// Estimated-strength math (Epley: 1RM ≈ weight × (1 + reps / 30)).
public enum Strength {
    /// Suggested reps never go past this; the formula stops meaning much up there.
    public static let maxSuggestedReps = 30

    /// Estimated one-rep max from the reps actually performed. nil for warm-ups and bodyweight sets.
    public static func oneRepMax(_ set: SetValue) -> Double? {
        guard !set.isWarmup, set.weight > 0, set.reps > 0 else { return nil }
        return set.weight * (1 + Double(set.reps) / 30)
    }

    /// Reps that make `weight` as hard as `reference` was, leaving the same reps in reserve.
    /// nil when either weight is bodyweight, since there's nothing to scale.
    public static func reps(at weight: Double, matching reference: SetValue) -> Int? {
        guard weight > 0, reference.weight > 0 else { return nil }
        let reserve = Double(reference.rir ?? 0)
        let toFailure = 30 * (reference.weight * (1 + (Double(reference.reps) + reserve) / 30) / weight - 1)
        let reps = (toFailure - reserve).rounded()
        return Int(min(Double(max(maxSuggestedReps, reference.reps)), max(1, reps)))
    }

    /// Index in `today` of the set that beats everything in `prior`; nil if none does.
    /// Without prior history nothing counts as a record, so a first session isn't all trophies.
    public static func recordIndex(today: [SetValue], prior: [SetValue]) -> Int? {
        guard let best = prior.compactMap(oneRepMax).max() else { return nil }
        var record: (index: Int, value: Double)?
        for (index, set) in today.enumerated() {
            guard let value = oneRepMax(set), value > max(best, record?.value ?? 0) + 0.001 else { continue }
            record = (index, value)
        }
        return record?.index
    }
}
