import Foundation
import Testing
@testable import OmniaDomain

@Suite struct RecurrenceTests {
    let fri = LocalDay(year: 2026, month: 12, day: 11)

    @Test func steps() {
        #expect(Recurrence.daily.next(after: fri, today: fri) == fri.adding(days: 1))
        #expect(Recurrence.weekdays.next(after: fri, today: fri) == fri.adding(days: 3)) // Mon
        #expect(Recurrence.weekly.next(after: fri, today: fri) == fri.adding(days: 7))
        #expect(Recurrence.biweekly.next(after: fri, today: fri) == fri.adding(days: 14))
        #expect(Recurrence.monthly.next(after: LocalDay(year: 2027, month: 1, day: 31), today: fri)
                == LocalDay(year: 2027, month: 2, day: 28))
        #expect(Recurrence.monthly.next(after: LocalDay(year: 2026, month: 12, day: 15), today: fri)
                == LocalDay(year: 2027, month: 1, day: 15))
        #expect(Recurrence.nextLesson.next(after: fri, today: fri) == nil)
    }

    @Test func catchesUpPastToday() {
        // Done late: the next one is still in the future, on the same weekday.
        let old = fri.adding(days: -21)
        let n = Recurrence.weekly.next(after: old, today: fri)
        #expect(n == fri.adding(days: 7))
        #expect(Recurrence.daily.next(after: nil, today: fri) == fri.adding(days: 1))
    }
}
