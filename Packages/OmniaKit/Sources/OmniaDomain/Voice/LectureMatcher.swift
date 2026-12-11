import Foundation

/// Links voice recordings to the lessons they were made in, by time.
/// No stored reference: a recording belongs to a lesson when they overlap long enough.
public enum LectureMatcher {
    /// Minimum overlap for a recording to count as a recording of that lesson.
    public static let minimumOverlap: TimeInterval = 5 * 60

    public static func overlap(start: Date, end: Date, lesson: ResolvedLesson, calendar: Calendar = .current) -> TimeInterval {
        guard let ls = lesson.day.date(at: lesson.time.start, calendar: calendar),
              let le = lesson.day.date(at: lesson.time.end, calendar: calendar) else { return 0 }
        return max(0, min(end, le).timeIntervalSince(max(start, ls)))
    }

    /// The scheduled lesson that overlaps the recording most; short recordings (< 5 min)
    /// only need to fall inside the lesson.
    public static func lesson(start: Date, end: Date, in lessons: [ResolvedLesson], calendar: Calendar = .current) -> ResolvedLesson? {
        let needed = min(minimumOverlap, max(0, end.timeIntervalSince(start)) * 0.5)
        return lessons
            .filter { $0.occurrence.status == .scheduled }
            .map { ($0, overlap(start: start, end: end, lesson: $0, calendar: calendar)) }
            .filter { $0.1 > 0 && $0.1 >= needed }
            .max { $0.1 < $1.1 }?.0
    }

    /// Whether a recording belongs to `lesson`.
    public static func matches(start: Date, end: Date, lesson: ResolvedLesson, calendar: Calendar = .current) -> Bool {
        let o = overlap(start: start, end: end, lesson: lesson, calendar: calendar)
        return o > 0 && o >= min(minimumOverlap, max(0, end.timeIntervalSince(start)) * 0.5)
    }

    /// "Физика · 12.12", or "Физика · 12.12, 2" when there already is one with that name.
    public static func title(for lesson: ResolvedLesson, existing: Set<String> = []) -> String {
        let base = "\(lesson.subject.displayShort) · \(String(format: "%02d.%02d", lesson.day.day, lesson.day.month))"
        guard existing.contains(base) else { return base }
        var n = 2
        while existing.contains("\(base), \(n)") { n += 1 }
        return "\(base), \(n)"
    }
}
