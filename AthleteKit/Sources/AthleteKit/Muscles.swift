import Foundation

/// The muscles the app tells apart. Raw values name the parts of the 3D body and are stored, so don't rename them.
public enum Muscle: String, CaseIterable, Codable, Sendable {
    case chest, frontDelts, sideDelts, rearDelts, biceps, triceps, forearms
    case abs, obliques, traps, upperBack, lats, lowerBack
    case glutes, quads, hamstrings, adductors, calves

    public var name: String {
        switch self {
        case .chest: "Chest"
        case .frontDelts: "Front delts"
        case .sideDelts: "Side delts"
        case .rearDelts: "Rear delts"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Forearms"
        case .abs: "Abs"
        case .obliques: "Obliques"
        case .traps: "Traps"
        case .upperBack: "Upper back"
        case .lats: "Lats"
        case .lowerBack: "Lower back"
        case .glutes: "Glutes"
        case .quads: "Quads"
        case .hamstrings: "Hamstrings"
        case .adductors: "Inner thighs"
        case .calves: "Calves"
        }
    }
}

/// What an exercise trains.
public struct MuscleMap: Equatable, Codable, Sendable {
    public var main: Set<Muscle>
    /// Muscles that help; a set counts half for them.
    public var helping: Set<Muscle>

    public init(main: Set<Muscle> = [], helping: Set<Muscle> = []) {
        self.main = main
        self.helping = helping.subtracting(main)
    }

    public var isEmpty: Bool { main.isEmpty && helping.isEmpty }

    /// How much of a set counts for a muscle.
    public func share(of muscle: Muscle) -> Double {
        main.contains(muscle) ? 1 : helping.contains(muscle) ? 0.5 : 0
    }

    /// The usual muscles for an exercise with this name; nil when the name doesn't say.
    public static func guess(from name: String) -> MuscleMap? {
        let words = name.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            // "curls" and "curl" are the same, also "ups" and "up"; "press" isn't a plural.
            .map { $0.count > 2 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : String($0) }
        let text = " " + words.joined(separator: " ") + " "
        func has(_ phrases: [String]) -> Bool { phrases.contains { text.contains(" \($0) ") } }
        return rules.first { has($0.phrases) && !has($0.exceptions) }?.map
    }

    private struct Rule {
        let phrases: [String]
        /// Words that mean it's something else: "chest" is chest, "chest supported row" isn't.
        let exceptions: [String]
        let map: MuscleMap

        init(_ phrases: [String], unless exceptions: [String] = [], _ main: Set<Muscle>, _ helping: Set<Muscle> = []) {
            self.phrases = phrases
            self.exceptions = exceptions
            map = MuscleMap(main: main, helping: helping)
        }
    }

