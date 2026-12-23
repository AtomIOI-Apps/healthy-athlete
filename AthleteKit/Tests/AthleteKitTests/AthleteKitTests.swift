import XCTest
@testable import AthleteKit

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func s(_ w: Double, _ r: Int, _ rir: Int? = 2, warm: Bool = false, at: TimeInterval = 0) -> SetValue {
    SetValue(weight: w, reps: r, rir: rir, isWarmup: warm, completedAt: t0.addingTimeInterval(at))
}

final class FormatTests: XCTestCase {
    func testWeight() {
        XCTAssertEqual(Format.weight(185), "185")
        XCTAssertEqual(Format.weight(187.5), "187.5")
        XCTAssertEqual(Format.weight(2.25), "2.25")
        XCTAssertEqual(Format.weight(0), "0")
        XCTAssertEqual(Format.weight(184.999), "185")
    }

    func testSetsLogged() {
        XCTAssertEqual(Format.setsLogged(0), "0 sets logged")
        XCTAssertEqual(Format.setsLogged(1), "1 set logged")
        XCTAssertEqual(Format.setsLogged(12), "12 sets logged")
    }

    func testSet() {
        XCTAssertEqual(Format.set(s(185, 8, 2)), "185×8 @2")
        XCTAssertEqual(Format.set(s(185, 8, 5)), "185×8 @5+")
        XCTAssertEqual(Format.set(s(185, 8, nil)), "185×8")
        XCTAssertEqual(Format.set(s(0, 12, 0)), "BW×12 @0")
    }

    func testSetsSkipsWarmups() {
        let sets = [s(95, 10, nil, warm: true), s(185, 8, 2), s(185, 7, 1)]
        XCTAssertEqual(Format.sets(sets), "185×8 @2, 185×7 @1")
        XCTAssertEqual(Format.sets(sets, includeWarmups: true), "95×10, 185×8 @2, 185×7 @1")
    }

    func testDuration() {
        XCTAssertEqual(Format.duration(5), "0:05")
        XCTAssertEqual(Format.duration(135), "2:15")
        XCTAssertEqual(Format.duration(3723), "1:02:03")
        XCTAssertEqual(Format.duration(-4), "0:00")
        XCTAssertEqual(Format.duration(59.9), "0:59")
    }

    func testVolume() {
        XCTAssertEqual(Format.volume([s(100, 10), s(45, 5, warm: true), s(0, 12)]), 1000)
    }

    func testRIRLabels() {
        XCTAssertEqual(RIR.values, [0, 1, 2, 3, 4, 5])
        XCTAssertEqual(RIR.label(0), "0")
        XCTAssertEqual(RIR.label(5), "5+")
        XCTAssertEqual(RIR.clamp(9), 5)
        XCTAssertEqual(RIR.clamp(-1), 0)
    }
}

final class HistoryTests: XCTestCase {
    func testPicksMostRecentFinishedOtherSession() {
        let current = UUID(), old = UUID(), newer = UUID(), unfinished = UUID(), empty = UUID()
        let records = [
            PerformanceRecord(sessionID: old, sessionStartedAt: t0, sessionFinished: true, sets: [s(180, 8)]),
            PerformanceRecord(sessionID: newer, sessionStartedAt: t0 + 86_400, sessionFinished: true, sets: [s(185, 8)]),
            PerformanceRecord(sessionID: empty, sessionStartedAt: t0 + 2 * 86_400, sessionFinished: true, sets: []),
            PerformanceRecord(sessionID: unfinished, sessionStartedAt: t0 + 3 * 86_400, sessionFinished: false, sets: [s(200, 8)]),
            PerformanceRecord(sessionID: current, sessionStartedAt: t0 + 4 * 86_400, sessionFinished: true, sets: [s(190, 8)]),
        ]
        XCTAssertEqual(History.lastPerformance(in: records, excludingSession: current)?.sessionID, newer)
        XCTAssertNil(History.lastPerformance(in: [], excludingSession: nil))
    }
}

final class PrefillTests: XCTestCase {
    func testNoHistoryUsesTemplateBottom() {
        let p = Prefill.suggestion(today: [], lastTime: [], targetRepMin: 6)
        XCTAssertEqual(p, SetSuggestion(weight: nil, reps: 6, rir: 2, lastTimeSameSet: nil))
    }

