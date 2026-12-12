import Foundation

/// Per-day numbers for the "Прогресс" screen: focus minutes and completed tasks.
public enum ProgressStats {
    public struct Day: Hashable, Sendable, Identifiable {
        public var day: LocalDay
        public var focusMinutes: Int
        public var tasksDone: Int
        public var id: Int { day.dayNumber }
    }

    /// The last `days` days ending today, oldest first (days with nothing are included as zeros).
    public static func daily(today: LocalDay, days: Int = 7, focus: [FocusSession], completed: [LocalDay],
                             calendar: Calendar = .current) -> [Day] {
        let first = today.adding(days: -(days - 1))
        var focusBy: [LocalDay: Int] = [:]
        for s in focus {
            let d = LocalDay(date: s.start, calendar: calendar)
            if d >= first && d <= today { focusBy[d, default: 0] += s.minutes ?? 0 }
        }
        var doneBy: [LocalDay: Int] = [:]
        for d in completed where d >= first && d <= today { doneBy[d, default: 0] += 1 }
        return (0..<days).map { i in
            let d = first.adding(days: i)
            return Day(day: d, focusMinutes: focusBy[d] ?? 0, tasksDone: doneBy[d] ?? 0)
        }
    }

    /// Consecutive days up to today (or yesterday, if today is still empty) with any focus or finished task.
    public static func streak(_ days: [Day]) -> Int {
        var list = days
        if let last = list.last, last.focusMinutes == 0, last.tasksDone == 0 { list.removeLast() }
        var n = 0
        for d in list.reversed() {
            guard d.focusMinutes > 0 || d.tasksDone > 0 else { break }
            n += 1
        }
        return n
    }
}