    /// The first match wins, so "leg curl" comes before "curl" and "leg press" before "press".
    /// Phrases are singular, as `guess` makes the name.
    private static let rules: [Rule] = [
        // Legs whose names share a word with an upper-body lift.
        Rule(["leg curl", "hamstring curl", "lying curl", "nordic", "nordic curl", "glute ham raise", "ghr"], [.hamstrings], [.calves]),
        Rule(["leg extension", "quad extension", "sissy squat"], [.quads]),
        Rule(["calf", "calve", "calf raise", "calf press", "heel raise"], [.calves]),
        Rule(["leg raise", "knee raise", "toe to bar", "toes to bar"], [.abs], [.obliques]),
        Rule(["leg press", "hack squat", "pendulum squat", "belt squat"], [.quads], [.glutes, .adductors]),
        Rule(["adductor", "adduction", "copenhagen"], [.adductors]),
        Rule(["abductor", "abduction", "clamshell", "glute kickback", "donkey kick"], [.glutes]),
        Rule(["hip thrust", "glute bridge", "pull through"], [.glutes], [.hamstrings]),

        // Hinges.
        Rule(["romanian", "rdl", "stiff leg", "stiff legged", "straight leg deadlift", "good morning"],
             [.hamstrings, .glutes], [.lowerBack, .forearms]),
        Rule(["back extension", "hyperextension", "hyper extension"], [.lowerBack], [.glutes, .hamstrings]),
        Rule(["rack pull"], [.lowerBack, .traps], [.glutes, .hamstrings, .forearms, .upperBack]),
        Rule(["sumo deadlift"], [.glutes, .adductors, .quads], [.hamstrings, .lowerBack, .traps, .forearms]),
        Rule(["trap bar", "hex bar"], unless: ["row", "shrug"], [.quads, .glutes], [.hamstrings, .lowerBack, .traps, .forearms]),
        Rule(["deadlift"], [.glutes, .hamstrings, .lowerBack], [.quads, .traps, .upperBack, .forearms]),
        Rule(["swing"], [.glutes, .hamstrings], [.lowerBack, .frontDelts]),
        Rule(["clean and press", "clean and jerk", "clean", "snatch", "thruster"],
             [.quads, .glutes, .traps], [.hamstrings, .frontDelts, .lowerBack]),

        // Squats.
        Rule(["front squat", "goblet squat"], [.quads], [.glutes, .adductors, .abs]),
        Rule(["split squat", "bulgarian", "lunge", "step up", "pistol", "single leg squat"], [.quads, .glutes], [.hamstrings, .adductors]),
        Rule(["squat"], [.quads, .glutes], [.adductors, .hamstrings, .lowerBack]),

        // Shoulders and traps, before "row", "press" and "fly".
        Rule(["rear delt", "reverse fly", "reverse flye", "reverse pec deck", "rear fly", "face pull", "bent over raise"],
             [.rearDelts], [.upperBack]),
        Rule(["upright row"], [.sideDelts, .traps], [.frontDelts, .biceps]),
        Rule(["lateral raise", "side raise", "lat raise", "side lateral"], [.sideDelts]),
        Rule(["front raise"], [.frontDelts], [.sideDelts]),
        Rule(["shrug"], [.traps], [.forearms]),
        Rule(["overhead tricep extension", "overhead extension", "skull crusher", "skullcrusher", "french press",
              "tricep", "pushdown", "push down", "pressdown", "press down", "kickback"], [.triceps]),
        Rule(["close grip bench press", "close grip bench", "close grip press"], [.triceps, .chest], [.frontDelts]),
        Rule(["overhead press", "shoulder press", "military press", "push press", "ohp", "arnold press", "arnold",
              "landmine press", "pike push up", "handstand push up", "viking press", "seated press", "strict press", "z press"],
             [.frontDelts], [.sideDelts, .triceps, .traps]),

        // Chest.
        Rule(["incline"], unless: ["curl", "row", "sit up"], [.chest, .frontDelts], [.triceps]),
        Rule(["bench press", "bench", "chest press", "floor press", "push up", "pushup", "press up", "decline press", "db press",
              "dumbbell press", "machine press", "hex press"], unless: ["row", "curl", "dip"], [.chest], [.frontDelts, .triceps]),
        Rule(["fly", "flye", "flie", "pec deck", "pec", "crossover", "cable cross", "chest"], unless: ["row", "supported"], [.chest], [.frontDelts]),
        Rule(["dip"], [.chest, .triceps], [.frontDelts]),

        // Back.
        Rule(["pullover", "straight arm pulldown", "straight arm pull down", "lat prayer"], [.lats], [.triceps]),
        Rule(["pull up", "pullup", "chin up", "chinup", "chin", "pulldown", "pull down", "lat pull", "muscle up"],
             [.lats], [.biceps, .upperBack, .forearms]),
        Rule(["row", "seal row", "pendlay"], unless: ["erg"], [.upperBack, .lats], [.rearDelts, .biceps, .forearms]),

        // Arms.
        Rule(["wrist curl", "wrist extension", "wrist roller", "reverse curl", "farmer", "farmer walk", "farmer carry", "dead hang"],
             [.forearms], [.traps]),
        Rule(["hammer curl"], [.biceps, .forearms]),
        Rule(["curl", "bicep"], [.biceps], [.forearms]),

        // Core.
        Rule(["side bend", "side plank", "russian twist", "woodchop", "wood chop", "woodchopper", "oblique", "pallof", "pallof press", "torso rotation"],
             [.obliques], [.abs]),
        Rule(["ab", "crunch", "crunche", "sit up", "situp", "plank", "hollow", "ab wheel", "rollout", "roll out", "dead bug", "v up", "l sit", "dragon flag"],
             [.abs], [.obliques]),
    ]
}
