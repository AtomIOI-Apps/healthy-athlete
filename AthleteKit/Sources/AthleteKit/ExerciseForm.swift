import Foundation

/// Finds the 3D example that shows how an exercise is done. The ids are the ones in `Forms.json`.
public enum ExerciseForm {
    /// The example for an exercise with this name; nil when none clearly fits.
    public static func id(for name: String) -> String? {
        let words = Set(normalized(name))
        return rules.first { rule in
            rule.anyOf.contains { $0.isSubset(of: words) } && rule.exceptions.isDisjoint(with: words)
        }?.id
    }

    /// Every id a name can lead to.
    public static var ids: Set<String> { Set(rules.compactMap(\.id)) }

    /// Lowercase words, singular, with one spelling for each piece of equipment.
    static func normalized(_ name: String) -> [String] {
        var words = name.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            // "curls" and "curl" are the same, also "ups" and "up"; "press" isn't a plural.
            .map { $0.count > 2 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : String($0) }
            .flatMap { spellings[$0] ?? [$0] }
        // "pull down" and "pulldown", in either spelling.
        for (first, second) in [("pull", "down"), ("push", "down"), ("press", "down")] {
            while let i = words.indices.dropLast().first(where: { words[$0] == first && words[$0 + 1] == second }) {
                words.replaceSubrange(i...(i + 1), with: [first == "pull" ? "pulldown" : "pushdown"])
            }
        }
        return words
    }

    private static let spellings: [String: [String]] = [
        "dumbbell": ["db"], "dumbell": ["db"], "barbell": ["bb"], "kb": ["kettlebell"],
        "flye": ["fly"], "flie": ["fly"], "tricep": ["triceps"], "bicep": ["biceps"], "calve": ["calf"],
        "rdl": ["romanian", "deadlift"], "sldl": ["stiff", "deadlift"], "ohp": ["overhead", "press"], "cgbp": ["close", "bench"],
        "skullcrusher": ["skull", "crusher"], "pullup": ["pull", "up"], "chinup": ["chin", "up"], "pushup": ["push", "up"],
        "stepup": ["step", "up"], "tbar": ["t", "bar"], "pressdown": ["pushdown"], "hex": ["trap"],
        "deltoid": ["delt"], "hyperextension": ["back", "extension"], "abduction": ["abductor"], "adduction": ["adductor"],
        "military": ["overhead"], "strict": ["overhead"], "rollout": ["ab", "wheel"], "crunche": ["crunch"],
        "ez": ["bb"], "situp": ["sit", "up"],
    ]

    private struct Rule {
        /// nil = a known exercise without an example, so a later rule doesn't show the wrong one.
        let id: String?
        let anyOf: [Set<String>]
        let exceptions: Set<String>

        init(_ id: String?, _ phrases: String..., unless exceptions: String = "") {
            self.id = id
            anyOf = phrases.map { Set($0.split(separator: " ").map(String.init)) }
            self.exceptions = Set(exceptions.split(separator: " ").map(String.init))
        }
    }

