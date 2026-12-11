import Foundation
import Testing
@testable import OmniaDomain

@Suite struct QuickTaskParserTests {
    let today = LocalDay(year: 2026, month: 12, day: 11) // Friday
    let physics = Subject(name: "Физика")
    let chinese = Subject(name: "Китайский язык", shortName: "Кит")
    let math = Subject(name: "Математический анализ", shortName: "Матан")
    var subjects: [Subject] { [physics, chinese, math] }

    @Test func relativeDays() {
        let t = QuickTaskParser.parse("Купить тетрадь завтра", today: today)
        #expect(t.title == "Купить тетрадь")
        #expect(t.due == today.adding(days: 1))
        #expect(QuickTaskParser.parse("сдать отчёт послезавтра", today: today).due == today.adding(days: 2))
        #expect(QuickTaskParser.parse("позвонить через 3 дня", today: today).due == today.adding(days: 3))
        #expect(QuickTaskParser.parse("позвонить через неделю", today: today).due == today.adding(days: 7))
    }

    @Test func weekdaysAreAlwaysAhead() {
        let fri = QuickTaskParser.parse("Эссе к пятнице", today: today)
        #expect(fri.title == "Эссе")
        #expect(fri.due == today.adding(days: 7))
        let mon = QuickTaskParser.parse("Эссе в понедельник", today: today)
        #expect(mon.due == today.adding(days: 3))
        #expect(mon.title == "Эссе")
        #expect(QuickTaskParser.parse("встреча во вторник", today: today).title == "Встреча")
    }

    @Test func explicitDates() {
        #expect(QuickTaskParser.parse("Справка до 20.12", today: today).due == LocalDay(year: 2026, month: 12, day: 20))
        #expect(QuickTaskParser.parse("Справка 15 января", today: today).due == LocalDay(year: 2027, month: 1, day: 15))
        #expect(QuickTaskParser.parse("Справка 01.02.27", today: today).due == LocalDay(year: 2027, month: 2, day: 1))
    }

    @Test func subjectsInDifferentForms() {
        let p = QuickTaskParser.parse("Решить №5 по физике", today: today, subjects: subjects)
        #expect(p.subjectID == physics.id)
        #expect(p.wantsNextLesson)
        #expect(QuickTaskParser.parse("матан: интегралы", today: today, subjects: subjects).subjectID == math.id)
        #expect(QuickTaskParser.parse("матан: интегралы", today: today, subjects: subjects).title == "Интегралы")
        #expect(QuickTaskParser.parse("Иероглифы кит к среде", today: today, subjects: subjects).subjectID == chinese.id)
        #expect(QuickTaskParser.parse("Купить хлеб", today: today, subjects: subjects).subjectID == nil)
    }

    @Test func subjectWithDateIsNotNextLesson() {
        let p = QuickTaskParser.parse("Физика: доклад к понедельнику", today: today, subjects: subjects)
        #expect(p.subjectID == physics.id)
        #expect(p.title == "Доклад")
        #expect(p.due == today.adding(days: 3))
        #expect(!p.wantsNextLesson)
    }

    @Test func plainTextStaysAsIs() {
        let p = QuickTaskParser.parse("Прочитать главу 3", today: today)
        #expect(p.title == "Прочитать главу 3")
        #expect(p.due == nil)
    }
}
