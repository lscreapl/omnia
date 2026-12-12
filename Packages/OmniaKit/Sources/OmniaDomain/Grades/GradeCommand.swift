import Foundation

/// "пятёрка по физике", "4 за контрольную по матану", "поставили тройку" → a mark and where it goes.
public struct GradeCommand: Hashable, Sendable {
    public var value: Int
    public var weight: Int
    /// The subject named in the text, or the lesson that is on / just ended.
    public var subjectID: UUID?
    /// Set when the mark belongs to a specific lesson (today's, by time).
    public var lessonID: UUID?
    public var day: LocalDay

    /// - Parameter todayLessons: today's lessons, used when no subject is named.
    public static func parse(_ text: String, subjects: [Subject], todayLessons: [ResolvedLesson],
                             today: LocalDay, now: TimeOfDay) -> GradeCommand? {
        guard let value = value(in: text) else { return nil }
        let t = QuickTaskParser.norm(text)
        let weight = ["контрольн", "экзамен", "зачет", "коллоквиум", "кр "].contains { t.contains($0) } ? 2 : 1
        let lessons = todayLessons.filter { $0.day == today && $0.occurrence.status == .scheduled }
        if let s = QuickTaskParser.match(subject: text, in: subjects) {
            let lesson = lessons.filter { $0.subject.id == s.id && $0.time.start <= now }
                .max { $0.time.start < $1.time.start }
            return GradeCommand(value: value, weight: weight, subjectID: s.id, lessonID: lesson?.id, day: today)
        }
        guard let lesson = recentLesson(lessons, now: now) else {
            return GradeCommand(value: value, weight: weight, subjectID: nil, lessonID: nil, day: today)
        }
        return GradeCommand(value: value, weight: weight, subjectID: lesson.subject.id, lessonID: lesson.id, day: today)
    }

    /// The lesson in progress, or the last one that ended within three hours.
    public static func recentLesson(_ lessons: [ResolvedLesson], now: TimeOfDay) -> ResolvedLesson? {
        lessons.filter { $0.time.start <= now && now.minutes - $0.time.end.minutes <= 180 }
            .max { $0.time.start < $1.time.start }
    }

    /// 2…5 from a digit or a word ("пятёрку", "отлично", "неуд").
    public static func value(in text: String) -> Int? {
        let t = QuickTaskParser.norm(text)
        let tokens = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        for tok in tokens {
            if let n = Int(tok), (2...5).contains(n) { return n }
        }
        let words: [(String, Int)] = [("пятер", 5), ("пять", 5), ("отличн", 5), ("отл", 5),
                                      ("четвер", 4), ("четыр", 4), ("хорош", 4), ("хор", 4),
                                      ("троек", 3), ("тройк", 3), ("трояк", 3), ("три", 3), ("удовл", 3), ("уд", 3),
                                      ("двой", 2), ("двоек", 2), ("два", 2), ("неуд", 2)]
        for tok in tokens {
            for (prefix, v) in words where tok.hasPrefix(prefix) && (prefix.count > 3 || tok == prefix) { return v }
        }
        return nil
    }
}
