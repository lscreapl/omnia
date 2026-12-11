import Foundation

/// What the home screen shows across modules: homework for the next lesson,
/// tasks that are overdue / due today / due tomorrow, and short live tile captions.
public struct TodayDigest: Hashable, Sendable {
    public struct Entry: Hashable, Sendable, Identifiable {
        public var task: HomeworkItem
        /// Effective due day: follows the linked lesson when it was moved.
        public var due: LocalDay?
        public var lesson: ResolvedLesson?
        public var id: UUID { task.id }
    }

    public var nextLesson: ResolvedLesson?
    /// Open tasks linked to `nextLesson` (or due that day for the same subject).
    public var homeworkForNext: [Entry]
    public var overdue: [Entry]
    public var today: [Entry]
    public var tomorrow: [Entry]
    public var openCount: Int
    public var undatedCount: Int

    /// Tasks that need attention now: overdue first, then today.
    public var urgent: [Entry] { overdue + today }

    /// `lessonsAhead` — resolved lessons from today on (any order); used to find the next lesson
    /// and to follow moved lessons. `lookup` resolves lessons outside that window.
    public static func make(
        today: LocalDay,
        now: TimeOfDay,
        lessonsAhead: [ResolvedLesson],
        openTasks: [HomeworkItem],
        subjectOf: [UUID: UUID] = [:],
        lookup: (UUID, LocalDay) -> ResolvedLesson? = { _, _ in nil }
    ) -> TodayDigest {
        let sorted = lessonsAhead
            .filter { $0.occurrence.status == .scheduled }
            .sorted { ($0.day, $0.time.start) < ($1.day, $1.time.start) }
        let next = sorted.first { $0.day > today || ($0.day == today && $0.time.end > now) }
        let byID = Dictionary(sorted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        var overdue: [Entry] = [], todayList: [Entry] = [], tomorrow: [Entry] = [], forNext: [Entry] = []
        var undated = 0
        for t in openTasks {
            var lesson: ResolvedLesson?
            if let occ = t.occurrenceID {
                lesson = byID[occ] ?? t.dueDay.flatMap { lookup(occ, $0) }
            }
            let due = lesson?.day ?? t.dueDay
            let e = Entry(task: t, due: due, lesson: lesson)
            if let next {
                if let lesson, lesson.id == next.id {
                    forNext.append(e)
                } else if lesson == nil, let sid = subjectOf[t.id], sid == next.subject.id, due == next.day {
                    forNext.append(e)
                }
            }
            guard let due else { undated += 1; continue }
            switch LocalDay.days(from: today, to: due) {
            case ..<0: overdue.append(e)
            case 0: todayList.append(e)
            case 1: tomorrow.append(e)
            default: break
            }
        }
        let order: (Entry, Entry) -> Bool = { a, b in
            let ka = (a.due?.dayNumber ?? .max, a.lesson?.time.start.minutes ?? .max, a.task.title)
            let kb = (b.due?.dayNumber ?? .max, b.lesson?.time.start.minutes ?? .max, b.task.title)
            return ka < kb
        }
        return TodayDigest(
            nextLesson: next,
            homeworkForNext: forNext.sorted(by: order),
            overdue: overdue.sorted(by: order),
            today: todayList.sorted(by: order),
            tomorrow: tomorrow.sorted(by: order),
            openCount: openTasks.count,
            undatedCount: undated
        )
    }

    /// Live subtitle for the Tasks tile, e.g. "1 просрочена · 2 на сегодня".
    public var tasksCaption: String? {
        var parts: [String] = []
        if !overdue.isEmpty { parts.append("\(overdue.count) \(RussianPlural.word(overdue.count, "просрочена", "просрочены", "просрочено"))") }
        if !today.isEmpty { parts.append("\(today.count) на сегодня") }
        if parts.isEmpty, !tomorrow.isEmpty { parts.append("\(tomorrow.count) на завтра") }
        if parts.isEmpty, openCount > 0 { parts.append("\(openCount) \(RussianPlural.word(openCount, "открытая", "открытые", "открытых"))") }
        if parts.isEmpty { return nil }
        return parts.joined(separator: " · ")
    }
}

/// Russian plural forms: 1 задача, 2 задачи, 5 задач.
public enum RussianPlural {
    public static func word(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let n = abs(n) % 100
        if (11...14).contains(n) { return many }
        switch n % 10 {
        case 1: return one
        case 2...4: return few
        default: return many
        }
    }

    public static func count(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        "\(n) \(word(n, one, few, many))"
    }
}

/// "через 25 мин", "через 1 ч 20 мин", "через 2 ч".
public enum RelativeTimeRu {
    public static func until(_ minutes: Int) -> String {
        guard minutes > 0 else { return "сейчас" }
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "через \(m) мин" }
        return m == 0 ? "через \(h) ч" : "через \(h) ч \(m) мин"
    }
}

extension TodayDigest {
    /// A short spoken answer to "что сдавать?" for Siri.
    public func spokenDeadlines(exams: [UpcomingExams.Entry] = []) -> String {
        func list(_ e: [Entry]) -> String {
            let titles = e.prefix(3).map(\.task.title)
            let more = e.count > 3 ? " и ещё \(e.count - 3)" : ""
            return titles.joined(separator: "; ") + more
        }
        var parts: [String] = []
        if !overdue.isEmpty { parts.append("Просрочено: \(list(overdue)).") }
        if !today.isEmpty { parts.append("Сегодня: \(list(today)).") }
        if !tomorrow.isEmpty { parts.append("Завтра: \(list(tomorrow)).") }
        if let exam = exams.first(where: { $0.daysLeft > 1 }) {
            parts.append("\(exam.title) — \(exam.countdown).")
        }
        return parts.isEmpty ? "Срочного ничего нет." : parts.joined(separator: " ")
    }
}
