import XCTest
@testable import AthleteKit

final class MuscleMapTests: XCTestCase {
    private func assertMain(_ name: String, _ muscles: Set<Muscle>, line: UInt = #line) {
        XCTAssertEqual(MuscleMap.guess(from: name)?.main, muscles, name, line: line)
    }

    func testCommonLifts() {
        assertMain("Bench Press", [.chest])
        assertMain("Incline DB Press", [.chest, .frontDelts])
        assertMain("Chest-Supported Row", [.upperBack, .lats])
        assertMain("Lateral Raise", [.sideDelts])
        assertMain("Back Squat", [.quads, .glutes])
        assertMain("Romanian Deadlift", [.hamstrings, .glutes])
        assertMain("Trap Bar Deadlift", [.quads, .glutes])
        assertMain("Leg Curl", [.hamstrings])
        assertMain("Pull-ups", [.lats])
        assertMain("Overhead Press", [.frontDelts])
    }

    func testNamesThatShareWords() {
        assertMain("Seated Leg Press", [.quads])
        assertMain("Leg Press Calf Raises", [.calves])
        assertMain("Hammer Curls", [.biceps, .forearms])
        assertMain("Wide-Grip Curl", [.biceps])
        assertMain("Incline Dumbbell Curl", [.biceps])
        assertMain("Incline Row", [.upperBack, .lats])
        assertMain("Seated Leg Curls", [.hamstrings])
        assertMain("Hanging Leg Raise", [.abs])
        assertMain("Reverse Flyes", [.rearDelts])
        assertMain("Cable Flies", [.chest])
        assertMain("Triceps Pushdown", [.triceps])
        assertMain("Upright Row", [.sideDelts, .traps])
        assertMain("Bench Dips", [.chest, .triceps])
        assertMain("Cable Crunches", [.abs])
        assertMain("Trap Bar Row", [.upperBack, .lats])
        assertMain("Barbell Shrugs", [.traps])
        assertMain("Hip Abduction", [.glutes])
        assertMain("Hip Adduction", [.adductors])
    }

    func testUnknownNamesAreNotGuessed() {
        XCTAssertNil(MuscleMap.guess(from: "Treadmill"))
        XCTAssertNil(MuscleMap.guess(from: "Row Erg"))
        XCTAssertNil(MuscleMap.guess(from: ""))
    }

    func testMainWinsOverHelping() {
        let map = MuscleMap(main: [.chest], helping: [.chest, .triceps])
        XCTAssertEqual(map.helping, [.triceps])
        XCTAssertEqual(map.share(of: .chest), 1)
        XCTAssertEqual(map.share(of: .triceps), 0.5)
        XCTAssertEqual(map.share(of: .quads), 0)
    }
}

final class RecoveryTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let bench = MuscleMap(main: [.chest], helping: [.triceps])

    private func workout(hoursAgo: Double, sets: Int) -> Recovery.Workout {
        Recovery.Workout(date: now.addingTimeInterval(-hoursAgo * 3600), exercises: [(bench, sets)])
    }

    func testEverythingIsFreshWithoutWorkouts() {
        let status = Recovery.status(after: [], now: now)
        XCTAssertEqual(status.count, Muscle.allCases.count)
        XCTAssertTrue(status.values.allSatisfy { $0.level == .fresh && $0.lastWorked == nil })
    }

    func testAMuscleGoesFromWorkedToFresh() {
        func chest(_ hoursAgo: Double) -> MuscleStatus {
            Recovery.status(after: [workout(hoursAgo: hoursAgo, sets: 6)], now: now)[.chest]!
        }
        XCTAssertEqual(chest(0).fatigue, 1, accuracy: 0.001)
        XCTAssertEqual(chest(1).level, .worked)
        XCTAssertEqual(chest(40).level, .recovering)
        XCTAssertEqual(chest(59).level, .recovering)
        XCTAssertEqual(chest(61).level, .fresh)
        XCTAssertNotNil(chest(61).lastWorked)
    }

    func testHelpingCountsHalf() {
        let status = Recovery.status(after: [workout(hoursAgo: 0, sets: 3)], now: now)
        XCTAssertEqual(status[.chest]?.lastSets, 3)
        XCTAssertEqual(status[.triceps]?.lastSets, 1.5)
        XCTAssertLessThan(status[.triceps]!.fatigue, status[.chest]!.fatigue)
        XCTAssertEqual(status[.quads]?.level, .fresh)
    }

    func testTrainingAgainTooSoonAddsUp() {
        let once = Recovery.status(after: [workout(hoursAgo: 1, sets: 4)], now: now)[.chest]!
        let twice = Recovery.status(after: [workout(hoursAgo: 1, sets: 4), workout(hoursAgo: 25, sets: 4)], now: now)[.chest]!
        XCTAssertGreaterThan(twice.readyAt!, once.readyAt!)
        XCTAssertEqual(twice.lastSets, 4)
    }

    func testNeverTakesMoreThanFourDays() {
        let status = Recovery.status(after: (0..<5).map { workout(hoursAgo: Double($0) * 24, sets: 20) }, now: now)[.chest]!
        XCTAssertEqual(status.readyAt!.timeIntervalSince(now) / 3600, 96, accuracy: 0.001)
    }

    func testOldAndFutureWorkoutsDontCount() {
        let status = Recovery.status(after: [workout(hoursAgo: 15 * 24, sets: 6), workout(hoursAgo: -2, sets: 6)], now: now)[.chest]!
        XCTAssertNil(status.lastWorked)
    }

    func testText() {
        let status = Recovery.status(after: [workout(hoursAgo: 0, sets: 6)], now: now)
        XCTAssertEqual(Format.recovery(status[.chest]!, now: now), "Fresh in 3 days")
        XCTAssertEqual(Format.recovery(status[.chest]!, now: now.addingTimeInterval(59.5 * 3600)), "Fresh in 1 hour")
        XCTAssertEqual(Format.recovery(status[.quads]!, now: now), "Fresh")
        XCTAssertEqual(Format.setCount(1.5), "1.5 sets")
        XCTAssertEqual(Format.setCount(1), "1 set")
    }
}
