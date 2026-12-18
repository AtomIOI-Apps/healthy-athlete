import Foundation

// Workout plan published by a coach on the companion server (`GET /api/plan`).
// The app mirrors it as "From Coach" templates; see CoachPlanApply in the app target.

public struct CoachTarget: Codable, Equatable, Sendable {
    public var weight: Double?
    public var reps: Int?
    public var rir: Int?
    public var note: String

    public init(weight: Double? = nil, reps: Int? = nil, rir: Int? = nil, note: String = "") {
        self.weight = weight
        self.reps = reps
        self.rir = rir
        self.note = note
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weight = try c.decodeIfPresent(Double.self, forKey: .weight)
        reps = try c.decodeIfPresent(Int.self, forKey: .reps)
        rir = try c.decodeIfPresent(Int.self, forKey: .rir)
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}

public struct CoachPlanItem: Codable, Equatable, Sendable {
    public var exercise: String
    public var sets: Int
    public var repMin: Int
    public var repMax: Int
    public var restSeconds: Int
    public var target: CoachTarget?

    public init(exercise: String, sets: Int, repMin: Int, repMax: Int, restSeconds: Int, target: CoachTarget? = nil) {
        self.exercise = exercise
        self.sets = sets
        self.repMin = repMin
        self.repMax = repMax
        self.restSeconds = restSeconds
        self.target = target
    }

    enum CodingKeys: String, CodingKey {
        case exercise, sets, target
        case repMin = "rep_min", repMax = "rep_max", restSeconds = "rest_seconds"
    }
}

public struct CoachTemplate: Codable, Equatable, Sendable {
    public var key: String
    public var name: String
    public var items: [CoachPlanItem]

    public init(key: String, name: String, items: [CoachPlanItem]) {
        self.key = key
        self.name = name
        self.items = items
    }
}

public struct CoachPlan: Codable, Equatable, Sendable {
    public var note: String
    public var templates: [CoachTemplate]

    public init(note: String, templates: [CoachTemplate]) {
        self.note = note
        self.templates = templates
    }
}

/// `GET /api/plan` body. `plan` is nil (rev 0) until the coach publishes one.
public struct CoachPlanResponse: Codable, Equatable, Sendable {
    public var rev: Int
    public var plan: CoachPlan?

    public static func decode(_ data: Data) throws -> CoachPlanResponse {
        try JSONDecoder().decode(CoachPlanResponse.self, from: data)
    }
}

public enum ExerciseName {
    /// Matching key: "  incline  bench Press " == "Incline Bench Press".
    public static func key(_ name: String) -> String {
        name.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

extension Format {
    /// "Coach: 165×7 @1", "Coach: BW×17 @1 · both sets near 1 RIR", "Coach: 125 · start 125–130",
    /// "Coach: ×12" for reps only. Nil when there's nothing to show.
    public static func coachTarget(weight: Double?, reps: Int?, rir: Int?, note: String) -> String? {
        var parts: [String] = []
        if weight != nil || reps != nil {
            var main = ""
            if let weight { main += weight == 0 ? "BW" : Format.weight(weight) }
            if let reps { main += "×\(reps)" }
            if let rir { main += " @\(rir >= 5 ? "5+" : String(rir))" }
            parts.append(main)
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        return parts.isEmpty ? nil : "Coach: " + parts.joined(separator: " · ")
    }
}
