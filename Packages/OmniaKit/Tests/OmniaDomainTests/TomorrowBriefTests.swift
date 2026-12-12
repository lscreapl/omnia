import Foundation
import Testing
@testable import OmniaDomain

@Suite struct TomorrowBriefTests {
    @Test func brief() throws {
        let a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let wed = LocalDay(year: 2026, month: 12, day: 16)
        var lessons = a.lessons(of: tt, from: wed, through: wed)
        lessons[0].occurrence.note = "Принести лабораторный журнал"
        let b = TomorrowBrief.make(tomorrow: wed, lessons: lessons, homework: ["Лаба 3"])
        #expect(b.lessonsLine == "1 пара, 10:40–12:10")
        #expect(b.firstLine == "Первая: Физика, ауд. 204")
        #expect(b.bring == ["Физика: Принести лабораторный журнал"])
        #expect(b.homework == ["Лаба 3"] && b.changes.isEmpty && !b.isEmpty)

        let empty = TomorrowBrief.make(tomorrow: wed.adding(days: 3), lessons: lessons, homework: [])
        #expect(empty.isEmpty)
    }

    @Test func timing() throws {
        let a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let wed = a.lessons(of: tt, from: LocalDay(year: 2026, month: 12, day: 16), through: LocalDay(year: 2026, month: 12, day: 16))
        #expect(!TomorrowBrief.isTime(now: TimeOfDay(hour: 11), todayLessons: wed))
        #expect(TomorrowBrief.isTime(now: TimeOfDay(hour: 12, minute: 15), todayLessons: wed))
        #expect(!TomorrowBrief.isTime(now: TimeOfDay(hour: 12), todayLessons: []))
        #expect(TomorrowBrief.isTime(now: TimeOfDay(hour: 19), todayLessons: []))
    }
}
