import XCTest
@testable import AthleteKit

final class SetDraftTests: XCTestCase {
    private let bench = UUID(), row = UUID()

    private func suggestion(_ weight: Double?, _ reps: Int, _ rir: Int = 1) -> SetSuggestion {
        SetSuggestion(weight: weight, reps: reps, rir: rir, lastTimeSameSet: nil)
    }

    private func draft(_ weight: Double? = 185, _ reps: Int = 8) -> SetDraft {
        SetDraft(itemID: bench, loggedSets: 1, suggestion: suggestion(weight, reps))
    }

    func testKeepsYourNumbersUntilTheSetIsLogged() {
        var d = draft()
        d.stepReps(up: true)
        d.follow(itemID: bench, loggedSets: 1) { suggestion(185, 8) }
        XCTAssertEqual(d.reps, 9)
        d.follow(itemID: bench, loggedSets: 2) { suggestion(185, 7) }
        XCTAssertEqual(d.reps, 7)
        XCTAssertEqual(d.loggedSets, 2)
    }

    func testAnotherExerciseStartsFresh() {
        var d = draft()
        d.isWarmup = true
        d.follow(itemID: row, loggedSets: 1) { suggestion(140, 12) }
        XCTAssertEqual(d.itemID, row)
        XCTAssertEqual(d.weight, 140)
        XCTAssertFalse(d.isWarmup)
    }

    func testWarmupsKeepTheirNumbers() {
        var d = draft()
        d.isWarmup = true
        d.setWeight(95)
        d.follow(itemID: bench, loggedSets: 2) { suggestion(185, 8) }
        XCTAssertEqual(d.weight, 95)
        XCTAssertTrue(d.isWarmup)
        XCTAssertEqual(d.loggedSets, 2)
    }

    func testRepsFollowTheWeightUntilYouPickThem() {
        var d = draft()
        d.stepWeight(by: 5, up: true)
        XCTAssertEqual(d.weight, 190)
        XCTAssertEqual(d.reps, 7)
        d.stepReps(up: false)
        d.stepWeight(by: 5, up: false)
        XCTAssertEqual(d.weight, 185)
        XCTAssertEqual(d.reps, 6)
    }

    func testStepsStayInRange() {
        var d = draft(nil, 1)
        d.stepWeight(by: 5, up: false)
        d.stepReps(up: false)
        XCTAssertEqual(d.weight, 0)
        XCTAssertEqual(d.reps, 1)
    }

    func testRIRCycles() {
        var d = draft()
        d.cycleRIR()
        XCTAssertEqual(d.rir, 0)
        d.cycleRIR()
        XCTAssertEqual(d.rir, RIR.max)
    }

    func testCoachTargetReplacesTheNumbers() {
        var d = draft()
        d.isWarmup = true
        d.use(CoachTarget(weight: 190, reps: 8, rir: nil))
        XCTAssertEqual(d.weight, 190)
        XCTAssertEqual(d.rir, 1)
        XCTAssertFalse(d.isWarmup)
        d.setWeight(195)
        XCTAssertEqual(d.reps, 7, "reps scale from the target")
    }

    /// The Live Activity carries the draft, so it survives iOS closing the app mid-workout.
    func testSurvivesEncoding() throws {
        var d = draft()
        d.stepReps(up: true)
        var copy = try JSONDecoder().decode(SetDraft.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(copy, d)
        copy.setWeight(200)
        XCTAssertEqual(copy.reps, 9, "still remembers that you picked the reps")
    }
}
