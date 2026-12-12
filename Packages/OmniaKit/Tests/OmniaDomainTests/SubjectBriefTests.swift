import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubjectBriefTests {
    @Test func spoken() throws {
        let a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let phys = try #require(tt.subjects.first { $0.name == "Физика" })
        let today = LocalDay(year: 2026, month: 12, day: 15) // Tuesday
        let next = try #require(a.lessons(of: tt, from: today, through: today.adding(days: 7)).first { $0.subject.id == phys.id })
        let text = SubjectBrief.spoken(
            subject: phys, today: today, now: TimeOfDay(hour: 9), nextLesson: next,
            openTasks: [("Лаба 3", today.adding(days: 3)), ("Задача 5", today.adding(days: 1))],
            grades: GradeSummary([Grade(subjectID: phys.id, value: 5, day: today), Grade(subjectID: phys.id, value: 4, day: today)]),
            attendance: AttendanceStats(subjectID: phys.id, total: 10, present: 9, late: 0, absent: 1, excused: 0, unmarked: 0))
        #expect(text == "Физика. Следующая пара завтра в 10:40, аудитория 204. Задано: Задача 5 (на завтра); Лаба 3 (к 18.12). Средний 4,5, выходит «5». Посещаемость 90%.")
        let empty = SubjectBrief.spoken(subject: phys, today: today, now: TimeOfDay(hour: 9), nextLesson: nil, openTasks: [],
                                        grades: GradeSummary([]), attendance: nil)
        #expect(empty == "Физика. Пар в ближайшие две недели нет. Ничего не задано.")
    }
}
