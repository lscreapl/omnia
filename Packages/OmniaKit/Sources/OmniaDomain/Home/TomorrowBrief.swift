import Foundation

/// "Завтра": an evening look at the next day — first and last lesson, homework due, things to bring.
public struct TomorrowBrief: Hashable, Sendable {
    public var day: LocalDay
    /// "3 пары, 9:00–14:20"
    public var lessonsLine: String?
    /// "Первая: Матан, ауд. 204"
    public var firstLine: String?
    /// Homework titles due that day.
    public var homework: [String]
    /// Lesson notes that look like reminders ("принести калькулятор").
    public var bring: [String]
    /// Lessons that are cancelled or moved.
    public var changes: [String]

    public var isEmpty: Bool { lessonsLine == nil && homework.isEmpty }

    /// Shown in the evening (from `from`), or once today's lessons are over.
    public static func isTime(now: TimeOfDay, todayLessons: [ResolvedLesson], from: TimeOfDay = TimeOfDay(hour: 18)) -> Bool {
        if now >= from { return true }
        let held = todayLessons.filter { $0.occurrence.status == .scheduled }
        guard let last = held.map(\.time.end).max() else { return false }
        return now >= last
    }

    public static func make(tomorrow: LocalDay, lessons: [ResolvedLesson], homework: [String]) -> TomorrowBrief {
        let all = lessons.filter { $0.day == tomorrow }.sorted { $0.time.start < $1.time.start }
        let held = all.filter { $0.occurrence.status == .scheduled }
        var lessonsLine: String?, firstLine: String?
        if let first = held.first, let last = held.last {
            lessonsLine = RussianPlural.count(held.count, "пара", "пары", "пар") + ", \(first.time.start)–\(last.time.end)"
            var f = "Первая: \(first.subject.displayShort)"
            if let room = first.occurrence.room, !room.isEmpty { f += ", ауд. \(room)" }
            firstLine = f
        }
        let bringWords = ["принес", "взять", "с собой", "не забыть", "не забудь"]
        let bring = held.compactMap { l -> String? in
            guard let note = l.occurrence.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty else { return nil }
            let n = note.lowercased()
            guard bringWords.contains(where: { n.contains($0) }) else { return nil }
            return "\(l.subject.displayShort): \(note)"
        }
        let changes = all.compactMap { l -> String? in
            if l.occurrence.status == .cancelled { return "\(l.subject.displayShort) отменена" }
            if l.occurrence.isMoved { return "\(l.subject.displayShort) перенесена на \(l.time.start)" }
            return nil
        }
        return TomorrowBrief(day: tomorrow, lessonsLine: lessonsLine, firstLine: firstLine,
                             homework: homework, bring: bring, changes: changes)
    }
}
