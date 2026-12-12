import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SemesterReportTests {
    @Test func duration() {
        #expect(SemesterReport.duration(45) == "45 мин")
        #expect(SemesterReport.duration(180) == "3 ч")
        #expect(SemesterReport.duration(200) == "3 ч 20 мин")
    }

    @Test func fromArchive() throws {
        var a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let math = tt.subjects.first { $0.name == "Матанализ" }!, phys = tt.subjects.first { $0.name == "Физика" }!
        let today = LocalDay(year: 2026, month: 12, day: 20)
        let lessons = a.lessons(of: tt, from: LocalDay(year: 2026, month: 12, day: 8), through: today)
        for l in lessons {
            a.attendance.append(.init(occurrenceID: l.id, status: l.subject.id == phys.id ? .present : .absent))
        }
        a.grades += [Grade(subjectID: math.id, value: 4, day: today), Grade(subjectID: phys.id, value: 3, day: today)]
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let wed = try #require(LocalDay(year: 2026, month: 12, day: 16).date(calendar: cal))
        a.focus.append(FocusSession(title: "Физика", subjectID: phys.id, start: wed, plannedMinutes: 50, minutes: 50))
        a.tasks.append(.init(id: UUID(), title: "Лаба", subjectID: phys.id, isDone: true, createdAt: wed, completedAt: wed))

        let r = try #require(a.semesterReport(today: today, calendar: cal))
        #expect(r.title == "Итоги: \(tt.name)")
        #expect(r.rows.map(\.name) == ["Матанализ", "Физика"])
        let m = r.rows[0], p = r.rows[1]
        #expect(m.attendancePercent == 0 && m.grades.averageText == "4,5")
        #expect(p.attendancePercent == 100 && p.focusMinutes == 50 && p.tasksDone == 1)
        #expect(p.caption == "посещаемость 100% · средний 3 → 3 · задач 1 · фокус 50 мин")
        #expect(r.tasksDone == 1 && r.focusMinutes == 50)
        #expect(r.lessonsAttended == 2 && r.lessonsMarked == 3)
        #expect(r.summaryLine == "Пары: 2 из 3 (67%) · Задач: 1 · Фокус: 50 мин · Средний: 4")
        #expect(r.highlights == [
            "Лучше всего: Матанализ (средний 4,5)",
            "Больше всего фокуса: Физика, 50 мин",
            "Без пропусков: Физика",
            "Подтянуть: Матанализ, Физика",
        ])
        #expect(r.text.contains("Физика: посещаемость 100%"))
    }
}
