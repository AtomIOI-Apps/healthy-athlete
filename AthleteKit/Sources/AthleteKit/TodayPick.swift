import Foundation

/// What the Workout tab offers when you open the app. Weekdays are `Calendar`'s: 1 = Sunday … 7 = Saturday.
public enum TodayPick: Equatable, Sendable {
    /// Planned for today and not done yet.
    case planned(UUID)
    /// No plan names a day, but this is what you usually do on this weekday.
    case usual(UUID)
    case done(UUID, next: Upcoming?)
    /// The plan has nothing for today.
    case nothingPlanned(next: Upcoming?)

    public struct Upcoming: Equatable, Sendable {
        public var id: UUID
        public var weekday: Int

        public init(id: UUID, weekday: Int) {
            self.id = id
            self.weekday = weekday
        }
    }

    public struct Candidate: Equatable, Sendable {
        public var id: UUID
        public var weekdays: Set<Int>
        public var isCoach: Bool
        /// Start times of finished workouts from this template.
        public var workouts: [Date]

        public init(id: UUID, name: String, coachKey: String = "", workouts: [Date] = []) {
            self.id = id
            let named = TodayPick.weekdays(in: name)
            weekdays = named.isEmpty ? TodayPick.weekdays(in: coachKey) : named
            isCoach = !coachKey.isEmpty
            self.workouts = workouts
        }
    }

    /// How far back `suggest` looks for habits.
    public static let habitDays = 28

    /// Days named in a workout's name or plan key: "Mon · Full Upper", "wed-leg-pull", "Push Mon/Thu".
    public static func weekdays(in text: String) -> Set<Int> {
        Set(text.lowercased().split { !$0.isLetter }.compactMap { days[String($0)] })
    }

    private static let days: [String: Int] = [
        "sun": 1, "sunday": 1, "mon": 2, "monday": 2, "tue": 3, "tues": 3, "tuesday": 3,
        "wed": 4, "weds": 4, "wednesday": 4, "thu": 5, "thur": 5, "thurs": 5, "thursday": 5,
        "fri": 6, "friday": 6, "sat": 7, "saturday": 7,
    ]

    /// The coach's days win over the user's own; without either, falls back to habit.
    /// Nil when there's nothing to go on. `candidates` are in the order the app lists them.
    public static func suggest(_ candidates: [Candidate], weekday: Int, now: Date, calendar: Calendar) -> TodayPick? {
        func doneToday(_ c: Candidate) -> Bool { c.workouts.contains { calendar.isDate($0, inSameDayAs: now) } }

        let dated = candidates.filter { !$0.weekdays.isEmpty }
        let coach = dated.filter(\.isCoach)
        let schedule = coach.isEmpty ? dated : coach
        if !schedule.isEmpty {
            let next = upcoming(in: schedule, after: weekday)
            let today = schedule.filter { $0.weekdays.contains(weekday) }
            if let open = today.first(where: { !doneToday($0) }) { return .planned(open.id) }
            if let last = today.last { return .done(last.id, next: next) }
            return .nothingPlanned(next: next)
        }

        guard let usual = habit(candidates, weekday: weekday, now: now, calendar: calendar) else { return nil }
        return doneToday(usual) ? .done(usual.id, next: nil) : .usual(usual.id)
    }

    private static func upcoming(in schedule: [Candidate], after weekday: Int) -> Upcoming? {
        for ahead in 1...7 {
            let day = (weekday - 1 + ahead) % 7 + 1
            if let c = schedule.first(where: { $0.weekdays.contains(day) }) { return Upcoming(id: c.id, weekday: day) }
        }
        return nil
    }

    /// The template done most often on this weekday lately: at least twice, so one odd day isn't a habit.
    private static func habit(_ candidates: [Candidate], weekday: Int, now: Date, calendar: Calendar) -> Candidate? {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -habitDays, to: today) else { return nil }
        let counted = candidates.map { c -> (candidate: Candidate, days: Set<Date>) in
            let recent = c.workouts.filter { $0 >= start && $0 < today && calendar.component(.weekday, from: $0) == weekday }
            return (c, Set(recent.map { calendar.startOfDay(for: $0) }))
        }
        return counted.filter { $0.days.count >= 2 }.max {
            ($0.days.count, $0.days.max() ?? start) < ($1.days.count, $1.days.max() ?? start)
        }?.candidate
    }
}
