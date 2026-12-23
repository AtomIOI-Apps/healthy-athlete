import Foundation

/// Keypad typing with no cursor: the first digit replaces the number that was there,
/// and delete always removes the last digit.
public struct NumberEntry: Equatable, Sendable {
    public private(set) var text: String
    public let allowsDecimal: Bool
    public let maximum: Double
    /// True until the first key: the shown number is the old one, about to be replaced.
    public private(set) var isUntouched = true

    public init(value: Double, allowsDecimal: Bool, maximum: Double) {
        self.text = value > 0 ? Format.weight(value) : ""
        self.allowsDecimal = allowsDecimal
        self.maximum = maximum
    }

    public var value: Double { Double(text) ?? 0 }

    /// Returns false when the key was rejected (too large, or too many decimals).
    @discardableResult
    public mutating func type(digit: Int) -> Bool {
        guard (0...9).contains(digit) else { return false }
        var next = isUntouched ? "" : text
        if let point = next.firstIndex(of: "."), next.distance(from: point, to: next.endIndex) > 2 { return false }
        next = next == "0" ? "\(digit)" : next + "\(digit)"
        guard (Double(next) ?? 0) <= maximum else { return false }
        text = next
        isUntouched = false
        return true
    }

    @discardableResult
    public mutating func typeDecimalPoint() -> Bool {
        guard allowsDecimal else { return false }
        let base = isUntouched ? "" : text
        guard !base.contains(".") else { return false }
        text = base.isEmpty ? "0." : base + "."
        isUntouched = false
        return true
    }

    @discardableResult
    public mutating func deleteLast() -> Bool {
        isUntouched = false
        guard !text.isEmpty else { return false }
        text.removeLast()
        return true
    }
}

/// The numbers on the weight wheel.
public enum WeightScale {
    /// Every multiple of `increment`, plus `extra` when it falls between two of them (a typed 187).
    public static func values(increment: Double, including extra: Double? = nil) -> [Double] {
        let step = increment > 0 ? increment : 5
        let count = Int((Limits.weight.upperBound / step).rounded(.down))
        var values = (0...count).map { Double($0) * step }
        if let extra, Limits.weight.contains(extra), !contains(extra, increment: step) {
            values.insert(extra, at: values.firstIndex { $0 > extra } ?? values.count)
        }
        return values
    }

    public static func contains(_ weight: Double, increment: Double) -> Bool {
        let step = increment > 0 ? increment : 5
        return abs((weight / step).rounded() * step - weight) < 0.001
    }

    public static func nearestIndex(to weight: Double, in values: [Double]) -> Int {
        values.indices.min { abs(values[$0] - weight) < abs(values[$1] - weight) } ?? 0
    }
}
