import Foundation
import Testing
@testable import OmniaDomain

@Suite struct FlashcardsTests {
    let today = LocalDay(year: 2026, month: 12, day: 12)

    @Test func parse() {
        let cards = Flashcards.parse("Производная sin x — cos x\nкот: cat\n\nбез ответа\nH2O - вода")
        #expect(cards.map(\.front) == ["Производная sin x", "кот", "H2O"])
        #expect(cards.map(\.back) == ["cos x", "cat", "вода"])
        #expect(Flashcards.parse("Контрольная: принести калькулятор\nатом — частица", dashesOnly: true).map(\.front) == ["атом"])
    }

    @Test func exportRoundTrip() {
        let cards = Flashcards.parse("кот\tcat\ndog;собака")
        #expect(cards.map(\.back) == ["cat", "собака"])
        #expect(Flashcards.parse(Flashcards.export(cards)).map(\.front) == ["кот", "dog"])
    }

    @Test func leitner() {
        var c = Flashcard(front: "a", back: "b")
        #expect(c.isDue(today: today))
        c = c.answered(knew: true, today: today)
        #expect(c.box == 1 && c.due == today.adding(days: 1) && !c.isDue(today: today))
        c = c.answered(knew: true, today: today.adding(days: 1))
        #expect(c.box == 2 && c.due == today.adding(days: 4))
        c = c.answered(knew: false, today: today.adding(days: 4))
        #expect(c.box == 1 && c.due == today.adding(days: 5))
    }

    @Test func sessionAndCaption() {
        let a = Flashcard(front: "a", back: "1", box: 3, due: today.adding(days: -1))
        let b = Flashcard(front: "b", back: "2")
        let c = Flashcard(front: "c", back: "3", box: 2, due: today.adding(days: 2))
        #expect(Flashcards.session([a, b, c], today: today).map(\.front) == ["b", "a"])
        #expect(Flashcards.caption([a, b, c], today: today) == "3 карточки · 2 к повторению")
        #expect(Flashcards.caption([c], today: today) == "1 карточка · всё повторено")
    }

    @Test func morning() {
        let a = Flashcard(front: "a", back: "1", box: 1, due: today.adding(days: 1))
        let lines = Flashcards.morningLines([a], today: today, days: 3)
        #expect(lines[today] == nil)
        #expect(lines[today.adding(days: 1)] == "Карточки: 1 к повторению")
        #expect(lines.count == 2)
    }
}
