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
    /// Morning overview of the day: lessons, homework and tasks due.
    public var morningEnabled: Bool
    public var morningTime: TimeOfDay
    /// "Пора выходить" before the first lesson of each day (travel time comes from weather settings).
    public var departureEnabled: Bool

    public init(
        lessonsEnabled: Bool = false,
        minutesBefore: Int = 10,
        homeworkEnabled: Bool = false,
        homeworkDaysBefore: Int = 1,
        homeworkTime: TimeOfDay = TimeOfDay(hour: 19),
        morningEnabled: Bool = false,
        morningTime: TimeOfDay = TimeOfDay(hour: 7, minute: 30),
        departureEnabled: Bool = false
    ) {
        self.departureEnabled = departureEnabled
        self.lessonsEnabled = lessonsEnabled
        self.minutesBefore = minutesBefore
        self.homeworkEnabled = homeworkEnabled
        self.homeworkDaysBefore = homeworkDaysBefore
        self.homeworkTime = homeworkTime
        self.morningEnabled = morningEnabled
        self.morningTime = morningTime
    }

    // Settings saved by older versions lack newer keys: fall back to defaults instead of failing.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ReminderSettings()
        lessonsEnabled = try c.decodeIfPresent(Bool.self, forKey: .lessonsEnabled) ?? d.lessonsEnabled
        minutesBefore = try c.decodeIfPresent(Int.self, forKey: .minutesBefore) ?? d.minutesBefore
        homeworkEnabled = try c.decodeIfPresent(Bool.self, forKey: .homeworkEnabled) ?? d.homeworkEnabled
        homeworkDaysBefore = try c.decodeIfPresent(Int.self, forKey: .homeworkDaysBefore) ?? d.homeworkDaysBefore
        homeworkTime = try c.decodeIfPresent(TimeOfDay.self, forKey: .homeworkTime) ?? d.homeworkTime
        morningEnabled = try c.decodeIfPresent(Bool.self, forKey: .morningEnabled) ?? d.morningEnabled
        morningTime = try c.decodeIfPresent(TimeOfDay.self, forKey: .morningTime) ?? d.morningTime
        departureEnabled = try c.decodeIfPresent(Bool.self, forKey: .departureEnabled) ?? d.departureEnabled
    }

    public var isAnyEnabled: Bool { lessonsEnabled || homeworkEnabled || morningEnabled || departureEnabled }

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
    public enum Kind: String, Sendable { case lesson, homework, morning, exam, departure }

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
        budget: Int = defaultBudget,
        weather: [LocalDay: String] = [:],
        morningExtras: [LocalDay: [String]] = [:],
        subjectExtras: [UUID: String] = [:],
        travelMinutes: Int = 40
    ) -> [PlannedReminder] {
        var result: [PlannedReminder] = []
        let byID = Dictionary(lessons.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        if settings.lessonsEnabled {
            for lesson in lessons where lesson.occurrence.status == .scheduled {
                guard let start = lesson.day.date(at: lesson.time.start, calendar: calendar) else { continue }
                let fire = start.addingTimeInterval(TimeInterval(-60 * max(0, settings.minutesBefore)))
                guard fire > now else { continue }
                result.append(lessonReminder(lesson, fire: fire, minutesBefore: settings.minutesBefore,
                                             extra: subjectExtras[lesson.subject.id]))
            }
        }

        if settings.departureEnabled {
            result += departureReminders(lessons: lessons, commute: travelMinutes, now: now,
                                         calendar: calendar, weather: weather)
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
            // Exams and tests get an early heads-up a week and three days ahead.
            for item in homework where UpcomingExams.isExam(item.title) {
                let linked = item.occurrenceID.flatMap { byID[$0] }
                guard let due = linked?.day ?? item.dueDay else { continue }
                for days in examLeadDays where days > max(0, settings.homeworkDaysBefore) {
                    guard let fire = due.adding(days: -days).date(at: settings.homeworkTime, calendar: calendar),
                          fire > now else { continue }
                    result.append(examReminder(item, due: due, daysBefore: days, fire: fire))
                }
            }
        }

        if settings.morningEnabled {
            result += morningReminders(lessons: lessons, homework: homework, byID: byID,
                                       settings: settings, now: now, calendar: calendar, weather: weather,
                                       extras: morningExtras)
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

    /// Days before an exam-like task to send a heads-up.
    public static let examLeadDays = [7, 3]

    // MARK: Content

    static func examReminder(_ h: HomeworkItem, due: LocalDay, daysBefore: Int, fire: Date) -> PlannedReminder {
        let title = "Через \(RussianPlural.count(daysBefore, "день", "дня", "дней")): \(h.title)"
        let body = UpcomingExams.Entry(id: h.id, title: h.title, day: due, daysLeft: daysBefore).dateLabel
        return PlannedReminder(
            id: makeID(kind: .exam, entity: h.id, fire: fire, content: title + body),
            kind: .exam, fireDate: fire, title: title, body: body, threadID: "omnia.homework"
        )
    }

    /// "Пора выходить" before the first held lesson of each day.
    static func departureReminders(lessons: [ResolvedLesson], commute: Int, now: Date, calendar: Calendar,
                                   weather: [LocalDay: String]) -> [PlannedReminder] {
        let held = lessons.filter { $0.occurrence.status == .scheduled }
        let firsts = Dictionary(grouping: held, by: \.day).compactMapValues { $0.min { $0.time.start < $1.time.start } }
        return firsts.values.sorted { $0.day < $1.day }.compactMap { l in
            guard let start = l.day.date(at: l.time.start, calendar: calendar) else { return nil }
            let fire = start.addingTimeInterval(TimeInterval(-60 * commute))
            guard fire > now else { return nil }
            var body = "\(l.subject.displayShort) в \(l.time.start)"
            if let room = l.occurrence.room, !room.isEmpty { body += ", ауд. \(room)" }
            if let w = weather[l.day] { body += "\n\(w)" }
            let title = "Пора выходить"
            return PlannedReminder(id: makeID(kind: .departure, entity: l.id, fire: fire, content: title + body),
                                   kind: .departure, fireDate: fire, title: title, body: body, threadID: "omnia.lessons")
        }
    }

    /// - Parameter extra: one more line about the subject ("Карточки: 5 к повторению").
    static func lessonReminder(_ l: ResolvedLesson, fire: Date, minutesBefore: Int, extra: String? = nil) -> PlannedReminder {
        let title = l.subject.displayShort
        var parts: [String] = []
        parts.append(minutesBefore <= 0 ? "Начинается сейчас" : "Через \(minutesBefore) мин, в \(l.time.start)")
        if let room = l.occurrence.room, !room.isEmpty { parts.append("ауд. \(room)") }
        if let kind = l.occurrence.kind { parts.append(kind.titleRu.lowercased()) }
        var body = parts.joined(separator: " · ")
        if l.occurrence.isMoved { body += "\nПеренесена с \(dayLabel(l.occurrence.originalDay))" }
        if let note = l.occurrence.note, !note.isEmpty { body += "\n\(note)" }
        if let extra, !extra.isEmpty { body += "\n\(extra)" }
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

    /// One overview per study day: "Сегодня 3 пары, с 10:40" / "Физика, Матан, Китайский · домашка: 2".
    static func morningReminders(lessons: [ResolvedLesson], homework: [HomeworkItem], byID: [UUID: ResolvedLesson],
                                 settings: ReminderSettings, now: Date, calendar: Calendar,
                                 weather: [LocalDay: String] = [:],
                                 extras: [LocalDay: [String]] = [:]) -> [PlannedReminder] {
        let scheduled = lessons.filter { $0.occurrence.status == .scheduled }
        let byDay = Dictionary(grouping: scheduled, by: \.day)
        var dueByDay: [LocalDay: Int] = [:]
        for h in homework {
            if let due = h.occurrenceID.flatMap({ byID[$0] })?.day ?? h.dueDay { dueByDay[due, default: 0] += 1 }
        }
        var result: [PlannedReminder] = []
        for day in Set(byDay.keys).union(dueByDay.keys).union(extras.keys).sorted() {
            guard let fire = day.date(at: settings.morningTime, calendar: calendar), fire > now else { continue }
            let dayLessons = (byDay[day] ?? []).sorted { $0.time.start < $1.time.start }
            let tasks = dueByDay[day] ?? 0
            let title: String
            var body: [String] = []
            if let first = dayLessons.first {
                title = "Сегодня \(RussianPlural.count(dayLessons.count, "пара", "пары", "пар")), с \(first.time.start)"
                var names: [String] = []
                for l in dayLessons where !names.contains(l.subject.displayShort) { names.append(l.subject.displayShort) }
                body.append(names.joined(separator: ", "))
                if dayLessons.contains(where: \.occurrence.isMoved) { body.append("есть переносы") }
            } else {
                title = "Сегодня пар нет"
            }
            if tasks > 0 { body.append("сдать: \(RussianPlural.count(tasks, "задание", "задания", "заданий"))") }
            var text = body.joined(separator: " · ")
            if let w = weather[day] { text = text.isEmpty ? w : "\(text)\n\(w)" }
            for line in extras[day] ?? [] { text = text.isEmpty ? line : "\(text)\n\(line)" }
            result.append(PlannedReminder(
                id: makeID(kind: .morning, entity: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)), fire: fire, content: title + text),
                kind: .morning, fireDate: fire, title: title, body: text, threadID: "omnia.morning"))
        }
        return result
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