    /// The first match wins, so "leg curl" comes before "curl". All words of a phrase must be in the name, in any order.
    private static let rules: [Rule] = [
        // Exercises that share words with one below but look different.
        Rule(nil, "calf leg press", "calf press", "donkey", "jefferson", "zercher", "nordic", "copenhagen", "pistol", "sissy",
             "overhead squat", "jump", "side plank", "reverse curl", "wrist", "zottman", "spider", "landmine", "rack pull",
             "deficit", "snatch", "clean", "sit up", "reverse crunch", "bicycle", "sled", "belt squat", "decline", "pike", "handstand",
             "reverse grip", "standing leg curl", "lying leg raise", "single leg deadlift", "single leg romanian", "pendulum",
             "machine lateral", "machine crunch", "machine dip", "renegade", "inverted row", "pendlay", "seal row", "floor press", "triceps db kickback", "triceps kickback", "rear delt cable"),

        // Legs whose names share a word with an upper-body lift.
        Rule("seated-calf-raise", "seated calf"),
        Rule("standing-calf-raise", "calf raise", "calf", "heel raise"),
        Rule("lying-leg-curl", "lying leg curl", "prone leg curl", "lying hamstring curl", "lying curl hamstring"),
        Rule("seated-leg-curl", "leg curl", "hamstring curl"),
        Rule("leg-extension", "leg extension", "quad extension", "knee extension"),
        Rule("hanging-leg-raise", "leg raise", "knee raise", "toe to bar"),
        Rule("leg-press", "leg press"),
        Rule("hack-squat", "hack squat"),
        Rule("hip-abduction", "abductor", "hip abductor", unless: "cable band"),
        Rule("hip-adduction", "adductor", "hip adductor", unless: "cable band"),
        Rule("glute-kickback", "glute kickback", "cable hip extension", "kickback cable", unless: "triceps"),
        Rule("hip-thrust", "hip thrust"),
        Rule("glute-bridge", "glute bridge"),

        // Hinges.
        Rule("back-extension", "back extension", "back raise"),
        Rule("db-romanian-deadlift", "db romanian", "db stiff deadlift", "db deadlift"),
        Rule("romanian-deadlift", "romanian", "stiff deadlift", "stiff leg deadlift", "stiff legged deadlift", "straight leg deadlift"),
        Rule("sumo-deadlift", "sumo deadlift"),
        Rule("trap-bar-deadlift", "trap bar deadlift", "trap deadlift", "trap bar", unless: "row shrug"),
        Rule("deadlift", "deadlift", unless: "kettlebell"),
        Rule("good-morning", "good morning"),
        Rule("kettlebell-swing", "kettlebell swing", "swing"),

        // Squats.
        Rule("front-squat", "front squat"),
        Rule("goblet-squat", "goblet squat", "goblet", "kettlebell squat", "db squat", unless: "split bulgarian lunge"),
        Rule("split-squat", "bulgarian", "rear foot elevated"),
        Rule("lunge", "lunge", "split squat"),
        Rule("step-up", "step up"),
        Rule("back-squat", "squat", unless: "goblet kettlebell db"),

        // Shoulders and traps.
        Rule("reverse-pec-deck", "reverse pec deck", "machine rear delt", "rear delt machine", "reverse machine fly", "rear pec deck"),
        Rule("rear-delt-fly", "rear delt fly", "rear delt raise", "reverse fly", "bent over lateral raise", "rear fly", "rear lateral raise", "rear delt", unless: "cable row"),
        Rule("face-pull", "face pull"),
        Rule("upright-row", "upright row"),
        Rule("cable-lateral-raise", "cable lateral raise", "cable side raise", "cable lateral"),
        Rule("lateral-raise", "lateral raise", "side raise", "lat raise", "side lateral"),
        Rule("front-raise", "front raise", unless: "cable"),
        Rule("barbell-shrug", "bb shrug", "smith shrug"),
        Rule("shrug", "shrug"),
        Rule("shoulder-press-machine", "machine shoulder press", "machine overhead press"),
        Rule("db-shoulder-press", "db shoulder press", "db overhead press", "arnold press", "seated db press", "seated shoulder press"),
        Rule("overhead-press", "overhead press", "shoulder press", "push press", unless: "triceps"),

        // Arms.
        Rule("cable-overhead-triceps", "cable overhead triceps", "cable overhead extension", "rope overhead extension", "rope overhead triceps"),
        Rule("overhead-triceps", "overhead triceps", "overhead extension", "french press"),
        Rule("skull-crusher", "skull crusher", "lying triceps extension"),
        Rule("rope-pushdown", "rope pushdown", "rope triceps"),
        Rule("triceps-pushdown", "pushdown", "triceps extension"),
        Rule("preacher-curl", "preacher curl", "preacher"),
        Rule("hammer-curl", "hammer curl", unless: "cable rope"),
        Rule("incline-curl", "incline curl"),
        Rule("cable-curl", "cable curl", "rope curl"),
        Rule("barbell-curl", "bb curl", "bar curl"),
        Rule("db-curl", "db curl", "biceps curl", "alternating curl", "curl", unless: "machine concentration"),

        // Chest.
        Rule("pec-deck", "pec deck", "machine fly", "chest fly machine", "pec fly", unless: "cable db"),
        Rule("cable-fly", "cable fly", "cable crossover", "crossover", "cable cross"),
        Rule("chest-fly", "fly", unless: "incline"),
        Rule("close-grip-bench", "close grip bench", "close bench", "close grip press"),
        Rule("incline-db-press", "incline db press", "incline db bench", "incline db", unless: "row"),
        Rule("chest-press-machine", "machine chest press", "chest press machine", "machine press", "chest press", "hammer strength press",
             unless: "db incline smith"),
        Rule("incline-bench", "incline bench", "incline press", unless: "row machine hammer"),
        Rule("db-bench", "db bench", "db press", "db chest press", "db flat", unless: "row"),
        Rule("bench-press", "bench press", "bench", unless: "row dip"),
        Rule("push-up", "push up", "press up"),
        Rule("dip", "dip"),

        // Back.
        Rule("t-bar-row", "t bar row", "t bar", unless: "supported"),
        Rule("machine-row", "machine row", "hammer strength row", "iso lateral row", unless: "cable"),
        Rule("chest-supported-row", "supported row", "incline row", "incline db row"),
        Rule("db-row", "db row", "one arm row", "single arm row", "kettlebell row", unless: "cable machine"),
        Rule("seated-cable-row", "cable row", "seated row", "low row"),
        Rule("barbell-row", "bb row", "bent over row", "bent row", "smith row"),
        Rule("straight-arm-pulldown", "straight arm pulldown", "lat prayer", "straight arm pushdown"),
        Rule("close-grip-pulldown", "close grip pulldown", "neutral grip pulldown", "close pulldown", "v bar pulldown", "neutral pulldown"),
        Rule("lat-pulldown", "lat pulldown", "pulldown", "lat pull"),
        Rule("chin-up", "chin up", "chin"),
        Rule("pull-up", "pull up"),

        // Core.
        Rule("cable-crunch", "cable crunch", "rope crunch", "kneeling crunch"),
        Rule("ab-wheel", "ab wheel", "ab roller", "roll out"),
        Rule("crunch", "crunch"),
        Rule("plank", "plank"),
        Rule("russian-twist", "russian twist"),
    ]
}

/// When a repeating example is where, so the weight goes up briskly and comes down under control.
public struct RepTempo: Equatable, Sendable {
    /// Seconds from one end of the movement to the other, and back.
    public var out: Double
    public var back: Double
    /// A short stop at each end.
    public var pause: Double

    public init(out: Double, back: Double, pause: Double) {
        self.out = out
        self.back = back
        self.pause = pause
    }

    public var length: Double { out + back + 2 * pause }

    /// 0 = where the rep starts, 1 = the far end.
    public func position(at time: Double) -> Double {
        var t = time.truncatingRemainder(dividingBy: length)
        if t < 0 { t += length }
        func ease(_ x: Double) -> Double { (1 - cos(x * .pi)) / 2 }
        if t < out { return ease(t / out) }
        t -= out
        if t < pause { return 1 }
        t -= pause
        if t < back { return 1 - ease(t / back) }
        return 0
    }

    /// A time at which it's at `position` on the way out, to carry on after scrubbing.
    public func time(at position: Double) -> Double {
        acos(1 - 2 * min(1, max(0, position))) / .pi * out
    }
}
