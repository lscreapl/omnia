import Foundation
import Testing
@testable import OmniaDomain

@Suite struct LectureMatcherTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return c
    }
    let monday = Fixture.weekA

    func firstLesson() throws -> (ResolvedLesson, [ResolvedLesson]) {
        let all = ScheduleEngine.resolve(Fixture().tt, stored: [], from: monday, through: monday.adding(days: 6))
        let l = try #require(all.filter { $0.day == monday }.min { $0.time.start < $1.time.start })
        return (l, all)
    }

    func at(_ day: LocalDay, _ t: TimeOfDay, plus minutes: Int = 0) -> Date {
        day.date(at: t, calendar: calendar)!.addingTimeInterval(TimeInterval(minutes * 60))
    }

    @Test func recordingDuringLessonMatches() throws {
        let (l, all) = try firstLesson()
        let start = at(l.day, l.time.start, plus: 3)
        let end = at(l.day, l.time.start, plus: 80)
        #expect(LectureMatcher.lesson(start: start, end: end, in: all, calendar: calendar)?.id == l.id)
        #expect(LectureMatcher.matches(start: start, end: end, lesson: l, calendar: calendar))
    }

    @Test func recordingBeforeLessonDoesNot() throws {
        let (l, all) = try firstLesson()
        let start = at(l.day, l.time.start, plus: -60)
        let end = at(l.day, l.time.start, plus: -2)
        #expect(LectureMatcher.lesson(start: start, end: end, in: all, calendar: calendar) == nil)
    }

    @Test func shortRecordingInsideLessonMatches() throws {
        let (l, all) = try firstLesson()
        let start = at(l.day, l.time.start, plus: 20)
        let end = at(l.day, l.time.start, plus: 21)
        #expect(LectureMatcher.lesson(start: start, end: end, in: all, calendar: calendar)?.id == l.id)
    }

    @Test func barelyTouchingDoesNotMatch() throws {
        let (l, all) = try firstLesson()
        let start = at(l.day, l.time.start, plus: -90)
        let end = at(l.day, l.time.start, plus: 2)
        #expect(LectureMatcher.lesson(start: start, end: end, in: all, calendar: calendar) == nil)
    }

    @Test func titlesAreUnique() throws {
        let (l, _) = try firstLesson()
        let base = LectureMatcher.title(for: l)
        #expect(base.hasPrefix(l.subject.displayShort + " · "))
        #expect(LectureMatcher.title(for: l, existing: [base]) == base + ", 2")
        #expect(LectureMatcher.title(for: l, existing: [base, base + ", 2"]) == base + ", 3")
    }
}
