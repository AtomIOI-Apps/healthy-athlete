import Foundation

/// One exercise slot in a template or a live session.
/// `id` is the model's own id; edits target `exerciseID`, so the same edit can be
/// applied to a session and to its template (whose item ids differ).
public struct PlanItem: Equatable, Sendable {
    public var id: UUID
    public var exerciseID: UUID
    public var targetSets: Int
    public var repMin: Int
    public var repMax: Int
    public var restSeconds: Int

    public init(id: UUID = UUID(), exerciseID: UUID, targetSets: Int = 3, repMin: Int = 6, repMax: Int = 10, restSeconds: Int = 120) {
        self.id = id
        self.exerciseID = exerciseID
        self.targetSets = targetSets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
    }
}

/// Edits you can make mid-workout. Each one is applied to the session, and optionally
/// to the template too ("Just today" vs "Update template").
/// If an exercise appears twice in a plan, an edit targets its first occurrence.
public enum PlanEdit: Equatable, Sendable {
    case setTargetSets(exerciseID: UUID, sets: Int)
    case setRepRange(exerciseID: UUID, min: Int, max: Int)
    case setRest(exerciseID: UUID, seconds: Int)
    case swap(exerciseID: UUID, to: UUID)
    /// `after` = insert after this exercise; nil = append.
    case add(PlanItem, after: UUID?)
    case remove(exerciseID: UUID)
    case moveUp(exerciseID: UUID)
    case moveDown(exerciseID: UUID)
}

public enum EditScope: Sendable {
    case today
    case todayAndTemplate
}

extension Array where Element == PlanItem {
    public func applying(_ edit: PlanEdit) -> [PlanItem] {
        var items = self
        func index(_ id: UUID) -> Int? { items.firstIndex { $0.exerciseID == id } }

        switch edit {
        case let .setTargetSets(id, sets):
            if let i = index(id) { items[i].targetSets = Swift.min(Limits.sets.upperBound, Swift.max(Limits.sets.lowerBound, sets)) }
        case let .setRepRange(id, lo, hi):
            if let i = index(id) {
                let a = Swift.min(Limits.reps.upperBound, Swift.max(Limits.reps.lowerBound, lo))
                let b = Swift.min(Limits.reps.upperBound, Swift.max(Limits.reps.lowerBound, hi))
                items[i].repMin = Swift.min(a, b)
                items[i].repMax = Swift.max(a, b)
            }
        case let .setRest(id, seconds):
            if let i = index(id) { items[i].restSeconds = Swift.min(Limits.restSeconds.upperBound, Swift.max(0, seconds)) }
        case let .swap(id, to):
            // Swapping to an exercise already in the plan would create a duplicate; ignore.
            if let i = index(id), index(to) == nil { items[i].exerciseID = to }
        case let .add(item, after):
            guard index(item.exerciseID) == nil else { break }
            if let after, let i = index(after) {
                items.insert(item, at: i + 1)
            } else {
                items.append(item)
            }
        case let .remove(id):
            if let i = index(id) { items.remove(at: i) }
        case let .moveUp(id):
            if let i = index(id), i > 0 { items.swapAt(i, i - 1) }
        case let .moveDown(id):
            if let i = index(id), i < items.count - 1 { items.swapAt(i, i + 1) }
        }
        return items
    }
}
