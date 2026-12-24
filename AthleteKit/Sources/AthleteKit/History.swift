import Foundation

public enum History {
    /// "Last time" for an exercise: the most recent *finished* session (other than the
    /// current one) with a working set on this machine. Sessions are ordered by start time,
    /// not calendar week, so a skipped week doesn't hide your last numbers.
    public static func lastPerformance(
        in records: [PerformanceRecord],
        excludingSession current: UUID?,
        machine: String? = nil
    ) -> PerformanceRecord? {
        records
            .filter { $0.sessionFinished && $0.sessionID != current }
            .map { $0.on(machine) }
            .filter { !$0.workingSets.isEmpty }
            .max { $0.sessionStartedAt < $1.sessionStartedAt }
    }
}
