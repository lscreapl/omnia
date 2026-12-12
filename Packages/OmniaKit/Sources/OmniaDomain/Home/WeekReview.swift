import Foundation

/// "Итоги недели" for the weekend: what got done, attendance, and what the next week holds.
public struct WeekReview: Hashable, Sendable {
    public var tasksDone: Int
    public var attended: Int
    public var missed: Int
    public var nextWeekLessons: Int
    public var nextWeekFirst: ResolvedLesson?
    public var nextWeekDue: Int
    public var nextWeekStart: LocalDay
    /// Subjects whose attendance has dropped below the threshold.
    public var atRisk: [String] = []
    /// Minutes of focus blocks this week.
    public var focusMinutes = 0
    /// Marks received in the last 7 days, newest first.
    public var grades: [Int] = []

    /// Shown Saturday through Monday (Monday: "this week" has just begun).
    public static func isShown(on day: LocalDay) -> Bool {
        [.saturday, .sunday, .monday].contains(day.weekday)
    }

    /// - Parameters:
    ///   - pastLessons: lessons of the last 7 days (any status).
    ///   - upcomingLessons: lessons covering at least the next week.
    ///   - completedAt: completion days of done tasks.
    ///   - openDue: effective due days of open tasks.
    public static func make(today: LocalDay, pastLessons: [ResolvedLesson], marks: [UUID: AttendanceStatus],
                            upcomingLessons: [ResolvedLesson], completedAt: [LocalDay], openDue: [LocalDay], atRisk: [String] = [], focusMinutes: Int = 0) -> WeekReview {
        let weekAgo = today.adding(days: -7)
        let start = today.weekday == .monday ? today : today.mondayOfWeek.adding(days: 7)
        let end = start.adding(days: 6)
        var attended = 0, missed = 0
        for l in pastLessons where l.day > weekAgo && l.day <= today && l.occurrence.status == .scheduled {
            switch marks[l.id] {
            case .present?, .late?: attended += 1
            case .absent?: missed += 1
            default: break
            }
        }
        let next = upcomingLessons
            .filter { $0.day >= start && $0.day <= end && $0.occurrence.status == .scheduled }
            .sorted { ($0.day, $0.time.start) < ($1.day, $1.time.start) }
        return WeekReview(
            tasksDone: completedAt.filter { $0 > weekAgo && $0 <= today }.count,
            attended: attended, missed: missed,
            nextWeekLessons: next.count, nextWeekFirst: next.first,
            nextWeekDue: openDue.filter { $0 >= start && $0 <= end }.count,
            nextWeekStart: start, atRisk: atRisk, focusMinutes: focusMinutes)
    }

    public var lines: [String] {
        var out: [String] = []
        if tasksDone > 0 { out.append("Сделано за неделю: \(RussianPlural.count(tasksDone, "задача", "задачи", "задач"))") }
        if !grades.isEmpty { out.append("Оценки: \(grades.prefix(8).map(String.init).joined(separator: ", "))") }
        if focusMinutes > 0 { out.append("В фокусе: \(FocusStats.format(minutes: focusMinutes))") }
        if attended + missed > 0 {
            out.append("Пары: был на \(attended), пропустил \(missed)")
        }
        if nextWeekLessons > 0 {
            var s = "Впереди \(RussianPlural.count(nextWeekLessons, "пара", "пары", "пар"))"
            if let f = nextWeekFirst { s += ", первая — \(f.subject.displayShort) \(f.day.weekday.shortRu) в \(f.time.start)" }
            out.append(s)
        } else {
            out.append("На следующей неделе пар нет")
        }
        if nextWeekDue > 0 { out.append("Сдать: \(RussianPlural.count(nextWeekDue, "задание", "задания", "заданий"))") }
        if !atRisk.isEmpty { out.append("Посещаемость ниже 70%: \(atRisk.joined(separator: ", "))") }
        return out
    }
}
