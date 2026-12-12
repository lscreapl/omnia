import Foundation
import Testing
@testable import OmniaDomain

@Suite struct WeekReviewTests {
    @Test func weekendSummary() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        let sat = mon.adding(days: 5)
        let past = ScheduleEngine.resolve(f.tt, stored: [], from: mon, through: sat)
        let upcoming = ScheduleEngine.resolve(f.tt, stored: [], from: sat, through: sat.adding(days: 10))
        var marks: [UUID: AttendanceStatus] = [:]
        for (i, l) in past.enumerated() { marks[l.id] = i == 0 ? .absent : .present }
        let r = WeekReview.make(today: sat, pastLessons: past, marks: marks, upcomingLessons: upcoming,
                                completedAt: [sat, mon, mon.adding(days: -10)], openDue: [mon.adding(days: 8), mon.adding(days: 30)], atRisk: ["Физика"], focusMinutes: 95)
        #expect(r.nextWeekStart == mon.adding(days: 7))
        #expect(r.tasksDone == 2)
        #expect(r.missed == 1)
        #expect(r.attended == past.filter { $0.occurrence.status == .scheduled }.count - 1)
        #expect(r.nextWeekDue == 1)
        #expect(r.nextWeekLessons > 0)
        #expect(r.lines.first == "Сделано за неделю: 2 задачи")
        #expect(r.lines[1] == "В фокусе: 1 ч 35 мин")
        #expect(r.lines.last == "Посещаемость ниже 70%: Физика")
        #expect(WeekReview.isShown(on: sat))
        #expect(!WeekReview.isShown(on: mon.adding(days: 2)))
    }
}
