import Foundation

/// Picks exam-like tasks ("Экзамен по…", "Зачёт", "Контрольная", "Коллоквиум"…) out of the task list
/// so the home screen can count the days down to them.
public enum UpcomingExams {
    public struct Entry: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var title: String
        public var day: LocalDay
        public var daysLeft: Int

        /// "сегодня", "завтра", "через 5 дней".
        public var countdown: String {
            switch daysLeft {
            case 0: "сегодня"
            case 1: "завтра"
            default: "через \(RussianPlural.count(daysLeft, "день", "дня", "дней"))"
            }
        }

        /// "Пт, 18.12".
        public var dateLabel: String {
            func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }
            return "\(day.weekday.shortRu), \(two(day.day)).\(two(day.month))"
        }
    }

    private static let stems = ["экзамен", "зачет", "зачёт", "контрольн", "коллоквиум", "сессия", "защита", "кр по", "тест по"]

    static let prepPrefixes = ["подготовка:", "повторить все:", "готовиться к", "подготовиться к"]

    public static func isExam(_ title: String) -> Bool {
        let t = title.lowercased().replacingOccurrences(of: "ё", with: "е")
        // Preparation tasks made by ExamPrepPlanner mention the exam but aren't one.
        if prepPrefixes.contains(where: { t.hasPrefix($0) }) { return false }
        return stems.contains { t.contains($0.replacingOccurrences(of: "ё", with: "е")) }
    }

    /// Open exam-like tasks due from today up to `horizon` days ahead, soonest first.
    public static func find(_ tasks: [(id: UUID, title: String, due: LocalDay?)], today: LocalDay,
                            horizon: Int = 30, limit: Int = 3) -> [Entry] {
        tasks.compactMap { t -> Entry? in
            guard let due = t.due, isExam(t.title) else { return nil }
            let left = LocalDay.days(from: today, to: due)
            guard left >= 0, left <= horizon else { return nil }
            return Entry(id: t.id, title: t.title, day: due, daysLeft: left)
        }
        .sorted { ($0.day, $0.title) < ($1.day, $1.title) }
        .prefix(limit).map { $0 }
    }
}

extension WidgetSnapshot {
    /// Exam-like tasks from the snapshot, for the countdown widget.
    public func exams(today: LocalDay, horizon: Int = 60) -> [UpcomingExams.Entry] {
        UpcomingExams.find((tasks ?? []).map { (id: $0.id, title: $0.title, due: $0.due) },
                           today: today, horizon: horizon)
    }
}
