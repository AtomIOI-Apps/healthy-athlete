import AthleteKit
import SceneKit

/// One exercise done with good form: the movement, its equipment and what to watch for.
struct ExerciseExample: Decodable, Identifiable {
    /// A piece of equipment made of one simple shape.
    struct Prop: Decodable {
        /// box: width, height, length. rod and pill: radius, height. ball: radius.
        let kind: String
        let size: [Float]
        let color: String
        /// Where it stays, when it doesn't move.
        let at: [Float]?
        let turn: [Float]?
        /// How much longer than its shape it is.
        let stretch: Float?
        /// Where its movement starts in `Forms.bin`.
        let track: Int?
    }

    let id: String
    let title: String
    /// Muscles by name, as in `Figure.muscles`.
    let main: [String]
    let helping: [String]
    let cues: [String]
    let avoid: String
    /// The side to look from at first, in degrees; 0 = the front.
    let yaw: Float
    /// Whether going from the start of the movement to the end is the hard part.
    let lift: Bool
    /// The end a rep starts from: a deadlift starts at 1, on the floor.
    let start: Int
    /// rep, even, fast or hold
    let style: String
    let center: [Float]
    let size: Float
    let motion: Int
    let props: [Prop]

    var isHold: Bool { style == "hold" }

    var tempo: RepTempo {
        switch style {
        case "hold": return RepTempo(out: 2, back: 2, pause: 0)
        case "even": return RepTempo(out: 1.3, back: 1.3, pause: 0.25)
        case "fast": return RepTempo(out: 0.75, back: 0.85, pause: 0.1)
        default:
            // Up in about a second, down in two.
            let startsWithLift = lift == (start == 0)
            return startsWithLift ? RepTempo(out: 1.2, back: 2, pause: 0.4) : RepTempo(out: 2, back: 1.2, pause: 0.4)
        }
    }
}

/// Every example in the app, from `Forms.json` and `Forms.bin`, which tools/form3d makes.
enum FormLibrary {
    private struct File: Decodable {
        let frames: Int
        let forms: [ExerciseExample]
    }

    private static let file: File? = Bundle.main.url(forResource: "Forms", withExtension: "json")
        .flatMap { try? Data(contentsOf: $0) }
        .flatMap { try? JSONDecoder().decode(File.self, from: $0) }
    private static let motion: Data = Bundle.main.url(forResource: "Forms", withExtension: "bin")
        .flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) } ?? Data()
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static var all: [ExerciseExample] { file?.forms ?? [] }
    static var frames: Int { file?.frames ?? 0 }

    static func example(_ id: String) -> ExerciseExample? { byID[id] }

    /// The body at each step of the movement.
    static func poses(of example: ExerciseExample, bones: Int) -> [Figure.Pose] {
        let length = 12 + bones * 8
        guard example.motion >= 0, example.motion + frames * length <= motion.count else { return [] }
        var reader = ByteReader(data: motion, offset: example.motion)
        return (0..<frames).map { _ in
            let root = SIMD3<Float>(reader.array(Float.self, 3))
            return Figure.Pose(root: root, turns: (0..<bones).map { _ in reader.turn() })
        }
    }

    struct Placement {
        var position: SIMD3<Float>
        var stretch: Float
        var turn: simd_quatf
    }

    /// Where a moving piece of equipment is at each step.
    static func track(at offset: Int) -> [Placement] {
        guard offset >= 0, offset + frames * 24 <= motion.count else { return [] }
        var reader = ByteReader(data: motion, offset: offset)
        return (0..<frames).map { _ in
            let numbers = reader.array(Float.self, 4)
            return Placement(position: SIMD3(numbers[0], numbers[1], numbers[2]), stretch: numbers[3], turn: reader.turn())
        }
    }
}

extension ByteReader {
    mutating func turn() -> simd_quatf {
        let v = array(Int16.self, 4).map { Float($0) / 32767 }
        return simd_quatf(ix: v[0], iy: v[1], iz: v[2], r: v[3]).normalized
    }
}

extension Exercise {
    /// The 3D example for it: the one you chose, else the one its name leads to.
    var example: ExerciseExample? {
        (formID ?? ExerciseForm.id(for: name)).flatMap(FormLibrary.example)
    }
}
