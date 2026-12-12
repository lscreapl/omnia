import Foundation
import Testing
@testable import OmniaDomain

@Suite struct GradeCommandTests {
    @Test func values() {
        #expect(GradeCommand.value(in: "пятёрку по физике") == 5)
        #expect(GradeCommand.value(in: "поставили 4") == 4)
        #expect(GradeCommand.value(in: "тройка за контрольную") == 3)
        #expect(GradeCommand.value(in: "Неуд") == 2)
        #expect(GradeCommand.value(in: "отлично") == 5)
        #expect(GradeCommand.value(in: "двойку") == 2)
        #expect(GradeCommand.value(in: "сдал") == nil)
        #expect(GradeCommand.value(in: "10 из 10") == nil)
    }

    @Test func subjectOrRecentLesson() throws {
        let f = Fixture()
        let lesson = try #require(ScheduleEngine.resolve(f.tt, stored: [], from: Fixture.weekA, through: Fixture.weekA)
            .first { $0.occurrence.status == .scheduled })
        let day = lesson.day
        // Named subject wins.
        let other = try #require(f.tt.subjects.first { $0.id != lesson.subject.id })
        let named = try #require(GradeCommand.parse("5 по \(other.name)", subjects: f.tt.subjects, todayLessons: [lesson],
                                                     today: day, now: lesson.time.end))
        #expect(named.subjectID == other.id && named.lessonID == nil)
        // Nothing named: the lesson that just ended.
        let recent = try #require(GradeCommand.parse("четвёрка за контрольную", subjects: f.tt.subjects, todayLessons: [lesson],
                                                      today: day, now: TimeOfDay(minutes: lesson.time.end.minutes + 30)))
        #expect(recent.value == 4 && recent.weight == 2)
        #expect(recent.lessonID == lesson.id && recent.subjectID == lesson.subject.id)
        // Long after: no lesson to attach to.
        let late = try #require(GradeCommand.parse("4", subjects: f.tt.subjects, todayLessons: [lesson],
                                                    today: day, now: TimeOfDay(minutes: lesson.time.end.minutes + 300)))
        #expect(late.subjectID == nil)
    }
}
