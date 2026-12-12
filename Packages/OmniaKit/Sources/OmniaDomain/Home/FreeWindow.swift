import Foundation

/// A gap between two of today's lessons ("окно") that is happening right now.
public struct FreeWindow: Hashable, Sendable {
    public var next: ResolvedLesson
    /// Minutes until `next` starts.
    public var minutesLeft: Int

    /// Only gaps at least this long are worth a card.
    public static let minimumMinutes = 30

    /// Now is after one of today's lessons ended and before the next one starts.
    public static func current(today: LocalDay, now: TimeOfDay, lessons: [ResolvedLesson]) -> FreeWindow? {
        let todays = lessons
            .filter { $0.day == today && $0.occurrence.status == .scheduled }
            .sorted { $0.time.start < $1.time.start }
        guard let next = todays.first(where: { $0.time.start > now }),
              todays.contains(where: { $0.time.end <= now }),
              !todays.contains(where: { $0.time.contains(now) }) else { return nil }
        let left = next.time.start.minutes - now.minutes
        guard left >= minimumMinutes else { return nil }
        return FreeWindow(next: next, minutesLeft: left)
    }

    /// The longest of `lengths` that still leaves ~10 minutes to get to the lesson.
    public func suggestedFocus(lengths: [Int]) -> Int? {
        lengths.filter { $0 <= minutesLeft - 10 }.max()
    }
}
