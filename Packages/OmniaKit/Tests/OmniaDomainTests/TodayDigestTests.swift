import Foundation
import Testing
@testable import OmniaDomain

@Suite struct TodayDigestTests {
    let monday = Fixture.weekA

    func lessons(_ f: Fixture, stored: [LessonOccurrence] = [], from: LocalDay? = nil, days: Int = 14) -> [ResolvedLesson] {
        let start = from ?? monday
        return ScheduleEngine.resolve(f.tt, stored: stored, from: start, through: start.adding(days: days))
    }

    @Test func nextLessonSkipsFinishedOnes() throws {
        let f = Fixture()
        let all = lessons(f)
        let first = try #require(all.filter { $0.day == monday }.min { $0.time.start < $1.time.start })
        let d = TodayDigest.make(today: monday, now: first.time.end, lessonsAhead: all, openTasks: [])
        #expect(d.nextLesson != nil)
        #expect(d.nextLesson?.id != first.id)
        let before = TodayDigest.make(today: monday, now: TimeOfDay(hour: 0, minute: 0), lessonsAhead: all, openTasks: [])
        #expect(before.nextLesson?.id == first.id)
    }

    @Test func homeworkLinkedToNextLesson() throws {
        let f = Fixture()
        let all = lessons(f)
        let next = try #require(TodayDigest.make(today: monday, now: TimeOfDay(hour: 0, minute: 0), lessonsAhead: all, openTasks: []).nextLesson)
        let hw = HomeworkItem(id: UUID(), title: "Упр. 5", dueDay: next.day, occurrenceID: next.id)
        let other = HomeworkItem(id: UUID(), title: "Другое", dueDay: next.day.adding(days: 5))
        let d = TodayDigest.make(today: monday, now: TimeOfDay(hour: 0, minute: 0), lessonsAhead: all, openTasks: [hw, other])
        #expect(d.homeworkForNext.map(\.task.title) == ["Упр. 5"])
    }

    @Test func movedLessonMovesTheDueDay() throws {
        let f = Fixture()
        let tue = monday.adding(days: 1)
        let occ = try #require(lessons(f).first { $0.day == tue && $0.subject.id == f.chinese.id }).occurrence
        let moved = ScheduleEngine.move(occ, to: monday) // pulled to today
        let hw = HomeworkItem(id: UUID(), title: "Иероглифы", dueDay: tue, occurrenceID: occ.id)
        let d = TodayDigest.make(today: monday, now: TimeOfDay(hour: 0, minute: 0),
                                 lessonsAhead: lessons(f, stored: [moved]), openTasks: [hw])
        #expect(d.today.map(\.task.title) == ["Иероглифы"])
        #expect(d.tomorrow.isEmpty)
    }

    @Test func bucketsAndCaption() {
        let today = monday
        let tasks = [
            HomeworkItem(id: UUID(), title: "a", dueDay: today.adding(days: -2)),
            HomeworkItem(id: UUID(), title: "b", dueDay: today),
            HomeworkItem(id: UUID(), title: "c", dueDay: today),
            HomeworkItem(id: UUID(), title: "d", dueDay: today.adding(days: 1)),
            HomeworkItem(id: UUID(), title: "e", dueDay: nil),
        ]
        let d = TodayDigest.make(today: today, now: TimeOfDay(hour: 9, minute: 0), lessonsAhead: [], openTasks: tasks)
        #expect(d.overdue.count == 1)
        #expect(d.today.count == 2)
        #expect(d.tomorrow.count == 1)
        #expect(d.undatedCount == 1)
        #expect(d.urgent.map(\.task.title) == ["a", "b", "c"])
        #expect(d.tasksCaption == "1 просрочена · 2 на сегодня")

        let calm = TodayDigest.make(today: today, now: TimeOfDay(hour: 9, minute: 0), lessonsAhead: [],
                                    openTasks: [HomeworkItem(id: UUID(), title: "x", dueDay: nil)])
        #expect(calm.tasksCaption == "1 открытая")
        #expect(TodayDigest.make(today: today, now: TimeOfDay(hour: 9, minute: 0), lessonsAhead: [], openTasks: []).tasksCaption == nil)
    }

    @Test func relativeTime() {
        #expect(RelativeTimeRu.until(25) == "через 25 мин")
        #expect(RelativeTimeRu.until(80) == "через 1 ч 20 мин")
        #expect(RelativeTimeRu.until(120) == "через 2 ч")
        #expect(RelativeTimeRu.until(0) == "сейчас")
    }

    @Test func plural() {
        #expect(RussianPlural.count(1, "пара", "пары", "пар") == "1 пара")
        #expect(RussianPlural.count(3, "пара", "пары", "пар") == "3 пары")
        #expect(RussianPlural.count(11, "пара", "пары", "пар") == "11 пар")
        #expect(RussianPlural.count(22, "пара", "пары", "пар") == "22 пары")
        #expect(RussianPlural.count(25, "пара", "пары", "пар") == "25 пар")
    }
}
