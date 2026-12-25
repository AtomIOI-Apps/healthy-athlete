import XCTest
@testable import AthleteKit

final class ExerciseFormTests: XCTestCase {
    func testNamesPeopleUse() {
        let expected: [(String, String?)] = [
            ("Bench Press", "bench-press"), ("Barbell Bench Press", "bench-press"), ("Smith Machine Bench Press", "bench-press"),
            ("Incline Bench Press", "incline-bench"), ("Incline DB Press", "incline-db-press"),
            ("Incline Dumbbell Bench Press", "incline-db-press"), ("DB Bench", "db-bench"), ("Close-Grip Bench Press", "close-grip-bench"),
            ("Machine Chest Press", "chest-press-machine"), ("Cable Flyes", "cable-fly"), ("Dumbbell Flys", "chest-fly"),
            ("Pec Deck", "pec-deck"), ("Reverse Pec Deck", "reverse-pec-deck"), ("Push-ups", "push-up"), ("Dips", "dip"),
            ("OHP", "overhead-press"), ("Seated Dumbbell Shoulder Press", "db-shoulder-press"), ("Lateral Raises", "lateral-raise"),
            ("Cable Lateral Raise", "cable-lateral-raise"), ("Rear Delt Fly", "rear-delt-fly"), ("Face Pulls", "face-pull"),
            ("Back Squat", "back-squat"), ("Squats", "back-squat"), ("Front Squat", "front-squat"), ("Goblet Squat", "goblet-squat"),
            ("Bulgarian Split Squat", "split-squat"), ("Walking Lunges", "lunge"), ("Hack Squat", "hack-squat"), ("Leg Press", "leg-press"),
            ("Leg Extensions", "leg-extension"), ("Leg Curl", "seated-leg-curl"), ("Lying Leg Curl", "lying-leg-curl"),
            ("Romanian Deadlift", "romanian-deadlift"), ("RDL", "romanian-deadlift"), ("DB RDL", "db-romanian-deadlift"),
            ("Deadlift", "deadlift"), ("Trap Bar Deadlift", "trap-bar-deadlift"), ("Hip Thrusts", "hip-thrust"),
            ("Standing Calf Raise", "standing-calf-raise"), ("Seated Calf Raises", "seated-calf-raise"),
            ("Chest-Supported Row", "chest-supported-row"), ("Bent Over Row", "barbell-row"), ("T-Bar Row", "t-bar-row"),
            ("Seated Cable Row", "seated-cable-row"), ("One-Arm DB Row", "db-row"), ("Machine Row", "machine-row"),
            ("Lat Pulldown", "lat-pulldown"), ("Lat Pull Down", "lat-pulldown"), ("Close Grip Lat Pulldown", "close-grip-pulldown"),
            ("Pull-Ups", "pull-up"), ("Pullups", "pull-up"), ("Chin-Up", "chin-up"),
            ("Barbell Curl", "barbell-curl"), ("EZ Bar Curl", "barbell-curl"), ("Hammer Curls", "hammer-curl"),
            ("Incline DB Curl", "incline-curl"), ("Preacher Curl", "preacher-curl"), ("Bicep Curls", "db-curl"),
            ("Tricep Pushdown", "triceps-pushdown"), ("Rope Triceps Pushdowns", "rope-pushdown"), ("Skullcrushers", "skull-crusher"),
            ("Overhead Tricep Extension", "overhead-triceps"), ("Cable Overhead Tricep Extension", "cable-overhead-triceps"),
            ("Hanging Leg Raise", "hanging-leg-raise"), ("Cable Crunch", "cable-crunch"), ("Plank", "plank"), ("Ab Wheel Rollout", "ab-wheel"),
        ]
        for (name, id) in expected { XCTAssertEqual(ExerciseForm.id(for: name), id, name) }
    }

    func testNoExampleBeatsAWrongOne() {
        for name in ["", "Yoga", "Nordic Curl", "Overhead Squat", "Side Plank", "Decline Bench Press", "Calf Press on Leg Press",
                     "Triceps Kickback", "Wrist Curl", "Pistol Squat"] {
            XCTAssertNil(ExerciseForm.id(for: name), name)
        }
    }

    func testTempoStartsAtTheStartAndReachesTheEnd() {
        let tempo = RepTempo(out: 2, back: 1, pause: 0.5)
        XCTAssertEqual(tempo.length, 4)
        XCTAssertEqual(tempo.position(at: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(tempo.position(at: 1), 0.5, accuracy: 1e-9)
        XCTAssertEqual(tempo.position(at: 2.25), 1)
        XCTAssertEqual(tempo.position(at: 3), 0.5, accuracy: 1e-9)
        XCTAssertEqual(tempo.position(at: 3.75), 0)
        XCTAssertEqual(tempo.position(at: 5), 0.5, accuracy: 1e-9, "it repeats")
        XCTAssertEqual(tempo.position(at: tempo.time(at: 0.3)), 0.3, accuracy: 1e-9)
    }
}
