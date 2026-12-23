import Foundation

/// How far along one exercise in a live workout is.
public struct PlanProgress: Equatable, Sendable {
    public var id: UUID
    /// Working sets logged so far.
    public var done: Int
    public var target: Int

    public init(id: UUID, done: Int, target: Int) {
        self.id = id
        self.done = done
        self.target = target
    }

    public var isFinished: Bool { done >= target }
}

public enum NextUp {
    /// The exercise to do after working on `current`; nil when every planned set is done.
    ///
    /// People don't always follow the plan's order, so this looks forward from where you are:
    /// 1. `current`, while it still has sets left
    /// 2. the next unfinished exercise further down
    /// 3. an exercise above that was skipped (nothing logged)
    /// 4. an exercise above that was cut short
    ///
    /// An exercise you moved on from is never offered ahead of one you haven't reached yet.
    public static func after(_ current: UUID?, in plan: [PlanProgress]) -> UUID? {
        guard let current, let index = plan.firstIndex(where: { $0.id == current }) else {
            return plan.first { !$0.isFinished }?.id
        }
        if !plan[index].isFinished { return current }
        if let later = plan[(index + 1)...].first(where: { !$0.isFinished }) { return later.id }
        let earlier = plan[..<index].filter { !$0.isFinished }
        return (earlier.first { $0.done == 0 } ?? earlier.first)?.id
    }
}
