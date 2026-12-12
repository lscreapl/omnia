import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ProgressStatsTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return c
    }

    @Test func dailyAndStreak() {
        let today = LocalDay(year: 2026, month: 12, day: 12)
        func at(_ d: LocalDay) -> Date { d.date(at: TimeOfDay(hour: 12, minute: 0), calendar: calendar)! }
        let focus = [
            FocusSession(title: "a", start: at(today), plannedMinutes: 25, minutes: 25),
            FocusSession(title: "b", start: at(today.adding(days: -1)), plannedMinutes: 50, minutes: 40),
            FocusSession(title: "c", start: at(today.adding(days: -30)), plannedMinutes: 50, minutes: 50),
        ]
        let done = [today.adding(days: -2), today.adding(days: -2), today.adding(days: -5)]
        let days = ProgressStats.daily(today: today, focus: focus, completed: done, calendar: calendar)
        #expect(days.count == 7)
        #expect(days.first?.day == today.adding(days: -6))
        #expect(days.last?.focusMinutes == 25)
        #expect(days[5].focusMinutes == 40)
        #expect(days[4].tasksDone == 2)
        #expect(ProgressStats.streak(days) == 3)
        var empty = days
        empty[6] = .init(day: today, focusMinutes: 0, tasksDone: 0)
        #expect(ProgressStats.streak(empty) == 2)
    }
}
