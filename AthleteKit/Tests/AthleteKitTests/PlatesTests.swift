import XCTest
@testable import AthleteKit

final class PlatesTests: XCTestCase {
    private let bar = PlateSetup()

    func testCommonWeights() {
        XCTAssertEqual(Plates.match(135, setup: bar).below?.perSide, [45])
        XCTAssertEqual(Plates.match(185, setup: bar).below?.perSide, [45, 25])
        XCTAssertEqual(Plates.match(225, setup: bar).below?.perSide, [45, 45])
        XCTAssertEqual(Plates.match(190, setup: bar).below?.perSide, [45, 25, 2.5])
        XCTAssertEqual(Plates.match(325, setup: bar).below?.perSide, [45, 45, 45, 5])
    }

    func testEveryWheelWeightIsExactAndAddsUp() {
        for weight in stride(from: 45.0, through: 2000, by: 5) {
            let match = Plates.match(weight, setup: bar)
            XCTAssertTrue(match.isExact, "\(weight)")
            XCTAssertNil(match.above)
            XCTAssertEqual(45 + 2 * (match.below?.perSide.reduce(0, +) ?? 0), weight, accuracy: 0.001)
        }
    }

    func testText() {
        XCTAssertEqual(Plates.match(185, setup: bar).text, "45 + 25 each side")
        XCTAssertEqual(Plates.match(275, setup: bar).text, "2 × 45 + 25 each side")
        XCTAssertEqual(Plates.match(275, setup: bar).below?.shortText, "2×45+25")
        XCTAssertEqual(Plates.match(45, setup: bar).text, "Just the bar")
        XCTAssertEqual(Plates.match(0, setup: PlateSetup(base: 0)).text, "No plates")
        XCTAssertEqual(Plates.match(20, setup: bar).text, "Lighter than the 45 lb bar")
        XCTAssertEqual(Plates.match(20, setup: bar).nearest?.weight, 45)
        XCTAssertEqual(Plates.match(70, setup: PlateSetup(base: 0, sides: 1)).text, "45 + 25", "one stack has no sides")
    }

    func testWeightsThatCannotBeMade() {
        let between = Plates.match(187, setup: bar)
        XCTAssertFalse(between.isExact)
        XCTAssertEqual(between.below?.weight, 185)
        XCTAssertEqual(between.above?.weight, 190)
        XCTAssertEqual(between.nearest?.weight, 185)
        XCTAssertEqual(between.text, "Closest is 185: 45 + 25")
        XCTAssertEqual(Plates.match(188, setup: bar).nearest?.weight, 190)
        XCTAssertEqual(Plates.match(187.5, setup: bar).nearest?.weight, 185, "the lighter one on a tie")
        XCTAssertEqual(Plates.match(46, setup: bar).text, "Closest is 45: just the bar")
    }

    func testOnlyUsesPlatesYouHave() {
        XCTAssertEqual(Plates.match(185, setup: bar, available: [45, 35, 10, 5]).below?.perSide, [35, 35])
        // Taking the heaviest plate first would get stuck at 25 + 5.
        XCTAssertEqual(Plates.match(105, setup: bar, available: [25, 10]).below?.perSide, [10, 10, 10])
        XCTAssertEqual(Plates.match(187.5, setup: bar, available: Plates.sizes).below?.perSide, [45, 25, 1.25])
        XCTAssertEqual(Plates.match(100, setup: bar, available: [45]).nearest?.weight, 135)
        let none = Plates.match(100, setup: bar, available: [])
        XCTAssertEqual(none.nearest, PlateLoad(weight: 45, perSide: []))
        XCTAssertNil(none.above)
    }

    func testGuessesFromTheName() {
        for name in ["Bench Press", "bench press", "Barbell Curls", "Back Squat", "Romanian Deadlifts", "RDL",
                     "Trap Bar Deadlift", "Close-Grip Bench", "Barbell Hip Thrust", "BB Row", "Good Mornings"] {
            XCTAssertEqual(PlateSetup.guess(from: name), PlateSetup(base: 45, sides: 2), name)
        }
        for name in ["Leg Press", "Hack Squat", "Hammer Strength Row"] {
            XCTAssertEqual(PlateSetup.guess(from: name), PlateSetup(base: 0, sides: 2), name)
        }
        XCTAssertEqual(PlateSetup.guess(from: "T-Bar Row"), PlateSetup(base: 0, sides: 1))
        XCTAssertEqual(PlateSetup.guess(from: "EZ-Bar Curl"), PlateSetup(base: 25, sides: 2))
        for name in ["Incline DB Press", "Dumbbell Bench Press", "Lateral Raise", "Chest-Supported Row", "Leg Curl",
                     "Goblet Squat", "Bulgarian Split Squat", "Cable Row", "Smith Machine Squat", "Machine Bench Press",
                     "Hammer Curl", "Bench Dips", "Single-Leg RDL", "Pull-Ups", ""] {
            XCTAssertNil(PlateSetup.guess(from: name), name)
        }
    }
}
