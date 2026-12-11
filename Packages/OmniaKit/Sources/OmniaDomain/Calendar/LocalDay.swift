import Foundation

/// A calendar day without time and time zone ("the 3rd of September on campus").
/// Stored as a day number since 1970-01-01, so arithmetic is exact and cheap.
public struct LocalDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    /// Days since 1970-01-01 (which is day 0, a Thursday).
    public let dayNumber: Int

    public init(dayNumber: Int) {
        self.dayNumber = dayNumber
    }

    public init(year: Int, month: Int, day: Int) {
        self.dayNumber = LocalDay.daysFromCivil(year: year, month: month, day: day)
    }

    /// The day `date` falls on in `calendar`'s time zone.
    public init(date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    public static func today(calendar: Calendar = .current, now: Date = Date()) -> LocalDay {
        LocalDay(date: now, calendar: calendar)
    }

    // MARK: Components

    public var components: (year: Int, month: Int, day: Int) {
        LocalDay.civilFromDays(dayNumber)
    }

    public var year: Int { components.year }
    public var month: Int { components.month }
    public var day: Int { components.day }

    public var weekday: Weekday {
        // Day 0 is Thursday (ISO 4).
        Weekday(rawValue: LocalDay.mod(dayNumber + 3, 7) + 1)!
    }

    /// Monday of the ISO week containing this day.
    public var mondayOfWeek: LocalDay {
        adding(days: -(weekday.rawValue - 1))
    }

    public func adding(days: Int) -> LocalDay {
        LocalDay(dayNumber: dayNumber + days)
    }

    public static func days(from a: LocalDay, to b: LocalDay) -> Int {
        b.dayNumber - a.dayNumber
    }

    /// Whole weeks between the Mondays of the two days (can be negative).
    public static func weeks(from a: LocalDay, to b: LocalDay) -> Int {
        LocalDay.floorDiv(b.mondayOfWeek.dayNumber - a.mondayOfWeek.dayNumber, 7)
    }

    /// The instant at `time` on this day in `calendar`'s time zone.
    public func date(at time: TimeOfDay = TimeOfDay(minutes: 0), calendar: Calendar = .current) -> Date? {
        let c = components
        var dc = DateComponents()
        dc.year = c.year
        dc.month = c.month
        dc.day = c.day
        dc.hour = time.hour
        dc.minute = time.minute
        return calendar.date(from: dc)
    }

    // MARK: ISO string

    public var iso: String {
        let c = components
        return String(format: "%04d-%02d-%02d", c.year, c.month, c.day)
    }

    public init?(iso: String) {
        let parts = iso.trimmingCharacters(in: .whitespaces).split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d)
        else { return nil }
        let candidate = LocalDay(year: y, month: m, day: d)
        // Reject dates like 2026-02-31 that would roll over.
        let c = candidate.components
        guard c.year == y, c.month == m, c.day == d else { return nil }
        self = candidate
    }

    public var description: String { iso }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        lhs.dayNumber < rhs.dayNumber
    }

    // MARK: Civil calendar arithmetic (Howard Hinnant's algorithms)

    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let mp = month > 2 ? month - 3 : month + 9
        let doy = (153 * mp + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return (m <= 2 ? y + 1 : y, m, d)
    }

    static func mod(_ a: Int, _ n: Int) -> Int {
        let r = a % n
        return r < 0 ? r + n : r
    }

    static func floorDiv(_ a: Int, _ n: Int) -> Int {
        (a - mod(a, n)) / n
    }
}

extension LocalDay: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let day = LocalDay(iso: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected YYYY-MM-DD, got \(string)")
        }
        self = day
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(iso)
    }
}

/// ISO weekday: Monday = 1 ... Sunday = 7.
public enum Weekday: Int, CaseIterable, Codable, Sendable, Comparable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

    public var shortRu: String {
        ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"][rawValue - 1]
    }

    public var fullRu: String {
        ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"][rawValue - 1]
    }

    /// Accepts "mon", "monday", "пн", "понедельник", "1".
    public init?(token: String) {
        let t = token.lowercased().trimmingCharacters(in: .whitespaces)
        if let n = Int(t), let w = Weekday(rawValue: n) { self = w; return }
        let table: [(Weekday, [String])] = [
            (.monday, ["mon", "monday", "пн", "пон", "понедельник"]),
            (.tuesday, ["tue", "tues", "tuesday", "вт", "вто", "вторник"]),
            (.wednesday, ["wed", "wednesday", "ср", "сре", "среда"]),
            (.thursday, ["thu", "thur", "thurs", "thursday", "чт", "чет", "четверг"]),
            (.friday, ["fri", "friday", "пт", "пят", "пятница"]),
            (.saturday, ["sat", "saturday", "сб", "суб", "суббота"]),
            (.sunday, ["sun", "sunday", "вс", "вос", "воскресенье"]),
        ]
        guard let hit = table.first(where: { $0.1.contains(t) }) else { return nil }
        self = hit.0
    }

    public var token: String {
        ["mon", "tue", "wed", "thu", "fri", "sat", "sun"][rawValue - 1]
    }
}
