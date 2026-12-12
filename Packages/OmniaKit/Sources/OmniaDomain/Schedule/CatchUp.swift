import Foundation

/// After a missed lesson: a task to get the notes and homework, due by the subject's next lesson.
public enum CatchUp {
    /// "Наверстать: Физика за 14.12"
    public static func title(subject: String, day: LocalDay) -> String {
        "Наверстать: \(subject) за " + String(format: "%02d.%02d", day.day, day.month)
    }

    public static let notes = "Взять конспект и домашку у одногруппников."

    /// Missed lessons worth catching up on.
    public static func applies(to status: AttendanceStatus?) -> Bool {
        status == .absent || status == .excused
    }

    /// The subject's next held lesson after the missed one.
    public static func target(after missed: ResolvedLesson, in lessons: [ResolvedLesson]) -> ResolvedLesson? {
        lessons
            .filter { $0.subject.id == missed.subject.id && $0.id != missed.id && $0.occurrence.status == .scheduled }
            .filter { ($0.day, $0.time.start) > (missed.day, missed.time.start) }
            .min { ($0.day, $0.time.start) < ($1.day, $1.time.start) }
    }
}
