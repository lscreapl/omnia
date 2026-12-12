import Foundation
import Testing
@testable import OmniaDomain

@Suite struct CardsWidgetInfoTests {
    @Test func countsTodayAndTomorrow() throws {
        let today = LocalDay(year: 2026, month: 12, day: 14)
        let math = Subject(name: "Математика", colorHex: "#FF0000")
        let cards: [UUID: [Flashcard]] = [math.id: [
            Flashcard(front: "new", back: "a"),
            Flashcard(front: "late", back: "b", box: 2, due: today.adding(days: -3)),
            Flashcard(front: "tomorrow", back: "c", box: 1, due: today.adding(days: 1)),
            Flashcard(front: "later", back: "d", box: 3, due: today.adding(days: 5)),
        ]]
        let info = try #require(WidgetSnapshot.CardsInfo.make(subjects: [math], cards: cards, today: today))
        #expect(info.dueToday == 2 && info.dueTomorrow == 3)
        #expect(info.dueCount(on: today.adding(days: 1)) == 3 && info.dueCount(on: today.adding(days: 2)) == nil)
        #expect(info.lines(on: today).map(\.front).sorted() == ["late", "new"])
        #expect(info.lines(on: today.adding(days: 1)).last?.front == "tomorrow")
        #expect(WidgetSnapshot.CardsInfo.make(subjects: [math], cards: [:], today: today) == nil)
    }
}
