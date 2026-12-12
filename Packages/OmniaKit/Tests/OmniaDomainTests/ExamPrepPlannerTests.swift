import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ExamPrepPlannerTests {
    let today = LocalDay(year: 2026, month: 12, day: 11) // Fri

    @Test func spreadsAndEndsDayBefore() {
        let exam = today.adding(days: 10)
        let plan = ExamPrepPlanner.plan(examTitle: "Зачёт по физике", examDay: exam, today: today, sessions: 4)
        #expect(plan.count == 4)
        #expect(plan.last?.day == exam.adding(days: -1))
        #expect(plan.last?.title == "Повторить всё: зачёт по физике")
        #expect(plan.first?.title == "Подготовка: зачёт по физике (1/4)")
        #expect(plan.allSatisfy { $0.day > today && $0.day < exam })
        #expect(Set(plan.map(\.day)).count == 4)
        #expect(plan.map(\.day) == plan.map(\.day).sorted())
    }

    @Test func prefersFreeDays() {
        let exam = today.adding(days: 5) // sessions in 12..15
        var busy: [LocalDay: Int] = [:]
        busy[today.adding(days: 1)] = 4
        busy[today.adding(days: 2)] = 0
        busy[today.adding(days: 3)] = 3
        let plan = ExamPrepPlanner.plan(examTitle: "Экзамен", examDay: exam, today: today, sessions: 2, lessonsPerDay: busy)
        #expect(plan.map(\.day) == [today.adding(days: 2), today.adding(days: 4)])
    }

    @Test func clampsToAvailableDays() {
        let plan = ExamPrepPlanner.plan(examTitle: "КР", examDay: today.adding(days: 2), today: today, sessions: 5)
        #expect(plan.map(\.day) == [today.adding(days: 1)])
        #expect(plan[0].title == "Подготовка: КР (1/1)")
        #expect(ExamPrepPlanner.plan(examTitle: "X", examDay: today.adding(days: 1), today: today, sessions: 3).isEmpty)
        #expect(ExamPrepPlanner.plan(examTitle: "X", examDay: today.adding(days: 1), today: today, sessions: 3, startToday: true).count == 1)
        #expect(ExamPrepPlanner.suggestedSessions(today: today, examDay: today.adding(days: 10)) == 5)
        #expect(ExamPrepPlanner.suggestedSessions(today: today, examDay: today.adding(days: 1)) == 1)
    }

    @Test func prepTasksAreNotExams() {
        let plan = ExamPrepPlanner.plan(examTitle: "Зачёт по физике", examDay: today.adding(days: 6), today: today, sessions: 3)
        #expect(plan.allSatisfy { !UpcomingExams.isExam($0.title) })
        #expect(UpcomingExams.isExam("Зачёт по физике"))
    }

    @Test func progressCountsPrepTasks() {
        let plan = ExamPrepPlanner.plan(examTitle: "Зачёт по физике", examDay: today.adding(days: 8), today: today, sessions: 3)
        var tasks = plan.map { (title: $0.title, isDone: false) }
        tasks[0].isDone = true
        tasks.append((title: "Подготовка: экзамен по химии (1/2)", isDone: true))
        let p = ExamPrepPlanner.progress(examTitle: "Зачёт по физике", tasks: tasks)
        #expect(p?.done == 1)
        #expect(p?.total == 3)
        #expect(ExamPrepPlanner.progress(examTitle: "Экзамен по истории", tasks: tasks) == nil)
    }
}
