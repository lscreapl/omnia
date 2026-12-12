import Foundation
import Testing
@testable import OmniaDomain

@Suite struct CatchUpTests {
    @Test func nextLessonOfSubject() throws {
        let a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let lessons = a.lessons(of: tt, from: LocalDay(year: 2026, month: 12, day: 7), through: LocalDay(year: 2026, month: 12, day: 31))
        let math = lessons.filter { $0.subject.name == "Матанализ" }
        // The first Monday is cancelled in the fixture, so start from the second one.
        let missed = try #require(math.first { $0.day == LocalDay(year: 2026, month: 12, day: 14) })
        let next = try #require(CatchUp.target(after: missed, in: lessons))
        #expect(next.day == LocalDay(year: 2026, month: 12, day: 21) && next.subject.id == missed.subject.id)
        #expect(LessonNeighbors.previous(before: next, in: lessons)?.id == missed.id)
        // Before the 14th there's only the cancelled lesson, which doesn't count.
        #expect(LessonNeighbors.previous(before: missed, in: lessons) == nil)
        #expect(CatchUp.title(subject: "Матан", day: missed.day) == "Наверстать: Матан за 14.12")
        #expect(CatchUp.applies(to: .absent) && !CatchUp.applies(to: .present) && !CatchUp.applies(to: nil))
    }
}
