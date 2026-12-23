import XCTest
@testable import AthleteKit

final class ExerciseProgressTests: XCTestCase {
    private func s(_ weight: Double, _ reps: Int, warm: Bool = false) -> SetValue {
        SetValue(weight: weight, reps: reps, isWarmup: warm)
    }

    private func workout(_ day: Double, finished: Bool = true, _ sets: SetValue...) -> PerformanceRecord {
        PerformanceRecord(sessionID: UUID(), sessionStartedAt: Date(timeIntervalSince1970: day * 86_400),
                          sessionFinished: finished, sets: sets)
    }

    func testPointsAreEachWorkoutsBestSetOldestFirst() throws {
        let today = workout(20, finished: false, s(95, 10, warm: true), s(180, 10), s(190, 5))
        let progress = try XCTUnwrap(ExerciseProgress(today: today, others: [
            workout(10, s(150, 10), s(120, 10)), workout(3, s(120, 10)), today,
        ]))
        XCTAssertEqual(progress.metric, .estimatedMax)
        XCTAssertEqual(progress.points.map { $0.value.rounded() }, [160, 200, 240])
        XCTAssertEqual(progress.points.last?.id, today.sessionID)
        XCTAssertEqual(progress.best.weight, 180)
        XCTAssertEqual(progress.changeText, "Up 40 lb since last time")
    }

    func testLaterAndUnfinishedWorkoutsDontCount() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(185, 8)), others: [
            workout(3, s(180, 8)), workout(17, s(225, 8)), workout(5, finished: false, s(300, 8)),
        ]))
        XCTAssertEqual(progress.points.count, 2)
        XCTAssertEqual(progress.records.map(\.kind), [.heaviestAndBest])
        XCTAssertEqual(progress.records.first?.detail, "Heaviest and best set yet, was 180 × 8")
    }

    func testMoreRepsAtTheSameWeightIsABestSet() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(185, 10)), others: [workout(3, s(185, 9))]))
        XCTAssertEqual(progress.records.map(\.kind), [.bestSet])
        XCTAssertEqual(progress.records.first?.detail, "Best set yet, was 185 × 9")
    }

    func testHeavierForFewRepsIsOnlyHeaviest() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(200, 1)), others: [workout(3, s(185, 9))]))
        XCTAssertEqual(progress.records.map(\.kind), [.heaviest])
        XCTAssertEqual(progress.records.first?.detail, "Heaviest yet, was 185 lb")
    }

    func testBestAndHeaviestCanBeDifferentSets() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(200, 1), s(185, 12)), others: [workout(3, s(185, 9))]))
        XCTAssertEqual(progress.records.map(\.kind), [.bestSet, .heaviest])
        XCTAssertEqual(progress.records.map(\.set.reps), [12, 1])
    }

    func testFirstTimeHasNoRecordsOrChange() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(185, 8)), others: []))
        XCTAssertEqual(progress.points.count, 1)
        XCTAssertTrue(progress.records.isEmpty)
        XCTAssertNil(progress.changeText)
    }

    func testBodyweightComparesReps() throws {
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(10, s(0, 12)), others: [
            workout(3, s(0, 11), s(0, 10)), workout(5, s(25, 8)),
        ]))
        XCTAssertEqual(progress.metric, .reps)
        XCTAssertEqual(progress.points.map(\.value), [11, 12], "weighted workouts aren't on the reps graph")
        XCTAssertEqual(progress.records.first?.detail, "Most reps yet, was 11")
        XCTAssertEqual(progress.changeText, "Up 1 rep since last time")
    }

    func testMatchingAndDropping() throws {
        let before = [workout(3, s(180, 10))]
        XCTAssertEqual(ExerciseProgress(today: workout(10, s(180, 10)), others: before)?.changeText, "Same as last time")
        let down = try XCTUnwrap(ExerciseProgress(today: workout(10, s(180, 9)), others: before))
        XCTAssertEqual(down.changeText, "Down 6 lb since last time")
        XCTAssertTrue(down.records.isEmpty)
    }

    func testOnlyWarmupsIsNothingToShow() {
        XCTAssertNil(ExerciseProgress(today: workout(10, s(95, 10, warm: true)), others: []))
    }

    func testLongHistoryKeepsTheLatestButStillChecksAllForRecords() throws {
        var others = [workout(1, s(300, 10))]
        for day in 2...30 { others.append(workout(Double(day), s(100, 10))) }
        let progress = try XCTUnwrap(ExerciseProgress(today: workout(40, s(200, 10)), others: others))
        XCTAssertEqual(progress.points.count, ExerciseProgress.graphLength)
        XCTAssertTrue(progress.records.isEmpty)
    }
}