    func testNewExerciseStartsAtTheCoachsTarget() {
        let target = CoachTarget(weight: 325, reps: 7, rir: 3)
        let p = Prefill.suggestion(today: [], lastTime: [], targetRepMin: 5, target: target)
        XCTAssertEqual(p, SetSuggestion(weight: 325, reps: 7, rir: 3, lastTimeSameSet: nil))

        let warm = Prefill.suggestion(today: [s(135, 6, nil, warm: true)], lastTime: [], targetRepMin: 5, target: target)
        XCTAssertEqual(warm.weight, 325, "a warm-up isn't a set to copy")

        let second = Prefill.suggestion(today: [s(315, 6, 2)], lastTime: [], targetRepMin: 5, target: target)
        XCTAssertEqual(second.weight, 315, "what you actually lifted wins")
        XCTAssertEqual(second.reps, 6)
    }

    func testHistoryWinsOverTheCoachsTarget() {
        let p = Prefill.suggestion(today: [], lastTime: [s(185, 9, 2)], targetRepMin: 6,
                                   target: CoachTarget(weight: 190, reps: 8, rir: 1))
        XCTAssertEqual(p.weight, 185)
        XCTAssertEqual(p.reps, 9)
        XCTAssertEqual(p.rir, 2)
    }

    func testFirstSetCopiesLastTimeFirstWorkingSet() {
        let last = [s(95, 10, nil, warm: true), s(185, 9, 2), s(185, 8, 1)]
        let p = Prefill.suggestion(today: [], lastTime: last, targetRepMin: 6)
        XCTAssertEqual(p.weight, 185)
        XCTAssertEqual(p.reps, 9)
        XCTAssertEqual(p.rir, 2)
        XCTAssertEqual(p.lastTimeSameSet, s(185, 9, 2))
    }

    func testWarmupsTodayDontShiftPosition() {
        let last = [s(185, 9, 2), s(185, 8, 1)]
        let p = Prefill.suggestion(today: [s(95, 10, nil, warm: true)], lastTime: last, targetRepMin: 6)
        XCTAssertEqual(p.lastTimeSameSet, s(185, 9, 2))
        XCTAssertEqual(p.weight, 185)
    }

    func testSecondSetTargetsLastTimeSecondSet() {
        let last = [s(185, 9, 2), s(185, 8, 1)]
        let p = Prefill.suggestion(today: [s(185, 10, 1)], lastTime: last, targetRepMin: 6)
        XCTAssertEqual(p.weight, 185)
        XCTAssertEqual(p.reps, 8, "matches last time's set 2 at the same weight")
        XCTAssertEqual(p.rir, 1, "carries today's RIR")
        XCTAssertEqual(p.lastTimeSameSet, s(185, 8, 1))
    }

    func testWeightChangedTodayKeepsTodayWeightAndReps() {
        let last = [s(185, 9, 2), s(185, 8, 1)]
        let p = Prefill.suggestion(today: [s(195, 6, 2)], lastTime: last, targetRepMin: 6)
        XCTAssertEqual(p.weight, 195)
        XCTAssertEqual(p.reps, 6, "last time's reps were at a different weight")
    }

    func testMoreSetsThanLastTime() {
        let last = [s(185, 9, 2)]
        let p = Prefill.suggestion(today: [s(185, 9, 2), s(185, 8, 1)], lastTime: last, targetRepMin: 6)
        XCTAssertNil(p.lastTimeSameSet)
        XCTAssertEqual(p.weight, 185)
        XCTAssertEqual(p.reps, 8)
    }

    func testMissingRIRFallsBackToDefault() {
        let p = Prefill.suggestion(today: [], lastTime: [s(100, 10, nil)], targetRepMin: 6)
        XCTAssertEqual(p.rir, 2)
    }

    func testStepSnapsToIncrement() {
        XCTAssertEqual(Prefill.step(185, by: 5, up: true), 190)
        XCTAssertEqual(Prefill.step(185, by: 5, up: false), 180)
        XCTAssertEqual(Prefill.step(183, by: 5, up: true), 185)
        XCTAssertEqual(Prefill.step(183, by: 5, up: false), 180)
        XCTAssertEqual(Prefill.step(2.5, by: 5, up: false), 0)
        XCTAssertEqual(Prefill.step(0, by: 5, up: false), 0)
        XCTAssertEqual(Prefill.step(45, by: 2.5, up: true), 47.5)
    }
}

final class RestTests: XCTestCase {
    func testNoSetsNoTimer() {
        XCTAssertNil(Rest.state(lastSetAt: nil, targetSeconds: 120, now: t0))
    }

    func testCountsDownThenOver() {
        let mid = Rest.state(lastSetAt: t0, targetSeconds: 120, now: t0 + 30)!
        XCTAssertEqual(mid.elapsed, 30)
        XCTAssertEqual(mid.remaining, 90)
        XCTAssertFalse(mid.isDone)
        XCTAssertEqual(mid.progress, 0.25, accuracy: 0.0001)

        let over = Rest.state(lastSetAt: t0, targetSeconds: 120, now: t0 + 150)!
        XCTAssertEqual(over.remaining, -30)
        XCTAssertTrue(over.isDone)
        XCTAssertEqual(over.progress, 1)
    }

