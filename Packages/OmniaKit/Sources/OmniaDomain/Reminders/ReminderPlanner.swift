import Foundation

/// What the user wants to be reminded about. Stored as JSON in UserDefaults.
public struct ReminderSettings: Codable, Hashable, Sendable {
    public static let defaultsKey = "reminders.settings.v1"

    /// Remind before every scheduled lesson.
    public var lessonsEnabled: Bool
    /// How many minutes before the start.
    public var minutesBefore: Int
    /// Remind about open homework / tasks that have a due day.
    public var homeworkEnabled: Bool
    /// 0 = on the due day, 1 = the evening before, ...
    public var homeworkDaysBefore: Int
    /// Wall-clock time of the homework reminder.
    public var homeworkTime: TimeOfDay

    public init(
        lessonsEnabled: Bool = false,
        minutesBefore: Int = 10,
        homeworkEnabled: Bool = false,
        homeworkDaysBefore: Int = 1,
        homeworkTime: TimeOfDay = TimeOfDay(hour: 19)
    ) {
        self.lessonsEnabled = lessonsEnabled
        self.minutesBefore = minutesBefore
        self.homeworkEnabled = homeworkEnabled
        self.homeworkDaysBefore = homeworkDaysBefore
        self.homeworkTime = homeworkTime
    }

    public var isAnyEnabled: Bool { lessonsEnabled || homeworkEnabled }

    public static let minuteChoices = [0, 5, 10, 15, 20, 30, 45, 60, 90]
}

/// An open task with a due day, as the planner sees it.
public struct HomeworkItem: Hashable, Sendable {
    public var id: UUID
    public var title: String
    public var dueDay: LocalDay?
    /// The lesson it belongs to. When that lesson is moved, the reminder follows it.
    public var occurrenceID: UUID?

    public init(id: UUID, title: String, dueDay: LocalDay?, occurrenceID: UUID? = nil) {
        self.id = id
        self.title = title
        self.dueDay = dueDay
        self.occurrenceID = occurrenceID
    }
}

/// One local notification to schedule.
public struct PlannedReminder: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case lesson, homework }

    /// Stable for identical content: changes whenever time or text changes,
    /// so the scheduler only touches what actually changed.
    public var id: String
    public var kind: Kind
    public var fireDate: Date
    public var title: String
    public var body: String
    /// Groups notifications in Notification Center.
    public var threadID: String
}

public enum ReminderPlanner {
    /// iOS keeps at most 64 pending local notifications per app.
    public static let systemLimit = 64
    /// Leave a few slots for one-off notifications (e.g. "transcription ready").
    public static let defaultBudget = 60
    /// Identifier prefix of everything the planner owns.
    public static let idPrefix = "omnia.reminder."
    /// How far ahead lessons are planned.
    public static let lessonHorizonDays = 14

    /// The reminders to have pending right now, soonest first, at most `budget`.
    ///
    /// - Parameters:
    ///   - lessons: resolved lessons covering at least today...today+horizon
    ///     (moves already applied; cancelled and removed ones are skipped here).
    ///   - homework: open tasks.
    public static func plan(
        lessons: [ResolvedLesson],
        homework: [HomeworkItem],
        settings: ReminderSettings,
        now: Date,
        calendar: Calendar = .current,
        budget: Int = defaultBudget
    ) -> [PlannedReminder] {
        var result: [PlannedReminder] = []
        let byID = Dictionary(lessons.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        if settings.lessonsEnabled {
            for lesson in lessons where lesson.occurrence.status == .scheduled {
                guard let start = lesson.day.date(at: lesson.time.start, calendar: calendar) else { continue }
                let fire = start.addingTimeInterval(TimeInterval(-60 * max(0, settings.minutesBefore)))
                guard fire > now else { continue }
                result.append(lessonReminder(lesson, fire: fire, minutesBefore: settings.minutesBefore))
            }
        }

        if settings.homeworkEnabled {
            for item in homework {
                // A linked lesson that moved wins over the stored due day.
                let linked = item.occurrenceID.flatMap { byID[$0] }
                guard let due = linked?.day ?? item.dueDay else { continue }
                let day = due.adding(days: -max(0, settings.homeworkDaysBefore))
                guard let fire = day.date(at: settings.homeworkTime, calendar: calendar), fire > now else { continue }
                result.append(homeworkReminder(item, due: due, linked: linked, fire: fire, settings: settings))
            }
        }

        result.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        return Array(result.prefix(max(0, min(budget, systemLimit))))
    }

    /// What to remove and add, given the identifiers already pending.
    /// Identifiers outside `idPrefix` are never touched.
    public static func diff(pending: [String], planned: [PlannedReminder]) -> (remove: [String], add: [PlannedReminder]) {
        let ours = Set(pending.filter { $0.hasPrefix(idPrefix) })
        let wanted = Set(planned.map(\.id))
        let remove = ours.subtracting(wanted).sorted()
        let add = planned.filter { !ours.contains($0.id) }
        return (remove, add)
    }

    // MARK: Content

    static func lessonReminder(_ l: ResolvedLesson, fire: Date, minutesBefore: Int) -> PlannedReminder {
        let title = l.subject.displayShort
        var parts: [String] = []
        parts.append(minutesBefore <= 0 ? "Начинается сейчас" : "Через \(minutesBefore) мин, в \(l.time.start)")
        if let room = l.occurrence.room, !room.isEmpty { parts.append("ауд. \(room)") }
        if let kind = l.occurrence.kind { parts.append(kind.titleRu.lowercased()) }
        var body = parts.joined(separator: " · ")
        if l.occurrence.isMoved { body += "\nПеренесена с \(dayLabel(l.occurrence.originalDay))" }
        if let note = l.occurrence.note, !note.isEmpty { body += "\n\(note)" }
        return PlannedReminder(
            id: makeID(kind: .lesson, entity: l.id, fire: fire, content: title + body),
            kind: .lesson, fireDate: fire, title: title, body: body, threadID: "omnia.lessons"
        )
    }

    static func homeworkReminder(_ h: HomeworkItem, due: LocalDay, linked: ResolvedLesson?,
                                 fire: Date, settings: ReminderSettings) -> PlannedReminder {
        let when: String
        switch LocalDay.days(from: due.adding(days: -max(0, settings.homeworkDaysBefore)), to: due) {
        case 0: when = "сегодня"
        case 1: when = "завтра"
        default: when = dayLabel(due)
        }
        var title = "Задание на \(when)"
        if let linked { title = "\(linked.subject.displayShort): задание на \(when)" }
        let body = h.title
        return PlannedReminder(
            id: makeID(kind: .homework, entity: h.id, fire: fire, content: title + body),
            kind: .homework, fireDate: fire, title: title, body: body, threadID: "omnia.homework"
        )
    }

    /// "Пн 14.09"
    static func dayLabel(_ d: LocalDay) -> String {
        d.weekday.shortRu + " " + String(format: "%02d.%02d", d.day, d.month)
    }

    static func makeID(kind: PlannedReminder.Kind, entity: UUID, fire: Date, content: String) -> String {
        let seconds = Int64(fire.timeIntervalSince1970.rounded())
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in Array("\(seconds)|\(content)".utf8) {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01B3
        }
        return "\(idPrefix)\(kind.rawValue).\(entity.uuidString).\(String(h, radix: 16))"
    }
}
