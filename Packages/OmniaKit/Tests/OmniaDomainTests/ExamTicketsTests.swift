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
}
