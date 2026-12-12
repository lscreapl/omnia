import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubjectAskTests {
    @Test func contextKeepsOrderSkipsEmptyAndTrims() {
        let long = String(repeating: "а", count: 10_000)
        let ctx = SubjectAsk.context([
            .init(title: "Пара 12.11", text: "Производная — предел"),
            .init(title: "Пусто", text: "  "),
            .init(title: "Запись «Лекция 5»", text: long),
        ])
        #expect(ctx.hasPrefix("## Пара 12.11\nПроизводная — предел\n\n## Запись «Лекция 5»\n"))
        #expect(!ctx.contains("Пусто"))
        #expect(ctx.hasSuffix("…") && ctx.count < 6_200)
    }

    @Test func contextStopsAtLimit() {
        let sources = (1...10).map { SubjectAsk.Source(title: "Пара \($0)", text: String(repeating: "x", count: 3_000)) }
        let ctx = SubjectAsk.context(sources, limit: 7_000)
        #expect(ctx.contains("Пара 2") && !ctx.contains("Пара 4"))
        #expect(ctx.count <= 7_100)
    }

    @Test func requestAndTexts() {
        #expect(SubjectAsk.request(question: " Что такое ряд? ", context: "").hasSuffix("Вопрос: Что такое ряд?"))
        #expect(SubjectAsk.cardsText([Flashcard(front: "a", back: "b")]) == "a — b")
        let t = [ExamTicket(number: 1, title: "Ряд", answer: "сумма"), ExamTicket(number: 2, title: "Предел")]
        #expect(SubjectAsk.ticketsText(t) == "1. Ряд:\nсумма\n2. Предел")
    }
}

@Suite struct ArchiveAskSourcesTests {
    @Test func collectsNotesCardsAndTickets() throws {
        var a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let math = tt.subjects[0]
        let monday = LocalDay(year: 2026, month: 12, day: 14)
        var occ = try #require(ScheduleEngine.resolve(tt, stored: [], from: monday, through: monday).first).occurrence
        occ.note = "Ряды Тейлора"
        a.occurrences.append(occ)
        a.tasks[2].subjectID = math.id
        let sources = a.askSources(subjectID: math.id, today: monday)
        #expect(sources.map(\.title) == ["Пара 14.12", "Карточки", "Билеты: Домашка"])
        #expect(sources[0].text == "Ряды Тейлора" && sources[1].text == "sin' x — cos x")
        #expect(a.askSources(subjectID: tt.subjects[1].id, today: monday).isEmpty)
    }
}

@Suite struct LectureCardsTests {
    @Test func parsesNumberedBoldLinesAndSkipsKnown() {
        let reply = """
        Вот карточки:
        1. **Что такое предел?** — Число, к которому стремится функция
        2. Производная sin x — cos x
        - Производная sin x — cos x
        3. Без разделителя
        """
        let cards = LectureCards.parse(reply, existing: [Flashcard(front: "что такое предел?", back: "x")])
        #expect(cards.map(\.front) == ["Производная sin x"])
        #expect(cards.first?.back == "cos x")
    }

    @Test func requestTrimsLongTranscript() {
        let r = LectureCards.request(transcript: String(repeating: "а", count: 20_000), summary: "Кратко", limit: 1_000)
        #expect(r.hasPrefix("Сводка:\nКратко\n\nТекст лекции:\n") && r.hasSuffix("…") && r.count < 1_100)
    }
}

@Suite struct TaskBreakdownTests {
    @Test func parsesListDropsHeadingsAndKnownSteps() {
        let reply = "Шаги:\n1. **Прочитать** условие.\n2) Найти формулы\n- Найти формулы\n3. Решить №1"
        #expect(TaskBreakdown.parse(reply, existing: [Subtask(title: "решить №1")]) == ["Прочитать условие", "Найти формулы"])
    }

    @Test func requestSkipsEmptyParts() {
        #expect(TaskBreakdown.request(title: "Курсовая", notes: " ", subject: "Физика", due: nil) == "Задача: Курсовая\nПредмет: Физика")
    }
}
