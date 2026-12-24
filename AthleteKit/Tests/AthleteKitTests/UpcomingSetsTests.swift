import XCTest
@testable import AthleteKit

final class UpcomingSetsTests: XCTestCase {
    private let lastTime = [SetValue(weight: 185, reps: 9, rir: 2), SetValue(weight: 185, reps: 8, rir: 1),
                            SetValue(weight: 185, reps: 7, rir: 1)]
    private let first = SetValue(weight: 185, reps: 10, rir: 1)
    private let warmup = SetValue(weight: 95, reps: 10, isWarmup: true)

    private func numbers(today: [SetValue], target: Int = 3, picked: [Int: SetNumbers] = [:],
                         current: SetNumbers? = nil) -> [SetNumbers] {
        UpcomingSets.numbers(today: today, targetSets: target, picked: picked, current: current) {
            Prefill.suggestion(today: $0, lastTime: lastTime, targetRepMin: 6)
        }
    }

    func testSuggestsEverySetLeft() {
        XCTAssertEqual(numbers(today: []).map(\.reps), [9, 8, 7], "last time's numbers, set by set")
        XCTAssertEqual(numbers(today: [warmup, first]).map(\.reps), [8, 7], "a warm-up doesn't use up a set")
        XCTAssertEqual(numbers(today: [first, first, first]), [])
        XCTAssertEqual(numbers(today: [first, first, first, first]), [], "extra sets")
    }

    func testPickedNumbersStay() {
        let picked = SetNumbers(weight: 200, reps: 5, rir: 0)
        XCTAssertEqual(numbers(today: [first], picked: [2: picked], current: SetNumbers(weight: 190, reps: 7, rir: 1)),
                       [SetNumbers(weight: 190, reps: 7, rir: 1), picked])
        XCTAssertEqual(numbers(today: [first, first], picked: [2: picked]), [picked], "waiting when you get there")
    }

    func testLaterSetsFollowTheOnesBefore() {
        let heavier = SetNumbers(weight: 195, reps: 6, rir: 1)
        XCTAssertEqual(numbers(today: [first], current: heavier), [heavier, heavier], "from the wheels")
        XCTAssertEqual(numbers(today: [first], target: 4, picked: [2: heavier]).map(\.weight), [185, 195, 195], "from a pick")
    }

    func testSwitchingMachines() {
        let hoist = [SetValue(weight: 110, reps: 12, rir: 2, machine: "Hoist"), SetValue(weight: 110, reps: 11, rir: 1, machine: "Hoist")]
        func upcoming(lastTime: [SetValue]) -> [SetNumbers] {
            UpcomingSets.numbers(today: [first], targetSets: 3, machine: "Hoist", picked: [:], current: nil) {
                Machines.suggestion(on: "Hoist", today: $0, lastTime: lastTime, elsewhere: [], targetRepMin: 6, target: nil)
            }
        }
        XCTAssertEqual(upcoming(lastTime: hoist).map(\.reps), [12, 11], "the new machine's sets, from its first")
        XCTAssertEqual(upcoming(lastTime: []).map(\.weight), [185, 185], "first time there: start from the other machine")
    }

    func testNumbersStayInRange() {
        let numbers = SetNumbers(weight: -5, reps: 0, rir: 9)
        XCTAssertEqual(numbers, SetNumbers(weight: 0, reps: 1, rir: RIR.max))
    }

    func testDraftStartsAtPickedNumbers() {
        let picked = SetNumbers(weight: 200, reps: 5, rir: 0)
        let draft = SetDraft(itemID: UUID(), loggedSets: 1, suggestion: picked.suggestion)
        XCTAssertEqual(draft.numbers, picked)
    }

    /// They're stored with the workout.
    func testSurvivesEncoding() throws {
        let picked = [0: SetNumbers(weight: 187.5, reps: 5, rir: 0), 2: SetNumbers(weight: 0, reps: 12, rir: 3)]
        XCTAssertEqual(try JSONDecoder().decode([Int: SetNumbers].self, from: JSONEncoder().encode(picked)), picked)
    }
}
