import XCTest
@testable import AthleteKit

final class MachinesTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)

    private func s(_ weight: Double, _ reps: Int, _ machine: String?, at minute: Double = 0, warm: Bool = false) -> SetValue {
        SetValue(weight: weight, reps: reps, rir: 2, isWarmup: warm, completedAt: t0.addingTimeInterval(minute * 60), machine: machine)
    }

    private func record(_ day: Double, _ sets: [SetValue]) -> PerformanceRecord {
        PerformanceRecord(sessionID: UUID(), sessionStartedAt: t0.addingTimeInterval(day * 86_400), sessionFinished: true, sets: sets)
    }

    func testNames() {
        XCTAssertEqual(Machines.clean("  Hammer   Strength "), "Hammer Strength")
        XCTAssertNil(Machines.clean("  "))
        XCTAssertTrue(Machines.same("hoist", "Hoist "))
        XCTAssertFalse(Machines.same(nil, "Hoist"))
        XCTAssertEqual(Machines.used(in: [s(1, 1, nil, at: 0), s(1, 1, "Hoist", at: 1), s(1, 1, "hoist", at: 2)]), ["hoist", nil])
    }

    func testLastTimeSkipsOtherMachines() {
        let records = [
            record(-10, [s(110, 12, "Hoist")]),
            record(-3, [s(140, 12, "Hammer"), s(60, 12, "Hoist", warm: true)]),
            record(-20, [s(100, 12, nil)]),
        ]
        func last(_ machine: String?) -> [Double]? {
            History.lastPerformance(in: records, excludingSession: nil, machine: machine)?.sets.map(\.weight)
        }
        XCTAssertEqual(last("Hoist"), [110], "a warm-up alone isn't last time")
        XCTAssertEqual(last("Hammer"), [140])
        XCTAssertEqual(last(nil), [100], "sets from before machines had names")
        XCTAssertNil(last("Cybex"))
    }

    func testSwitchingMidExerciseUsesTheNewMachinesNumbers() {
        let next = Machines.suggestion(on: "Hoist", today: [s(140, 12, "Hammer"), s(140, 11, "Hammer")],
                                       lastTime: [s(110, 12, "Hoist"), s(115, 9, "Hoist")], elsewhere: [], targetRepMin: 8,
                                       target: CoachTarget(weight: 145, reps: 10, rir: 1))
        XCTAssertEqual(next.weight, 110, "first set on this machine, so last time's first")
        XCTAssertEqual(next.reps, 12)
        XCTAssertNil(next.startingWeight)
    }

    func testFirstTimeOnAMachine() {
        let target = CoachTarget(weight: 145, reps: 10, rir: 1)
        let next = Machines.suggestion(on: "Hoist", today: [], lastTime: [], elsewhere: [s(140, 12, "Hammer")],
                                       targetRepMin: 8, target: target)
        XCTAssertNil(next.weight, "the coach's weight was for the other machine")
        XCTAssertEqual(next.startingWeight, 140)
        XCTAssertEqual(next.reps, 10)

        var draft = SetDraft(itemID: UUID(), loggedSets: 0, suggestion: next)
        XCTAssertEqual(draft.weight, 140)
        draft.setWeight(200)
        XCTAssertEqual(draft.reps, 10, "another machine's weight says nothing about reps here")

        let neverDone = Machines.suggestion(on: "Hoist", today: [], lastTime: [], elsewhere: [], targetRepMin: 8, target: target)
        XCTAssertEqual(neverDone.weight, 145, "no history anywhere: the coach's number")
    }

    func testRowsLineUpPerMachine() {
        let last = ["Hammer": [s(140, 12, "Hammer"), s(140, 11, "Hammer")], "Hoist": [s(110, 12, "Hoist"), s(110, 10, "Hoist")]]
        let rows = Machines.lastTimeRows(working: [s(145, 9, "Hammer"), s(115, 9, "Hoist")], planned: 2, on: "Hoist") { last[$0 ?? ""] ?? [] }
        XCTAssertEqual(rows.map { $0?.reps }, [12, 12, 10, nil])
        XCTAssertEqual(rows.map { $0?.weight }, [140, 110, 110, nil])
        XCTAssertEqual(Machines.lastTimeRows(working: [s(1, 1, nil)], planned: -1, on: nil) { _ in [] }.count, 1, "extra sets")
    }

    func testRecordsArePerMachine() {
        let prior = [s(140, 10, "Hammer"), s(110, 10, "Hoist")]
        let today = [s(140, 9, "Hammer"), s(115, 10, "Hoist"), s(300, 10, "Cybex")]
        XCTAssertEqual(Machines.recordIndexes(today: today, prior: prior), [1], "no record on a machine you've never used")
    }

    func testProgressPerMachine() throws {
        let today = record(0, [s(140, 13, "Hammer"), s(110, 11, "Hoist")])
        let others = [record(-3, [s(140, 12, "Hammer")]), record(-10, [s(110, 12, "Hoist")])]
        func progress(_ machine: String) -> ExerciseProgress? {
            ExerciseProgress(today: today.on(machine), others: others.map { $0.on(machine) })
        }
        XCTAssertEqual(try XCTUnwrap(progress("Hammer")).records.map(\.kind), [.bestSet])
        let hoist = try XCTUnwrap(progress("Hoist"))
        XCTAssertEqual(hoist.points.count, 2, "workouts on other machines aren't on the graph")
        XCTAssertTrue(hoist.records.isEmpty)
        XCTAssertNil(progress("Cybex"))
    }

    /// A Live Activity started by the build before this one is read again after the update.
    func testOlderSetsStillDecode() throws {
        let old = #"{"weight":185,"reps":8,"isWarmup":false,"completedAt":0}"#
        XCTAssertNil(try JSONDecoder().decode(SetValue.self, from: Data(old.utf8)).machine)
    }
}
