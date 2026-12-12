import Foundation

/// Spreads preparation sessions for an exam over the days before it,
/// preferring days with fewer lessons. The last session is always the day before.
public enum ExamPrepPlanner {
    public struct Session: Hashable, Sendable {
        public var day: LocalDay
        public var title: String
    }

    /// - Parameters:
    ///   - lessonsPerDay: how many lessons each day has (missing = 0).
    ///   - startToday: allow a session today (e.g. it's still morning).
    public static func plan(examTitle: String, examDay: LocalDay, today: LocalDay, sessions: Int,
                            lessonsPerDay: [LocalDay: Int] = [:], startToday: Bool = false) -> [Session] {
        let first = startToday ? today : today.adding(days: 1)
        let last = examDay.adding(days: -1)
        let available = LocalDay.days(from: first, to: last) + 1
        guard sessions > 0, available > 0 else { return [] }
        let n = min(sessions, available)
        var days: [LocalDay] = [last]
        if n > 1 {
            // Split [first, last-1] into n-1 buckets; take the least busy day of each (earliest on ties).
            let span = available - 1
            for k in 0..<(n - 1) {
                let lo = span * k / (n - 1)
                let hi = max(lo, span * (k + 1) / (n - 1) - 1)
                let bucket = (lo...hi).map { first.adding(days: $0) }
                let best = bucket.min { (lessonsPerDay[$0] ?? 0, $0) < (lessonsPerDay[$1] ?? 0, $1) } ?? bucket[0]
                days.append(best)
            }
        }
        let sorted = Array(Set(days)).sorted()
        let name = shortName(examTitle)
        return sorted.enumerated().map { i, d in
            let title = i == sorted.count - 1 && sorted.count > 1
                ? "Повторить всё: \(name)"
                : "Подготовка: \(name) (\(i + 1)/\(sorted.count))"
            return Session(day: d, title: title)
        }
    }

    /// Suggested number of sessions for the time left: about one every 2–3 days, 1...6.
    public static func suggestedSessions(today: LocalDay, examDay: LocalDay) -> Int {
        let left = LocalDay.days(from: today, to: examDay)
        return max(1, min(6, left / 2))
    }

    static func shortName(_ title: String) -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "экзамен" }
        // Keep abbreviations ("КР по алгебре") as they are.
        let second = t.dropFirst().first
        if let second, second.isUppercase { return t }
        return t.prefix(1).lowercased() + t.dropFirst()
    }
}

extension ExamPrepPlanner {
    /// Done / total preparation tasks created for an exam (nil when there are none).
    public static func progress(examTitle: String, tasks: [(title: String, isDone: Bool)]) -> (done: Int, total: Int)? {
        let name = shortName(examTitle)
        let prep = tasks.filter { $0.title.hasPrefix("Подготовка: \(name) (") || $0.title == "Повторить всё: \(name)" }
        guard !prep.isEmpty else { return nil }
        return (prep.filter(\.isDone).count, prep.count)
    }
}
