import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ExamTicketsTests {
    @Test func makeAndProgress() {
        var t = ExamTickets.make(from: "1. Пределы\n2. Производная\n3) Интеграл")
        #expect(t.map(\.number) == [1, 2, 3])
        #expect(t.map(\.title) == ["Пределы", "Производная", "Интеграл"])
        t[0].state = .known
        t[1].state = .review
        #expect(ExamTickets.progress(t)! == (1, 3))
        #expect(ExamTickets.caption(t) == "выучено 1 из 3 · повторить 1")
        #expect(ExamTickets.caption([]) == nil)
    }

    @Test func drillOrder() {
        var t = ExamTickets.make(from: "a\nb\nc")
        t[0].state = .known
        t[1].state = .review
        // Only "c" is new: it comes first whatever the seed.
        #expect(ExamTickets.next(t, after: nil, seed: 7)?.title == "c")
        t[2].state = .known
        #expect(ExamTickets.next(t, after: t[1].id, seed: 3)?.title == "b") // the only one left
        t[1].state = .known
        #expect(ExamTickets.next(t, after: nil, seed: 0) == nil)
        let two = ExamTickets.make(from: "x\ny")
        #expect(ExamTickets.next(two, after: two[0].id, seed: 0)?.title == "y")
    }

    @Test func pace() {
        let t = ExamTickets.make(from: (1...30).map { "q\($0)" }.joined(separator: "\n"))
        let today = LocalDay(year: 2026, month: 12, day: 12)
        #expect(ExamTickets.perDay(t, today: today, examDay: today.adding(days: 7)) == 5)
        #expect(ExamTickets.perDay(t, today: today, examDay: today) == 30)
    }

    @Test func morning() throws {
        let t = ExamTickets.make(from: (1...12).map { "q\($0)" }.joined(separator: "\n"))
        let today = LocalDay(year: 2026, month: 12, day: 12)
        let lines = ExamTickets.morningLines(examTitle: "Зачёт", tickets: t, examDay: today.adding(days: 3), today: today)
        #expect(lines.count == 3)
        #expect(lines[today] == "Билеты «Зачёт»: 4 на сегодня")
        #expect(lines[today.adding(days: 2)] == "Билеты «Зачёт»: 12 на сегодня")
        let s = ReminderSettings(morningEnabled: true)
        let now = try #require(today.date(at: TimeOfDay(hour: 6)))
        let planned = ReminderPlanner.plan(lessons: [], homework: [HomeworkItem(id: UUID(), title: "x", dueDay: today)],
                                           settings: s, now: now, morningExtras: [today: [lines[today]!]])
        #expect(planned.first?.body.contains("Билеты «Зачёт»: 4 на сегодня") == true)
    }

    @Test func candidate() {
        let today = LocalDay(year: 2026, month: 12, day: 12)
        let a = UpcomingExams.Entry(id: UUID(), title: "Зачёт", day: today.adding(days: 3), daysLeft: 3)
        let b = UpcomingExams.Entry(id: UUID(), title: "Экзамен", day: today.adding(days: 9), daysLeft: 9)
        var learned = ExamTickets.make(from: "q")
        learned[0].state = .known
        let map: [UUID: [ExamTicket]] = [a.id: learned, b.id: ExamTickets.make(from: "x\ny")]
        let c = ExamTickets.drillCandidate([b, a]) { map[$0] ?? [] }
        #expect(c?.exam.id == b.id && c?.left == 2)
        #expect(ExamTickets.drillCandidate([a]) { map[$0] ?? [] } == nil)
    }
}

@Suite struct TicketAnswersTests {
    @Test func parsesHeadingsAndKeepsNumberedListsInside() {
        let text = """
        Вот ответы:
        ### 1
        Производная — предел отношения.
        1. Геометрический смысл
        2. Физический смысл
        ### 2. Интеграл
        Первообразная функции.
        **3.**
        Ряд Тейлора.
        Билет 4
        """
        let a = TicketAnswers.parse(text)
        #expect(a[1]?.contains("2. Физический смысл") == true)
        #expect(a[2] == "Первообразная функции.")
        #expect(a[3] == "Ряд Тейлора.")
        #expect(a[4] == nil && a.count == 3)
    }

    @Test func applyKeepsExistingAndMakesCardsOnce() {
        let t = [ExamTicket(number: 1, title: "Производная"), ExamTicket(number: 2, title: "Интеграл", answer: "своё")]
        let filled = TicketAnswers.apply([1: "предел", 2: "ИИ"], to: t)
        #expect(filled[0].answer == "предел" && filled[1].answer == "своё")
        let cards = TicketAnswers.flashcards(filled, existing: [Flashcard(front: "интеграл", back: "x")])
        #expect(cards.map(\.front) == ["Производная"] && cards[0].back == "предел")
        #expect(TicketAnswers.request(t) == "1. Производная\n2. Интеграл")
    }

    @Test func oldTicketsDecodeWithoutAnswer() throws {
        let json = #"{"id":"8C1D7F0A-0000-4000-8000-000000000001","number":1,"title":"A","state":"new"}"#
        let t = try JSONDecoder().decode(ExamTicket.self, from: Data(json.utf8))
        #expect(t.answer == nil)
    }
}

@Suite struct TicketCheckTests {
    @Test func parsesMarkAndFeedback() {
        let v = TicketCheck.parse("**Оценка: 4**\nОпределение верное.\nНе сказано про геометрический смысл.")
        #expect(v.mark == 4 && v.suggestedState == .known)
        #expect(v.feedback == "Определение верное.\nНе сказано про геометрический смысл.")
        let low = TicketCheck.parse("Оценка — 3 из 5\nМало.")
        #expect(low.mark == 3 && low.suggestedState == .review)
        #expect(TicketCheck.parse("Хорошо").mark == nil)
    }

    @Test func requestIncludesOutlineWhenPresent() {
        let t = ExamTicket(number: 2, title: "Интеграл", answer: "Первообразная")
        let r = TicketCheck.request(ticket: t, transcript: "это площадь")
        #expect(r.contains("План ответа:\nПервообразная") && r.hasSuffix("Ответ студента:\nэто площадь"))
        #expect(!TicketCheck.request(ticket: ExamTicket(number: 1, title: "A"), transcript: "x").contains("План"))
    }
}
