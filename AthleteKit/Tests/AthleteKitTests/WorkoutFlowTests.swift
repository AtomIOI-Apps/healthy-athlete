import XCTest
@testable import AthleteKit

private func s(_ w: Double, _ r: Int, _ rir: Int? = nil, warm: Bool = false) -> SetValue {
    SetValue(weight: w, reps: r, rir: rir, isWarmup: warm, completedAt: Date(timeIntervalSince1970: 1_800_000_000))
}

final class NextUpTests: XCTestCase {
    private let a = UUID(), b = UUID(), c = UUID()

    private func plan(_ done: Int...) -> [PlanProgress] {
        zip([a, b, c], done).map { PlanProgress(id: $0, done: $1, target: 3) }
    }

    func testStaysOnTheExerciseWhileSetsAreLeft() {
        XCTAssertEqual(NextUp.after(b, in: plan(0, 2, 0)), b)
    }

    func testMovesForwardWhenFinished() {
        XCTAssertEqual(NextUp.after(a, in: plan(3, 0, 0)), b)
        XCTAssertEqual(NextUp.after(a, in: plan(3, 3, 0)), c)
    }

    /// Reported bug: pull-ups were left a set short, squats were finished, and the
    /// notification said pull-ups instead of the deadlift.
    func testAnExerciseCutShortEarlierDoesNotComeBeforeTheNextOne() {
        XCTAssertEqual(NextUp.after(b, in: plan(2, 3, 0)), c)
    }

    func testComesBackToSkippedThenCutShort() {
        XCTAssertEqual(NextUp.after(c, in: plan(2, 0, 3)), b)
        XCTAssertEqual(NextUp.after(c, in: plan(2, 3, 3)), a)
    }

    func testNilWhenEverythingIsDone() {
        XCTAssertNil(NextUp.after(c, in: plan(3, 3, 4)))
        XCTAssertNil(NextUp.after(nil, in: []))
    }

    func testStartsAtTheFirstUnfinishedWithoutACurrentExercise() {
        XCTAssertEqual(NextUp.after(nil, in: plan(3, 0, 0)), b)
        XCTAssertEqual(NextUp.after(UUID(), in: plan(0, 0, 0)), a)
    }
}

final class StrengthTests: XCTestCase {
    func testRepsFollowTheWeight() {
        let reference = s(185, 8, 1)
        XCTAssertEqual(Strength.reps(at: 185, matching: reference), 8)
        XCTAssertEqual(Strength.reps(at: 190, matching: reference), 7)
        XCTAssertEqual(Strength.reps(at: 180, matching: reference), 9)
    }

    func testRepsStayInRange() {
        XCTAssertEqual(Strength.reps(at: 500, matching: s(185, 8, 1)), 1)
        XCTAssertEqual(Strength.reps(at: 5, matching: s(185, 8, 1)), 30)
        XCTAssertEqual(Strength.reps(at: 50, matching: s(50, 40, 0)), 40)
    }

    func testNoSuggestionForBodyweight() {
        XCTAssertNil(Strength.reps(at: 0, matching: s(185, 8)))
        XCTAssertNil(Strength.reps(at: 25, matching: s(0, 8)))
    }

    func testRecordIsTheBestSetTodayThatBeatsHistory() {
        let prior = [s(185, 8), s(185, 7)]
        XCTAssertEqual(Strength.recordIndex(today: [s(185, 9), s(190, 9), s(185, 8)], prior: prior), 1)
        XCTAssertNil(Strength.recordIndex(today: [s(185, 8)], prior: prior), "matching isn't beating")
        XCTAssertNil(Strength.recordIndex(today: [s(300, 5, warm: true)], prior: prior))
        XCTAssertNil(Strength.recordIndex(today: [s(185, 8)], prior: []), "first time isn't a record")
    }
}

final class RestAdjustTests: XCTestCase {
    func testAddAndRemove() {
        XCTAssertEqual(Rest.adjustedTarget(120, elapsed: 30, by: 15), 135)
        XCTAssertEqual(Rest.adjustedTarget(120, elapsed: 30, by: -15), 105)
        XCTAssertEqual(Rest.adjustedTarget(10, elapsed: 5, by: -15), 0)
    }

    func testAddingAfterTheRestIsOverCountsFromNow() {
        XCTAssertEqual(Rest.adjustedTarget(120, elapsed: 200, by: 15), 215)
    }
}

final class NumberEntryTests: XCTestCase {
    private func weight(_ value: Double) -> NumberEntry {
        NumberEntry(value: value, allowsDecimal: true, maximum: 2000)
    }

    func testFirstDigitReplacesTheOldNumber() {
        var entry = weight(185)
        XCTAssertEqual(entry.text, "185")
        entry.type(digit: 2)
        entry.type(digit: 0)
        entry.type(digit: 5)
        XCTAssertEqual(entry.value, 205)
    }

    func testDeleteAlwaysRemovesTheLastDigit() {
        var entry = weight(185)
        entry.deleteLast()
        XCTAssertEqual(entry.text, "18")
        entry.type(digit: 0)
        XCTAssertEqual(entry.value, 180)
    }

    func testDecimals() {
        var entry = weight(0)
        entry.typeDecimalPoint()
        XCTAssertEqual(entry.text, "0.")
        entry.type(digit: 2)
        entry.type(digit: 5)
        XCTAssertFalse(entry.type(digit: 5), "two decimals at most")
        XCTAssertFalse(entry.typeDecimalPoint())
        XCTAssertEqual(entry.value, 0.25)
    }

    func testLimits() {
        var reps = NumberEntry(value: 8, allowsDecimal: false, maximum: 100)
        XCTAssertFalse(reps.typeDecimalPoint())
        reps.type(digit: 1)
        reps.type(digit: 2)
        XCTAssertFalse(reps.type(digit: 0), "120 is over the limit")
        XCTAssertEqual(reps.value, 12)
    }

    func testNoLeadingZeros() {
        var entry = weight(0)
        entry.type(digit: 0)
        entry.type(digit: 5)
        XCTAssertEqual(entry.text, "5")
    }
}

final class WeightScaleTests: XCTestCase {
    func testGrid() {
        let values = WeightScale.values(increment: 5)
        XCTAssertEqual(values.prefix(3), [0, 5, 10])
        XCTAssertEqual(values.last, 2000)
        XCTAssertEqual(WeightScale.values(increment: 5, including: 185), values)
    }

    func testTypedWeightBetweenStepsIsKept() {
        let values = WeightScale.values(increment: 5, including: 187)
        let index = WeightScale.nearestIndex(to: 187, in: values)
        XCTAssertEqual(Array(values[(index - 1)...(index + 1)]), [185, 187, 190])
    }
}
