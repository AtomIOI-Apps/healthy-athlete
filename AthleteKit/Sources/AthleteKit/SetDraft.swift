import Foundation

/// The next set's numbers before you log it: what's on the wheels and in the Live Activity.
public struct SetDraft: Codable, Hashable, Sendable {
    /// The exercise these numbers are for; nil before the first prefill.
    public private(set) var itemID: UUID?
    /// How many sets that exercise had when the numbers were filled in.
    public private(set) var loggedSets = 0
    public private(set) var weight: Double = 0
    public private(set) var reps: Int = 8
    public private(set) var rir: Int = Prefill.defaultRIR
    public var isWarmup = false
    /// What the reps suggestion scales from when you change the weight.
    private var reference: SetValue?
    /// Once you pick the reps yourself, changing the weight leaves them alone.
    private var pickedReps = false

    public init() {}

    public init(itemID: UUID, loggedSets: Int, suggestion: SetSuggestion) {
        self.itemID = itemID
        self.loggedSets = loggedSets
        weight = suggestion.weight ?? suggestion.startingWeight ?? 0
        reps = suggestion.reps
        rir = suggestion.rir
        reference = suggestion.weight.map { SetValue(weight: $0, reps: suggestion.reps, rir: suggestion.rir) }
    }

    public var numbers: SetNumbers { SetNumbers(weight: weight, reps: reps, rir: rir) }

    /// Fills in the numbers for the next set. Does nothing while they're still for the same set,
    /// so what you picked stays, whichever screen asks.
    public mutating func follow(itemID: UUID, loggedSets: Int, suggestion: () -> SetSuggestion) {
        guard itemID != self.itemID || loggedSets != self.loggedSets else { return }
        if isWarmup, itemID == self.itemID {
            // After a warm-up, keep the values and stay in warm-up mode (you're ramping up).
            self.loggedSets = loggedSets
        } else {
            self = SetDraft(itemID: itemID, loggedSets: loggedSets, suggestion: suggestion())
        }
    }

    public mutating func setWeight(_ new: Double) {
        weight = min(Limits.weight.upperBound, max(Limits.weight.lowerBound, new))
        if !pickedReps, let reference, let suggested = Strength.reps(at: weight, matching: reference) {
            reps = suggested
        }
    }

    public mutating func setReps(_ new: Int) {
        reps = Prefill.clamp(new, Limits.reps)
        pickedReps = true
    }

    public mutating func setRIR(_ new: Int) {
        rir = RIR.clamp(new)
    }

    /// One tap for reps in reserve: 2, 1, 0, then back to 5+.
    public mutating func cycleRIR() {
        rir = rir == 0 ? RIR.max : rir - 1
    }

    public mutating func stepWeight(by increment: Double, up: Bool) {
        setWeight(Prefill.step(weight, by: increment, up: up))
    }

    public mutating func stepReps(up: Bool) {
        setReps(reps + (up ? 1 : -1))
    }

    /// Takes over a target's numbers as a working set; what the target leaves out stays.
    public mutating func use(_ target: CoachTarget) {
        weight = target.weight ?? weight
        reps = target.reps.map { Prefill.clamp($0, Limits.reps) } ?? reps
        rir = target.rir.map(RIR.clamp) ?? rir
        isWarmup = false
        pickedReps = false
        reference = SetValue(weight: weight, reps: reps, rir: rir)
    }
}
