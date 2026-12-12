import Foundation

/// How a task repeats once it is done.
public enum Recurrence: String, Codable, Sendable, CaseIterable, Hashable {
    case daily, weekdays, weekly, biweekly, monthly
    /// Due at the subject's next lesson (resolved by the app with the schedule).
    case nextLesson

    public var titleRu: String {
        switch self {
        case .daily: "Каждый день"
        case .weekdays: "По будням"
        case .weekly: "Каждую неделю"
        case .biweekly: "Раз в две недели"
        case .monthly: "Каждый месяц"
        case .nextLesson: "К каждой паре"
        }
    }

    /// The next due day strictly after `today`, stepping from the previous due day
    /// (or from today when there was none). nil for `.nextLesson`, which needs the schedule.
    public func next(after due: LocalDay?, today: LocalDay) -> LocalDay? {
        var d = due ?? today
        func step(_ x: LocalDay) -> LocalDay? {
            switch self {
            case .daily: return x.adding(days: 1)
            case .weekdays:
                var y = x.adding(days: 1)
                while y.weekday == .saturday || y.weekday == .sunday { y = y.adding(days: 1) }
                return y
            case .weekly: return x.adding(days: 7)
            case .biweekly: return x.adding(days: 14)
            case .monthly:
                let c = x.components
                let m = c.month == 12 ? 1 : c.month + 1
                let y = c.month == 12 ? c.year + 1 : c.year
                return LocalDay(year: y, month: m, day: min(c.day, LocalDay.daysIn(month: m, year: y)))
            case .nextLesson: return nil
            }
        }
        repeat {
            guard let n = step(d) else { return nil }
            d = n
        } while d <= today
        return d
    }
}

extension LocalDay {
    static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }
}
