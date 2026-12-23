import Foundation

public struct RestState: Equatable, Sendable {
    public var lastSetAt: Date
    /// Time since the last logged set.
    public var elapsed: TimeInterval
    /// Rest target for the exercise of the last set; nil or 0 = no timer.
    public var target: TimeInterval?

    /// Seconds left (negative once you've rested past the target). nil without a target.
    public var remaining: TimeInterval? { target.map { $0 - elapsed } }
    public var isDone: Bool { (remaining ?? 0) <= 0 }
    /// 0...1 progress through the rest period; 1 without a target.
    public var progress: Double {
        guard let target, target > 0 else { return 1 }
        return min(1, max(0, elapsed / target))
    }
}

public enum Rest {
    /// Rest auto-starts at the last logged set. Returns nil before the first set.
    public static func state(lastSetAt: Date?, targetSeconds: Int?, now: Date) -> RestState? {
        guard let lastSetAt else { return nil }
        let target = targetSeconds.flatMap { $0 > 0 ? TimeInterval($0) : nil }
        return RestState(lastSetAt: lastSetAt, elapsed: max(0, now.timeIntervalSince(lastSetAt)), target: target)
    }

    /// New rest target after tapping +15 / −15. Once the rest is over, adding time counts from
    /// now, so +15 always means 15 more seconds of rest.
    public static func adjustedTarget(_ target: Int, elapsed: TimeInterval, by delta: Int) -> Int {
        let base = delta > 0 ? max(target, Int(elapsed.rounded(.up))) : target
        return max(0, base + delta)
    }
}
