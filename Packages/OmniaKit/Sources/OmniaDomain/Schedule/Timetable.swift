import Foundation

public struct Subject: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var shortName: String?
    /// "#RRGGBB"
    public var colorHex: String
    public var teacher: String?
    public var defaultRoom: String?

    public init(
        id: UUID = UUID(),
        name: String,
        shortName: String? = nil,
        colorHex: String = Subject.palette[0],
        teacher: String? = nil,
        defaultRoom: String? = nil
    ) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.colorHex = colorHex
        self.teacher = teacher
        self.defaultRoom = defaultRoom
    }

    public var displayShort: String { shortName ?? name }

    /// Calm, distinguishable colors for subject cards.
    public static let palette: [String] = [
        "#4F7DF3", "#E5484D", "#30A46C", "#F5A524", "#8E4EC6",
        "#12A594", "#D6409F", "#E2711D", "#3E63DD", "#6E56CF",
    ]
}

public enum LessonKind: String, Codable, Sendable, CaseIterable, Hashable {
    case lecture, seminar, lab, other

    public var titleRu: String {
        switch self {
        case .lecture: "Лекция"
        case .seminar: "Семинар"
        case .lab: "Лабораторная"
        case .other: "Занятие"
        }
    }
}

/// Which study weeks a rule applies to.
public enum WeekPattern: Hashable, Codable, Sendable {
    /// Every week.
    case every
    /// One position of an N-week cycle: 0 = week A, 1 = week B.
    case cycle(Int)
    /// Explicit study-week numbers, 1-based ("labs on weeks 3, 6 and 11").
    case weeks(Set<Int>)

    public func matches(weekNumber: Int, cycleLength: Int) -> Bool {
        switch self {
        case .every:
            return true
        case .cycle(let index):
            guard cycleLength > 1 else { return true }
            return LocalDay.mod(weekNumber - 1, cycleLength) == index
        case .weeks(let set):
            return set.contains(weekNumber)
        }
    }

    public var titleRu: String {
        switch self {
        case .every: return "Каждую неделю"
        case .cycle(let i): return i == 0 ? "Неделя А" : (i == 1 ? "Неделя Б" : "Неделя \(i + 1)")
        case .weeks(let s): return "Недели: " + WeekPattern.compactList(s)
        }
    }

    /// "1,2,3,5,7,8" -> "1–3, 5, 7–8"
    public static func compactList(_ set: Set<Int>) -> String {
        let sorted = set.sorted()
        var parts: [String] = []
        var i = 0
        while i < sorted.count {
            var j = i
            while j + 1 < sorted.count, sorted[j + 1] == sorted[j] + 1 { j += 1 }
            parts.append(i == j ? "\(sorted[i])" : "\(sorted[i])–\(sorted[j])")
            i = j + 1
        }
        return parts.joined(separator: ", ")
    }
}

/// A recurring lesson: "Chinese, Tuesday, 2nd pair, week A, room 301".
public struct LessonRule: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var subjectID: UUID
    public var weekday: Weekday
    public var slotID: UUID
    public var part: LessonPart
    public var pattern: WeekPattern
    public var kind: LessonKind?
    public var room: String?
    public var note: String?

    public init(
        id: UUID = UUID(),
        subjectID: UUID,
        weekday: Weekday,
        slotID: UUID,
        part: LessonPart = .full,
        pattern: WeekPattern = .every,
        kind: LessonKind? = nil,
        room: String? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.subjectID = subjectID
        self.weekday = weekday
        self.slotID = slotID
        self.part = part
        self.pattern = pattern
        self.kind = kind
        self.room = room
        self.note = note
    }
}

/// A dated term: start, end and days off.
public struct Semester: Hashable, Codable, Sendable {
    public var start: LocalDay
    public var end: LocalDay
    public var holidays: Set<LocalDay>

    public init(start: LocalDay, end: LocalDay, holidays: Set<LocalDay> = []) {
        self.start = start
        self.end = max(start, end)
        self.holidays = holidays
    }

    public func isStudyDay(_ day: LocalDay) -> Bool {
        day >= start && day <= end && !holidays.contains(day)
    }

    public var weekCount: Int { LocalDay.weeks(from: start, to: end) + 1 }
}

public enum ScheduleMode: Hashable, Codable, Sendable {
    /// Endless repeating timetable. `anchorDay` falls in week 1 (= week A).
    case simple(anchorDay: LocalDay)
    /// Dated term; week 1 is the week containing `start`.
    case semester(Semester)

    public var anchorMonday: LocalDay {
        switch self {
        case .simple(let d): d.mondayOfWeek
        case .semester(let s): s.start.mondayOfWeek
        }
    }

    public var semester: Semester? {
        if case .semester(let s) = self { return s }
        return nil
    }
}

/// A named timetable ("1 семестр", "Расписание Никиты").
public struct Timetable: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var mode: ScheduleMode
    /// 1 = same every week, 2 = A/B weeks.
    public var cycleLength: Int
    public var grid: BellGrid
    public var subjects: [Subject]
    public var rules: [LessonRule]
    public var isArchived: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        mode: ScheduleMode,
        cycleLength: Int = 1,
        grid: BellGrid = .standard,
        subjects: [Subject] = [],
        rules: [LessonRule] = [],
        isArchived: Bool = false
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.cycleLength = max(1, cycleLength)
        self.grid = grid
        self.subjects = subjects
        self.rules = rules
        self.isArchived = isArchived
    }

    public func subject(id: UUID) -> Subject? { subjects.first { $0.id == id } }

    /// 1-based study week number of `day` (may be ≤ 0 before the anchor in simple mode).
    public func weekNumber(of day: LocalDay) -> Int {
        LocalDay.weeks(from: mode.anchorMonday, to: day) + 1
    }

    /// 0 = A, 1 = B …
    public func cycleIndex(of day: LocalDay) -> Int {
        LocalDay.mod(weekNumber(of: day) - 1, cycleLength)
    }

    public func cycleTitle(of day: LocalDay) -> String? {
        guard cycleLength > 1 else { return nil }
        let i = cycleIndex(of: day)
        return i == 0 ? "А" : (i == 1 ? "Б" : "\(i + 1)")
    }

    /// Whether lessons happen on this day at all (semester bounds and holidays).
    public func isStudyDay(_ day: LocalDay) -> Bool {
        switch mode {
        case .simple: true
        case .semester(let s): s.isStudyDay(day)
        }
    }

    /// Re-anchor A/B so that `day` is in cycle position `index` without touching rules.
    public mutating func setCycleIndex(_ index: Int, for day: LocalDay) {
        guard case .simple = mode, cycleLength > 1 else { return }
        let current = cycleIndex(of: day)
        let shift = LocalDay.mod(index - current, cycleLength)
        // Moving the anchor back by `shift` weeks moves `day` forward by `shift` positions.
        mode = .simple(anchorDay: mode.anchorMonday.adding(days: -7 * shift))
    }
}
