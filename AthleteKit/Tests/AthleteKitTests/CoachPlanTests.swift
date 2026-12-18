import XCTest
@testable import AthleteKit

/// Exact `GET /api/plan` output of the companion server for its sample plan (contract fixture).
private let serverJSON = #"""
{"rev": 3, "plan": {"note": "Week of Dec 21", "templates": [{"key": "mon-full-upper", "name": "Mon \u00b7 Full Upper", "items": [{"exercise": "Incline Bench Press", "sets": 3, "rep_min": 6, "rep_max": 8, "rest_seconds": 180, "target": {"weight": 165, "reps": 7, "rir": 1, "note": ""}}, {"exercise": "Pull-up", "sets": 2, "rep_min": 12, "rep_max": 20, "rest_seconds": 120, "target": {"weight": 0, "reps": 17, "rir": 1, "note": "BW, both sets near 1 RIR"}}, {"exercise": "Rear Delt Fly", "sets": 2, "rep_min": 12, "rep_max": 15, "rest_seconds": 60, "target": null}]}, {"key": "fri-upper-b", "name": "Fri \u00b7 Upper B + Knee", "items": [{"exercise": "Smith Incline Press", "sets": 3, "rep_min": 8, "rep_max": 10, "rest_seconds": 150, "target": {"weight": 125, "reps": null, "rir": null, "note": "start 125-130, don't test above"}}]}]}, "published_at": 1797640000000}
"""#

final class CoachPlanTests: XCTestCase {
    func testDecodesServerPlan() throws {
        let r = try CoachPlanResponse.decode(Data(serverJSON.utf8))
        XCTAssertEqual(r.rev, 3)
        let plan = try XCTUnwrap(r.plan)
        XCTAssertEqual(plan.templates.map(\.key), ["mon-full-upper", "fri-upper-b"])
        XCTAssertEqual(plan.templates[0].name, "Mon · Full Upper")
        let incline = plan.templates[0].items[0]
        XCTAssertEqual([incline.sets, incline.repMin, incline.repMax, incline.restSeconds], [3, 6, 8, 180])
        XCTAssertEqual(incline.target, CoachTarget(weight: 165, reps: 7, rir: 1))
        XCTAssertNil(plan.templates[0].items[2].target)
        XCTAssertEqual(plan.templates[1].items[0].target?.reps, nil)
    }

    func testEmptyPlan() throws {
        let r = try CoachPlanResponse.decode(Data(#"{"rev": 0, "plan": null, "published_at": null}"#.utf8))
        XCTAssertEqual(r.rev, 0)
        XCTAssertNil(r.plan)
    }

    func testTargetText() {
        XCTAssertEqual(Format.coachTarget(weight: 165, reps: 7, rir: 1, note: ""), "Coach: 165×7 @1")
        XCTAssertEqual(Format.coachTarget(weight: 0, reps: 17, rir: 1, note: "both sets"), "Coach: BW×17 @1 · both sets")
        XCTAssertEqual(Format.coachTarget(weight: 125, reps: nil, rir: nil, note: "start 125-130"), "Coach: 125 · start 125-130")
        XCTAssertEqual(Format.coachTarget(weight: 187.5, reps: 5, rir: 5, note: ""), "Coach: 187.5×5 @5+")
        XCTAssertEqual(Format.coachTarget(weight: nil, reps: 12, rir: nil, note: ""), "Coach: ×12")
        XCTAssertEqual(Format.coachTarget(weight: nil, reps: nil, rir: nil, note: " Smith: 130 "), "Coach: Smith: 130")
        XCTAssertNil(Format.coachTarget(weight: nil, reps: nil, rir: 2, note: "  "))
    }

    func testExerciseKey() {
        XCTAssertEqual(ExerciseName.key("  incline  bench Press "), ExerciseName.key("Incline Bench Press"))
        XCTAssertNotEqual(ExerciseName.key("Incline Bench"), ExerciseName.key("Incline Bench Press"))
    }
}
