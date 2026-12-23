import Foundation

/// The same exercise on different machines: 180 on one isn't 180 on another, so last time,
/// suggestions and records only ever compare sets from the same machine.
/// A machine is a name you typed; nil = you never named one.
public enum Machines {
    /// Trimmed, single-spaced; nil when nothing is left.
    public static func clean(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace)
        return words.isEmpty ? nil : words.joined(separator: " ")
    }

    /// Ignores case and extra spaces, so "hoist" and "Hoist " are one machine.
    public static func same(_ a: String?, _ b: String?) -> Bool { key(a) == key(b) }

    private static func key(_ name: String?) -> String { ExerciseName.key(name ?? "") }

    public static func sets(_ sets: [SetValue], on machine: String?) -> [SetValue] {
        sets.filter { same($0.machine, machine) }
    }

    /// Every machine in `sets`, most recently used first. Includes nil if some sets have no machine.
    public static func used(in sets: [SetValue]) -> [String?] {
        var seen = Set<String>()
        return sets.sorted { $0.completedAt > $1.completedAt }
            .filter { seen.insert(key($0.machine)).inserted }
            .map(\.machine)
    }

    /// Last time's set to show beside each of today's working sets, then beside the `planned` ones
    /// still to come on `machine`. The second set on a machine lines up with last time's second set
    /// there, whatever you did on another machine in between.
    public static func lastTimeRows(
        working: [SetValue],
        planned: Int,
        on machine: String?,
        lastTime: (String?) -> [SetValue]
    ) -> [SetValue?] {
        var done: [String: Int] = [:]
        var last: [String: [SetValue]] = [:]
        return (working.map(\.machine) + Array(repeating: machine, count: max(0, planned))).map { name in
            let k = key(name)
            let sets = last[k] ?? lastTime(name).filter { !$0.isWarmup }
            last[k] = sets
            let index = done[k, default: 0]
            done[k] = index + 1
            return index < sets.count ? sets[index] : nil
        }
    }

    /// Indexes in `today` of the best set yet on each machine.
    public static func recordIndexes(today: [SetValue], prior: [SetValue]) -> Set<Int> {
        Set(used(in: today).compactMap { machine in
            let indexes = today.indices.filter { same(today[$0].machine, machine) }
            return Strength.recordIndex(today: indexes.map { today[$0] }, prior: sets(prior, on: machine))
                .map { indexes[$0] }
        })
    }

    /// The numbers for the next working set on `machine`.
    /// - `today`: every set of the exercise in this workout, on any machine.
    /// - `lastTime`: last time on this machine.
    /// - `elsewhere`: earlier sets of the exercise on any machine. If there are some but none on
    ///   this machine, the coach's weight was meant for another machine and isn't suggested.
    public static func suggestion(
        on machine: String?,
        today: [SetValue],
        lastTime: [SetValue],
        elsewhere: [SetValue],
        targetRepMin: Int,
        target: CoachTarget?
    ) -> SetSuggestion {
        let other = (today + elsewhere)
            .filter { !$0.isWarmup && !same($0.machine, machine) }
            .max { $0.completedAt < $1.completedAt }
        var target = target
        if other != nil { target?.weight = nil }
        var suggestion = Prefill.suggestion(today: sets(today, on: machine), lastTime: lastTime,
                                            targetRepMin: targetRepMin, target: target)
        if suggestion.weight == nil { suggestion.startingWeight = other?.weight }
        return suggestion
    }
}
