import Foundation

public enum Format {
    /// 185 -> "185", 187.5 -> "187.5", 2.25 -> "2.25". Rounded to 2 decimals.
    public static func weight(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() {
            return String(Int(rounded))
        }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    /// "185×8 @2", "BW×12", "185×8" when RIR wasn't recorded.
    /// "1 set logged", "3 sets logged".
    public static func setsLogged(_ count: Int) -> String {
        "\(count) \(count == 1 ? "set" : "sets") logged"
    }

    /// "185", or "BW" for bodyweight.
    public static func load(_ value: Double) -> String {
        value <= 0 ? "BW" : weight(value)
    }

    public static func set(_ set: SetValue) -> String {
        var text = "\(load(set.weight))×\(set.reps)"
        if let rir = set.rir { text += " @\(RIR.label(rir))" }
        return text
    }

    /// "185 × 8", "BW × 12"
    public static func plainSet(_ set: SetValue) -> String { "\(load(set.weight)) × \(set.reps)" }

    /// Working sets joined: "185×8 @2, 185×8 @2, 185×7 @1". Warm-ups skipped unless asked.
    public static func sets(_ sets: [SetValue], includeWarmups: Bool = false) -> String {
        sets.filter { includeWarmups || !$0.isWarmup }.map(set).joined(separator: ", ")
    }

    /// 5 -> "0:05", 135 -> "2:15", 3723 -> "1:02:03". Negative values clamp to 0.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = Swift.max(0, Int(seconds.rounded(.down)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    /// Sum of weight × reps over working sets (bodyweight sets count as 0).
    public static func volume(_ sets: [SetValue]) -> Double {
        sets.filter { !$0.isWarmup }.reduce(0) { $0 + Swift.max(0, $1.weight) * Double($1.reps) }
    }
}
