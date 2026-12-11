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

@Suite struct SpokenDeadlinesTests {
    @Test func spoken() {
        let today = LocalDay(year: 2026, month: 12, day: 11)
        let items = [
            HomeworkItem(id: UUID(), title: "Реферат", dueDay: today.adding(days: -1)),
            HomeworkItem(id: UUID(), title: "Лаба 3", dueDay: today.adding(days: 1)),
        ]
        let d = TodayDigest.make(today: today, now: TimeOfDay(hour: 12, minute: 0), lessonsAhead: [], openTasks: items)
        let exams = [UpcomingExams.Entry(id: UUID(), title: "Зачёт по физике", day: today.adding(days: 5), daysLeft: 5)]
        #expect(d.spokenDeadlines(exams: exams) == "Просрочено: Реферат. Завтра: Лаба 3. Зачёт по физике — через 5 дней.")
        let empty = TodayDigest.make(today: today, now: TimeOfDay(hour: 12, minute: 0), lessonsAhead: [], openTasks: [])
        #expect(empty.spokenDeadlines() == "Срочного ничего нет.")
    }
}

@Suite struct SnapshotExamsTests {
    @Test func fromSnapshot() {
        let today = LocalDay(year: 2026, month: 12, day: 11)
        let snap = WidgetSnapshot(generatedAt: Date(), timetableName: nil, scheduleEnabled: true, lessons: [], tasks: [
            .init(id: UUID(), title: "Лаба", due: today),
            .init(id: UUID(), title: "Экзамен по матану", due: today.adding(days: 40)),
        ])
        #expect(snap.exams(today: today).map(\.daysLeft) == [40])
        #expect(snap.exams(today: today, horizon: 30).isEmpty)
    }
}
