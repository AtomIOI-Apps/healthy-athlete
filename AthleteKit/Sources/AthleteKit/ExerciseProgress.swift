import Foundation

/// One exercise in the workout recap: how today compares with the workouts before it.
/// It compares whatever sets it's given, so to split by machine, pass one machine's sets.
public struct ExerciseProgress: Equatable, Sendable {
    public enum Metric: Equatable, Sendable {
        /// Best estimated one-rep max of the workout, in pounds.
        case estimatedMax
        /// Most reps in one set, when today was all bodyweight.
        case reps
    }

    /// One workout on the graph.
    public struct Point: Equatable, Sendable, Identifiable {
        public var id: UUID
        public var date: Date
        public var value: Double
    }

    public struct Record: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case bestSet, heaviest, heaviestAndBest, mostReps }
        public var kind: Kind
        public var set: SetValue
        /// The set it beat.
        public var previous: SetValue

        /// "Best set yet, was 185 × 8"
        public var detail: String {
            switch kind {
            case .bestSet: "Best set yet, was \(Format.plainSet(previous))"
            case .heaviest: "Heaviest yet, was \(Format.weight(previous.weight)) lb"
            case .heaviestAndBest: "Heaviest and best set yet, was \(Format.plainSet(previous))"
            case .mostReps: "Most reps yet, was \(previous.reps)"
            }
        }
    }

    public var metric: Metric
    /// Oldest first; the last one is today.
    public var points: [Point]
    /// Today's set behind the last point.
    public var best: SetValue
    public var records: [Record]

    /// How many workouts a graph shows.
    public static let graphLength = 12

    /// nil when today has no working set. `others` can be every workout with this exercise:
    /// unfinished ones and ones from after `today` are left out, so an old workout's recap keeps its records.
    public init?(today: PerformanceRecord, others: [PerformanceRecord]) {
        let working = today.workingSets.filter { $0.reps > 0 }
        let metric: Metric = working.contains { $0.weight > 0 } ? .estimatedMax : .reps
        guard let best = Self.best(working, metric) else { return nil }
        self.metric = metric
        self.best = best

        let earlier = others
            .filter { $0.sessionFinished && $0.sessionID != today.sessionID && $0.sessionStartedAt < today.sessionStartedAt }
            .sorted { $0.sessionStartedAt < $1.sessionStartedAt }
        let all: [Point] = (earlier + [today]).compactMap { record in
            guard let top = Self.best(record.workingSets, metric),
                  let value = Self.value(top, metric) else { return nil }
            return Point(id: record.sessionID, date: record.sessionStartedAt, value: value)
        }
        points = Array(all.suffix(Self.graphLength))
        records = Self.records(today: working, best: best, prior: earlier.flatMap(\.workingSets), metric)
    }

    /// Compared with the workout before; nil the first time.
    public var change: Double? {
        points.count < 2 ? nil : points[points.count - 1].value - points[points.count - 2].value
    }

    /// "Up 6.2 lb since last time"; nil the first time.
    public var changeText: String? {
        guard let change else { return nil }
        let size = (abs(change) * 10).rounded() / 10
        guard size > 0 else { return "Same as last time" }
        let unit = metric == .estimatedMax ? "lb" : size == 1 ? "rep" : "reps"
        return "\(change > 0 ? "Up" : "Down") \(Format.weight(size)) \(unit) since last time"
    }

    private static func value(_ set: SetValue, _ metric: Metric) -> Double? {
        switch metric {
        case .estimatedMax: Strength.oneRepMax(set)
        case .reps: set.weight <= 0 && set.reps > 0 ? Double(set.reps) : nil
        }
    }

    /// The first of equal sets.
    private static func best(_ sets: [SetValue], _ metric: Metric) -> SetValue? {
        var best: (set: SetValue, value: Double)?
        for set in sets {
            if let new = Self.value(set, metric), new > (best?.value ?? 0) { best = (set, new) }
        }
        return best?.set
    }

    /// Like `Strength.recordIndex`, nothing is a record without earlier sets to beat.
    private static func records(today: [SetValue], best: SetValue, prior: [SetValue], _ metric: Metric) -> [Record] {
        guard let priorBest = Self.best(prior, metric),
              let old = Self.value(priorBest, metric), let new = Self.value(best, metric) else { return [] }
        let isBest = new > old + 0.001
        guard metric == .estimatedMax else {
            return isBest ? [Record(kind: .mostReps, set: best, previous: priorBest)] : []
        }
        // Of equally heavy sets, the one with the most reps.
        func heaviest(_ sets: [SetValue]) -> SetValue? {
            sets.filter { $0.reps > 0 }.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }
        }
        var records: [Record] = []
        if isBest { records.append(Record(kind: .bestSet, set: best, previous: priorBest)) }
        if let top = heaviest(today), let priorTop = heaviest(prior), top.weight > priorTop.weight + 0.001 {
            if isBest, top.weight == best.weight, top.reps == best.reps {
                records[0].kind = .heaviestAndBest
            } else {
                records.append(Record(kind: .heaviest, set: top, previous: priorTop))
            }
        }
        return records
    }
}