    func testZeroTargetMeansNoTimer() {
        let r = Rest.state(lastSetAt: t0, targetSeconds: 0, now: t0 + 10)!
        XCTAssertNil(r.target)
        XCTAssertNil(r.remaining)
        XCTAssertEqual(r.elapsed, 10)
    }

    func testClockSkewNeverNegative() {
        XCTAssertEqual(Rest.state(lastSetAt: t0 + 5, targetSeconds: 60, now: t0)!.elapsed, 0)
    }
}

final class PlanEditTests: XCTestCase {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    lazy var plan: [PlanItem] = [PlanItem(exerciseID: a), PlanItem(exerciseID: b), PlanItem(exerciseID: c)]

    func testTargetsClamp() {
        XCTAssertEqual(plan.applying(.setTargetSets(exerciseID: b, sets: 4))[1].targetSets, 4)
        XCTAssertEqual(plan.applying(.setTargetSets(exerciseID: b, sets: 0))[1].targetSets, 1)
        XCTAssertEqual(plan.applying(.setTargetSets(exerciseID: b, sets: 99))[1].targetSets, 10)
    }

    func testRepRangeOrdersAndClamps() {
        let p = plan.applying(.setRepRange(exerciseID: a, min: 12, max: 8))[0]
        XCTAssertEqual([p.repMin, p.repMax], [8, 12])
        let q = plan.applying(.setRepRange(exerciseID: a, min: 0, max: 500))[0]
        XCTAssertEqual([q.repMin, q.repMax], [1, 100])
    }

    func testRest() {
        XCTAssertEqual(plan.applying(.setRest(exerciseID: c, seconds: 180))[2].restSeconds, 180)
        XCTAssertEqual(plan.applying(.setRest(exerciseID: c, seconds: -5))[2].restSeconds, 0)
    }

    func testSwapKeepsSlotAndIgnoresDuplicates() {
        let swapped = plan.applying(.swap(exerciseID: b, to: d))
        XCTAssertEqual(swapped.map(\.exerciseID), [a, d, c])
        XCTAssertEqual(swapped[1].id, plan[1].id, "slot keeps its identity (and logged sets)")
        XCTAssertEqual(plan.applying(.swap(exerciseID: b, to: c)).map(\.exerciseID), [a, b, c])
    }

    func testAdd() {
        XCTAssertEqual(plan.applying(.add(PlanItem(exerciseID: d), after: a)).map(\.exerciseID), [a, d, b, c])
        XCTAssertEqual(plan.applying(.add(PlanItem(exerciseID: d), after: nil)).map(\.exerciseID), [a, b, c, d])
        XCTAssertEqual(plan.applying(.add(PlanItem(exerciseID: b), after: nil)).count, 3, "no duplicates")
    }

    func testRemoveAndMove() {
        XCTAssertEqual(plan.applying(.remove(exerciseID: b)).map(\.exerciseID), [a, c])
        XCTAssertEqual(plan.applying(.moveUp(exerciseID: b)).map(\.exerciseID), [b, a, c])
        XCTAssertEqual(plan.applying(.moveUp(exerciseID: a)).map(\.exerciseID), [a, b, c])
        XCTAssertEqual(plan.applying(.moveDown(exerciseID: c)).map(\.exerciseID), [a, b, c])
        XCTAssertEqual(plan.applying(.moveDown(exerciseID: a)).map(\.exerciseID), [b, a, c])
    }

    func testSameEditAppliesToSessionAndTemplateWithDifferentItemIDs() {
        let session = plan
        let template = plan.map { PlanItem(exerciseID: $0.exerciseID) } // different item ids
        let edit = PlanEdit.setTargetSets(exerciseID: b, sets: 4)
        XCTAssertEqual(session.applying(edit)[1].targetSets, 4)
        XCTAssertEqual(template.applying(edit)[1].targetSets, 4)
        XCTAssertEqual(template.applying(edit)[1].id, template[1].id, "item identity preserved")
    }
}

final class NotesTests: XCTestCase {
    func testReminderOnlyForNotesWrittenBeforeSession() {
        XCTAssertTrue(Notes.showAsReminder(note: "elbows in", writtenAt: t0, sessionStartedAt: t0 + 60))
        XCTAssertFalse(Notes.showAsReminder(note: "elbows in", writtenAt: t0 + 120, sessionStartedAt: t0 + 60))
        XCTAssertFalse(Notes.showAsReminder(note: "  ", writtenAt: t0, sessionStartedAt: t0 + 60))
        XCTAssertFalse(Notes.showAsReminder(note: "x", writtenAt: nil, sessionStartedAt: t0))
    }
}
