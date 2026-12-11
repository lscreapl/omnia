import Foundation
import Testing
@testable import OmniaDomain

@Suite struct UpcomingExamsTests {
    @Test func detection() {
        #expect(UpcomingExams.isExam("Экзамен по матану"))
        #expect(UpcomingExams.isExam("Зачет по физре"))
        #expect(UpcomingExams.isExam("Контрольная по химии"))
        #expect(UpcomingExams.isExam("КР по алгебре"))
        #expect(!UpcomingExams.isExam("Купить хлеб"))
        #expect(!UpcomingExams.isExam("Реферат по истории"))
    }

    @Test func countdown() {
        let today = LocalDay(year: 2026, month: 12, day: 11)
        let a = UUID(), b = UUID()
        let r = UpcomingExams.find([
            (id: a, title: "Экзамен по физике", due: today.adding(days: 7)),
            (id: b, title: "Зачёт по истории", due: today.adding(days: 1)),
            (id: UUID(), title: "Зачёт без даты", due: nil),
            (id: UUID(), title: "Экзамен прошлый", due: today.adding(days: -1)),
            (id: UUID(), title: "Экзамен далёкий", due: today.adding(days: 60)),
            (id: UUID(), title: "Сдать лабу", due: today),
        ], today: today)
        #expect(r.map(\.id) == [b, a])
        #expect(r[0].countdown == "завтра")
        #expect(r[1].countdown == "через 7 дней")
        #expect(r[1].dateLabel == "Пт, 18.12")
    }
}
