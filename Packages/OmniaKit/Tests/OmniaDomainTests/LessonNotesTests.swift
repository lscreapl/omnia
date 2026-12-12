import Foundation
import Testing
@testable import OmniaDomain

@Suite struct LessonNotesTests {
    @Test func composesText() {
        let n = LessonNotes(subject: "Матанализ", day: LocalDay(year: 2026, month: 12, day: 7), time: "09:00–10:30",
                            room: "204", teacher: "", note: "Контрольная в пятницу",
                            homework: [("№214", true), ("№215", false)], grade: 5,
                            recordings: [("Лекция", "Пределы"), ("Пустая", "")], photoCount: 2)
        #expect(n.title == "Матанализ — пн, 07.12")
        #expect(n.subtitle == "09:00–10:30 · ауд. 204")
        #expect(n.sections.map(\.heading) == ["Заметка", "Домашка", "Оценка", "Запись: Лекция", "Фото"])
        #expect(n.text.contains("☑ №214\n☐ №215"))
        #expect(n.text.contains("Фото\n2 снимка"))
        #expect(n.fileName == "Матанализ_2026-12-07")
    }

    @Test func emptyLesson() {
        let n = LessonNotes(subject: "A/B", day: LocalDay(year: 2026, month: 1, day: 2), time: "")
        #expect(n.isEmpty)
        #expect(n.text == "A/B — пт, 02.01")
        #expect(n.fileName == "A_B_2026-01-02")
    }
}
