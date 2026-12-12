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
