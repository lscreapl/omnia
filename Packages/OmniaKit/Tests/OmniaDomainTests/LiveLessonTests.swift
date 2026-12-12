import Foundation
import Testing
@testable import OmniaDomain

@Suite struct LiveLessonTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    let day = LocalDay(year: 2026, month: 12, day: 14)

    func lesson(_ title: String, _ h: Int, _ m: Int, day: LocalDay? = nil) -> WidgetSnapshot.Lesson {
        let start = TimeOfDay(hour: h, minute: m)
        return .init(id: UUID(), day: day ?? self.day, start: start, end: TimeOfDay(minutes: start.minutes + 90), pairNumber: 1,
                     part: .full, title: title, shortTitle: title, colorHex: "#000000", room: nil, kind: nil,
                     isCancelled: false, isMoved: false)
    }

    func at(_ h: Int, _ m: Int) -> Date { day.date(at: TimeOfDay(hour: h, minute: m), calendar: cal)! }

    @Test func picksCurrentAndNext() {
        let snap = WidgetSnapshot(generatedAt: Date(), timetableName: nil, scheduleEnabled: true, lessons: [
            lesson("Матан", 9, 0), lesson("Физика", 10, 40), lesson("Химия", 9, 0, day: day.adding(days: 1)),
        ])
        #expect(snap.liveLesson(at: at(8, 30), calendar: cal) == nil)
        #expect(snap.liveLesson(at: at(8, 50), calendar: cal)?.lesson.title == "Матан")
        let mid = snap.liveLesson(at: at(9, 30), calendar: cal)
        #expect(mid?.lesson.title == "Матан" && mid?.next?.title == "Физика")
        let last = snap.liveLesson(at: at(11, 0), calendar: cal)
        #expect(last?.lesson.title == "Физика" && last?.next == nil)
        #expect(snap.liveLesson(at: at(12, 30), calendar: cal) == nil)
    }
}
