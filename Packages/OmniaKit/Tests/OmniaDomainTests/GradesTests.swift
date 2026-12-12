import Foundation
import Testing
@testable import OmniaDomain

@Suite struct GradesTests {
    let sid = UUID()
    let day = LocalDay(year: 2026, month: 12, day: 11)
    func g(_ v: Int, w: Int = 1) -> Grade { Grade(subjectID: sid, value: v, weight: w, day: day) }

    @Test func averageAndRounding() {
        let s = GradeSummary([g(5), g(4), g(4), g(4)])
        #expect(s.averageText == "4,25")
        #expect(s.rounded == 4)
        #expect(GradeSummary([g(4), g(5)]).rounded == 5) // 4,5 rounds up
        #expect(GradeSummary([g(3), g(4), g(4)]).averageText == "3,67")
        #expect(GradeSummary([]).average == nil)
        #expect(GradeSummary([g(5, w: 2), g(2)]).averageText == "4")
    }

    @Test func fivesNeeded() {
        let s = GradeSummary([g(4), g(4), g(4), g(3)]) // 3,75 → «4»
        #expect(s.needed(toReach: 4.5) == 6)           // (15+30)/10 = 4,5
        #expect(s.hint == "До «5»: ещё 6 пятёрок")
        #expect(GradeSummary([g(3), g(3)]).hint == "До «4»: ещё 1 пятёрка") // 11/3 = 3,67
        #expect(GradeSummary([g(5), g(5)]).hint == "Выходит «5»")
        #expect(GradeSummary([g(3)]).needed(toReach: 5) == nil)
        #expect(GradeSummary([g(5)]).needed(toReach: 4.5) == 0)
    }

    @Test func plural() {
        #expect(Grade.fivesRu(1) == "пятёрка")
        #expect(Grade.fivesRu(3) == "пятёрки")
        #expect(Grade.fivesRu(5) == "пятёрок")
        #expect(Grade.fivesRu(12) == "пятёрок")
        #expect(Grade.fivesRu(21) == "пятёрка")
    }

    @Test func weekLine() {
        var r = WeekReview(tasksDone: 0, attended: 0, missed: 0, nextWeekLessons: 0, nextWeekFirst: nil,
                           nextWeekDue: 0, nextWeekStart: day)
        r.grades = [5, 4]
        #expect(r.lines.first == "Оценки: 5, 4")
        let recent = Grade.between([g(3), Grade(subjectID: sid, value: 5, day: day.adding(days: -10))],
                                   from: day.adding(days: -6), through: day)
        #expect(recent.map(\.value) == [3])
    }

    @Test func trend() {
        let d0 = day.adding(days: -20), d1 = day.adding(days: -3)
        let gs = [Grade(subjectID: sid, value: 3, day: d0), Grade(subjectID: sid, value: 5, day: d0),
                  Grade(subjectID: sid, value: 5, day: d1, note: nil)]
        let pts = GradeTrend.running(gs)
        #expect(pts.map(\.day) == [d0, d1])
        #expect(pts.map(\.average) == [4, 13.0 / 3])
        let ch = GradeTrend.change(gs, today: day)
        #expect(ch != nil && abs(ch! - (13.0 / 3 - 4)) < 1e-9)
        #expect(GradeTrend.change([g(5)], today: day) == nil)
    }
}

@Suite struct GradeWidgetLineTests {
    @Test func weakestFirst() {
        let a = Subject(name: "Алгебра", colorHex: "#111111"), b = Subject(name: "Биология", colorHex: "#222222"),
            c = Subject(name: "Химия", colorHex: "#333333")
        let d = LocalDay(year: 2026, month: 12, day: 1)
        let grades = [
            Grade(subjectID: a.id, value: 5, day: d), Grade(subjectID: a.id, value: 4, day: d.adding(days: 1)),
            Grade(subjectID: b.id, value: 3, day: d),
        ]
        let lines = WidgetSnapshot.GradeLine.make(subjects: [a, b, c], grades: grades)
        #expect(lines.map(\.shortTitle) == ["Биология", "Алгебра"])
        #expect(lines[1].average == "4,5" && lines[1].rounded == 5 && lines[1].recent == [4, 5])
    }
}
