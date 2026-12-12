import Foundation
import Testing
@testable import OmniaDomain

@Suite struct FreeWindowTests {
    @Test func gapBetweenLessons() throws {
        let f = Fixture()
        let all = ScheduleEngine.resolve(f.tt, stored: [], from: Fixture.weekA, through: Fixture.weekA.adding(days: 6))
            .filter { $0.occurrence.status == .scheduled }
        // One morning lesson and a copy of it in the afternoon make a day with a long gap.
        let a = try #require(all.first)
        let day = a.day
        var b = a
        b.occurrence.id = UUID()
        b.time = TimeRange(start: TimeOfDay(minutes: a.time.end.minutes + 100), end: TimeOfDay(minutes: a.time.end.minutes + 190))
        let lessons = [a, b]
        try #require(b.time.start.minutes - a.time.end.minutes >= 40)
        let now = TimeOfDay(minutes: a.time.end.minutes + 5)
        let w = try #require(FreeWindow.current(today: day, now: now, lessons: lessons))
        #expect(w.next.id == b.id)
        #expect(w.minutesLeft == b.time.start.minutes - now.minutes)
        // During a lesson or before the first one: no window.
        #expect(FreeWindow.current(today: day, now: a.time.start, lessons: lessons) == nil)
        #expect(FreeWindow.current(today: day, now: TimeOfDay(hour: 0, minute: 1), lessons: lessons) == nil)
    }

    @Test func suggestion() {
        let f = Fixture()
        let l = ScheduleEngine.resolve(f.tt, stored: [], from: Fixture.weekA, through: Fixture.weekA)[0]
        let w = FreeWindow(next: l, minutesLeft: 100)
        #expect(w.suggestedFocus(lengths: [15, 25, 45, 50, 90]) == 90)
        #expect(FreeWindow(next: l, minutesLeft: 40).suggestedFocus(lengths: [15, 25, 45]) == 25)
        #expect(FreeWindow(next: l, minutesLeft: 20).suggestedFocus(lengths: [15, 25]) == nil)
    }
}
