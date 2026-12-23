import XCTest
@testable import AthleteKit

final class TodayPickTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        return c
    }()

    /// Wednesday, December 23, 2026, 5 PM.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 17))! }

    private func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now)! }

    private func suggest(_ candidates: [TodayPick.Candidate], weekday: Int = 4) -> TodayPick? {
        TodayPick.suggest(candidates, weekday: weekday, now: now, calendar: calendar)
    }

    func testFindsDaysInNames() {
        XCTAssertEqual(TodayPick.weekdays(in: "Mon · Full Upper"), [2])
        XCTAssertEqual(TodayPick.weekdays(in: "wed-leg-pull"), [4])
        XCTAssertEqual(TodayPick.weekdays(in: "Push MON/Thurs"), [2, 5])
        XCTAssertEqual(TodayPick.weekdays(in: "Sunday, Saturday"), [1, 7])
        XCTAssertEqual(TodayPick.weekdays(in: "Monster Friends Upper A"), [], "only whole words")
    }

    func testCoachKeyIsUsedWhenTheNameHasNoDay() {
        XCTAssertEqual(TodayPick.Candidate(id: UUID(), name: "Leg Pull", coachKey: "wed-leg-pull").weekdays, [4])
        XCTAssertEqual(TodayPick.Candidate(id: UUID(), name: "Thu · Leg Pull", coachKey: "wed-leg-pull").weekdays, [5])
    }

    func testPicksTheCoachsWorkoutForToday() {
        let own = TodayPick.Candidate(id: UUID(), name: "Wednesday run")
        let mon = TodayPick.Candidate(id: UUID(), name: "Mon · Full Upper", coachKey: "mon")
        let wed = TodayPick.Candidate(id: UUID(), name: "Wed · Leg Pull", coachKey: "wed")
        XCTAssertEqual(suggest([own, mon, wed]), .planned(wed.id))
        XCTAssertEqual(suggest([own, mon, wed], weekday: 2), .planned(mon.id))
        XCTAssertEqual(suggest([own]), .planned(own.id), "own templates count when the coach names no days")
    }

    func testDayWithoutAPlanPointsToTheNextOne() {
        let mon = TodayPick.Candidate(id: UUID(), name: "Mon · Full Upper", coachKey: "mon")
        let fri = TodayPick.Candidate(id: UUID(), name: "Fri · Upper B", coachKey: "fri")
        XCTAssertEqual(suggest([mon, fri]), .nothingPlanned(next: .init(id: fri.id, weekday: 6)))
        XCTAssertEqual(suggest([mon, fri], weekday: 7), .nothingPlanned(next: .init(id: mon.id, weekday: 2)), "wraps around the week")
    }

    func testDoneToday() {
        let wed = TodayPick.Candidate(id: UUID(), name: "Wed · Leg Pull", coachKey: "wed", workouts: [daysAgo(7), daysAgo(0)])
        let fri = TodayPick.Candidate(id: UUID(), name: "Fri · Upper B", coachKey: "fri")
        XCTAssertEqual(suggest([wed, fri]), .done(wed.id, next: .init(id: fri.id, weekday: 6)))
        let second = TodayPick.Candidate(id: UUID(), name: "Wed · Core", coachKey: "wed-2")
        XCTAssertEqual(suggest([wed, second, fri]), .planned(second.id), "two workouts on one day")
    }

    func testLastWeeksWorkoutDoesNotCountAsDone() {
        let wed = TodayPick.Candidate(id: UUID(), name: "Wed · Leg Pull", coachKey: "wed", workouts: [daysAgo(7)])
        XCTAssertEqual(suggest([wed]), .planned(wed.id))
    }

    func testFallsBackToHabit() {
        let lower = TodayPick.Candidate(id: UUID(), name: "Lower A", workouts: [daysAgo(7), daysAgo(14)])
        let upper = TodayPick.Candidate(id: UUID(), name: "Upper A", workouts: [daysAgo(21), daysAgo(1), daysAgo(8)])
        XCTAssertEqual(suggest([upper, lower]), .usual(lower.id))
        XCTAssertNil(suggest([upper]), "once on this weekday isn't a habit")
        XCTAssertNil(suggest([]))

        let old = TodayPick.Candidate(id: UUID(), name: "Old", workouts: [daysAgo(35), daysAgo(42)])
        XCTAssertNil(suggest([old]), "too long ago")

        var done = lower
        done.workouts.append(daysAgo(0))
        XCTAssertEqual(suggest([upper, done]), .done(lower.id, next: nil))
    }

    func testHabitTieGoesToTheMostRecent() {
        let a = TodayPick.Candidate(id: UUID(), name: "A", workouts: [daysAgo(7), daysAgo(21)])
        let b = TodayPick.Candidate(id: UUID(), name: "B", workouts: [daysAgo(14), daysAgo(28)])
        XCTAssertEqual(suggest([b, a]), .usual(a.id))
    }
}
