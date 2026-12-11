import Foundation

/// Wall-clock time within a day, in minutes since midnight.
public struct TimeOfDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public var minutes: Int

    public init(minutes: Int) {
        self.minutes = minutes
    }

    public init(hour: Int, minute: Int = 0) {
        self.minutes = hour * 60 + minute
    }

    /// Wall-clock time of `date` in `calendar`'s time zone.
    public init(date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        self.minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// Parses "9:00", "09:00", "9.00".
    public init?(_ string: String) {
        let s = string.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ".", with: ":")
        let parts = s.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...24).contains(h), (0...59).contains(m), h * 60 + m <= 24 * 60
        else { return nil }
        self.minutes = h * 60 + m
    }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }

    public var description: String { String(format: "%02d:%02d", hour, minute) }

    public static func < (lhs: TimeOfDay, rhs: TimeOfDay) -> Bool { lhs.minutes < rhs.minutes }

    public func adding(minutes delta: Int) -> TimeOfDay { TimeOfDay(minutes: minutes + delta) }
}

extension TimeOfDay: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let t = TimeOfDay(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Expected HH:MM, got \(s)")
        }
        self = t
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

/// A half-open interval of wall-clock time.
public struct TimeRange: Hashable, Codable, Sendable, CustomStringConvertible {
    public var start: TimeOfDay
    public var end: TimeOfDay

    public init(start: TimeOfDay, end: TimeOfDay) {
        self.start = start
        self.end = max(start, end)
    }

    public var durationMinutes: Int { end.minutes - start.minutes }

    public func contains(_ t: TimeOfDay) -> Bool { t >= start && t < end }

    public func union(_ other: TimeRange) -> TimeRange {
        TimeRange(start: min(start, other.start), end: max(end, other.end))
    }

    public var description: String { "\(start)–\(end)" }
}
