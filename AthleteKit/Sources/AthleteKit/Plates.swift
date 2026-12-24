import Foundation

/// How an exercise is loaded with plates. Exercises without one (dumbbells, cables) have no setup.
public struct PlateSetup: Equatable, Sendable {
    /// What the bar or sled counts for in the logged weight; 0 when you log only the plates.
    public var base: Double
    /// 2 = the same plates on both ends, 1 = a single stack (T-bar, landmine).
    public var sides: Int

    public init(base: Double = 45, sides: Int = 2) {
        self.base = max(0, base)
        self.sides = max(1, sides)
    }

    /// The usual setup for an exercise with this name; nil when it probably doesn't use plates.
    public static func guess(from name: String) -> PlateSetup? {
        let words = name.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            // "deadlifts" and "deadlift" are the same; "press" isn't a plural.
            .map { $0.count > 3 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : String($0) }
        let text = " " + words.joined(separator: " ") + " "
        func has(_ phrases: [String]) -> Bool { phrases.contains { text.contains(" \($0) ") } }

        if has(["db", "dbs", "dumbbell", "kb", "kettlebell", "cable", "band", "banded", "bodyweight", "bw"]) { return nil }
        if has(["t bar", "tbar", "landmine"]) { return PlateSetup(base: 0, sides: 1) }
        if has(["plate loaded", "hammer strength", "iso lateral", "hack squat", "pendulum squat"]) { return PlateSetup(base: 0) }
        if has(["leg press"]), !has(["seated", "single"]) { return PlateSetup(base: 0) }
        // A Smith bar's weight is different on every machine, so that one is yours to turn on.
        if has(["machine", "smith", "goblet", "split", "bulgarian", "belt", "single", "one", "pistol", "jump", "air", "sissy"]) { return nil }
        if has(["ez", "ez bar", "skull crusher", "skullcrusher"]) { return PlateSetup(base: 25) }
        if has(["barbell", "bb", "trap bar", "hex bar", "squat", "deadlift", "rdl", "bench press", "floor press",
                "overhead press", "ohp", "military press", "push press", "hip thrust", "good morning", "rack pull",
                "clean", "snatch", "bent over row", "pendlay"]) || text.hasSuffix(" bench ") {
            return PlateSetup()
        }
        return nil
    }
}

/// Plates on a bar.
public struct PlateLoad: Equatable, Sendable {
    /// The total, bar included.
    public let weight: Double
    /// One side's plates, heaviest (innermost) first.
    public let perSide: [Double]

    /// "2 × 45 + 10"
    public var text: String { join(times: " × ", plus: " + ") }
    /// "2×45+10", where there's little room.
    public var shortText: String { join(times: "×", plus: "+") }

    private func join(times: String, plus: String) -> String {
        var groups: [(plate: Double, count: Int)] = []
        for plate in perSide {
            if groups.last?.plate == plate { groups[groups.count - 1].count += 1 } else { groups.append((plate, 1)) }
        }
        return groups.map { ($0.count > 1 ? "\($0.count)\(times)" : "") + Format.weight($0.plate) }.joined(separator: plus)
    }
}

/// The plates for a weight, or the closest weights when it can't be made.
public struct PlateMatch: Equatable, Sendable {
    public let target: Double
    public let setup: PlateSetup
    /// The heaviest load at or under the target; nil when the bar alone weighs more.
    public let below: PlateLoad?
    /// The lightest load over the target; nil on an exact match.
    public let above: PlateLoad?

    public var isExact: Bool { below.map { abs($0.weight - target) < 0.001 } ?? false }

    /// The exact load, else the closest one (the lighter on a tie).
    public var nearest: PlateLoad? {
        guard let below else { return above }
        guard let above else { return below }
        return above.weight - target < target - below.weight ? above : below
    }

    /// One line for the workout screen: "45 + 25 each side".
    public var text: String {
        guard below != nil else { return "Lighter than the \(Format.weight(setup.base)) lb bar" }
        guard let nearest else { return "" }
        if isExact, nearest.perSide.isEmpty { return setup.base > 0 ? "Just the bar" : "No plates" }
        let plates = nearest.perSide.isEmpty ? (setup.base > 0 ? "just the bar" : "no plates") : nearest.text
        if !isExact { return "Closest is \(Format.weight(nearest.weight)): \(plates)" }
        return setup.sides == 1 ? plates : "\(plates) each side"
    }
}

public enum Plates {
    /// Every plate size you can choose from, in pounds.
    public static let sizes: [Double] = [55, 45, 35, 25, 10, 5, 2.5, 1.25]
    /// What most gyms have.
    public static let standard: [Double] = [45, 35, 25, 10, 5, 2.5]

    /// The fewest plates that make `weight`, assuming plenty of each size.
    public static func match(_ weight: Double, setup: PlateSetup, available: [Double] = standard) -> PlateMatch {
        // Every size is a multiple of the smallest one, so whole numbers of it cover all loads.
        let unit = 1.25
        let plates = Set(available).intersection(sizes).sorted(by: >).map { Int($0 / unit) }
        let sides = Double(setup.sides)
        let wanted = (weight - setup.base) / sides / unit
        guard wanted > -0.001 else {
            return PlateMatch(target: weight, setup: setup, below: nil, above: PlateLoad(weight: setup.base, perSide: []))
        }
        let whole = Int((wanted + 0.001).rounded(.down))
        let limit = whole + (plates.first ?? 0)

        // fewest[n]: how few plates weigh n units; last[n]: the heaviest plate that gets there.
        var fewest = [Int?](repeating: nil, count: limit + 1)
        var last = [Int](repeating: 0, count: limit + 1)
        fewest[0] = 0
        for n in stride(from: 1, through: limit, by: 1) {
            for plate in plates where plate <= n {
                if let count = fewest[n - plate], count + 1 < fewest[n] ?? .max {
                    fewest[n] = count + 1
                    last[n] = plate
                }
            }
        }

        func load(_ units: Int) -> PlateLoad {
            var perSide: [Double] = []
            var left = units
            while left > 0 {
                perSide.append(Double(last[left]) * unit)
                left -= last[left]
            }
            return PlateLoad(weight: setup.base + Double(units) * unit * sides, perSide: perSide.sorted(by: >))
        }
        let below = (0...whole).last { fewest[$0] != nil }.map(load)
        let isExact = below.map { abs($0.weight - weight) < 0.001 } ?? false
        let above = isExact ? nil : (whole + 1 ..< max(whole + 1, limit + 1)).first { fewest[$0] != nil }.map(load)
        return PlateMatch(target: weight, setup: setup, below: below, above: above)
    }
}
