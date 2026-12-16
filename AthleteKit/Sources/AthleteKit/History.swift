import Foundation

public enum History {
    /// "Last time" for an exercise: the most recent *finished* session (other than the
    /// current one) where at least one set was logged. Sessions are ordered by start time,
    /// not calendar week, so a skipped week doesn't hide your last numbers.
    public static func lastPerformance(
        in records: [PerformanceRecord],
        excludingSession current: UUID?
    ) -> PerformanceRecord? {
        records
            .filter { $0.sessionFinished && $0.sessionID != current && !$0.sets.isEmpty }
            .max { $0.sessionStartedAt < $1.sessionStartedAt }
    }
}
