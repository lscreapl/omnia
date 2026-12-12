import Foundation

/// Small, precomputed data the app writes for the widget extension into the App Group.
/// The extension never opens the database, audio or keys.
public struct WidgetSnapshot: Codable, Sendable, Hashable {
    public static let currentVersion = 1
    public static let fileName = "widget-snapshot.json"

    public var version: Int
    public var generatedAt: Date
    public var timetableName: String?
    public var scheduleEnabled: Bool
    public var lessons: [Lesson]
    /// Open tasks due soon (nil in snapshots from older app versions).
    public var tasks: [TaskLine]?
    /// Average mark per subject (nil in snapshots from older app versions).
    public var grades: [GradeLine]?
    /// Flashcards due today and tomorrow (nil in snapshots from older app versions).
    public var cards: CardsInfo?

    /// Flashcards to review, for the "Карточки" widget. Covers `day` and the day after,
    /// so the widget stays right after midnight without the app.
    public struct CardsInfo: Codable, Sendable, Hashable {
        public struct Line: Codable, Sendable, Hashable, Identifiable {
            public var id: UUID
            public var front: String
            public var shortTitle: String
            public var colorHex: String
            public var dueDayNumber: Int

            public init(id: UUID, front: String, shortTitle: String, colorHex: String, dueDayNumber: Int) {
                self.id = id
                self.front = front
                self.shortTitle = shortTitle
                self.colorHex = colorHex
                self.dueDayNumber = dueDayNumber
            }
        }

        public var dayNumber: Int
        public var dueToday: Int
        public var dueTomorrow: Int
        /// A few due cards, earliest first.
        public var lines: [Line]

        public init(day: LocalDay, dueToday: Int, dueTomorrow: Int, lines: [Line]) {
            self.dayNumber = day.dayNumber
            self.dueToday = dueToday
            self.dueTomorrow = dueTomorrow
            self.lines = lines
        }

        /// nil when there are no cards at all.
        public static func make(subjects: [Subject], cards: [UUID: [Flashcard]], today: LocalDay, sample: Int = 8) -> CardsInfo? {
            let all = subjects.flatMap { s in (cards[s.id] ?? []).map { (s, $0) } }
            guard !all.isEmpty else { return nil }
            let tomorrow = today.adding(days: 1)
            let soon = all.filter { $0.1.isDue(today: tomorrow) }
                .map { s, c in
                    Line(id: c.id, front: c.front, shortTitle: s.displayShort, colorHex: s.colorHex,
                         dueDayNumber: min(c.dueDayNumber ?? today.dayNumber, tomorrow.dayNumber))
                }
                .sorted { ($0.dueDayNumber, $0.shortTitle) < ($1.dueDayNumber, $1.shortTitle) }
            let dueToday = soon.filter { $0.dueDayNumber <= today.dayNumber }.count
            return CardsInfo(day: today, dueToday: dueToday, dueTomorrow: soon.count, lines: Array(soon.prefix(sample)))
        }

        /// Due count on `day` (the snapshot's day or the next one); nil further ahead.
        public func dueCount(on day: LocalDay) -> Int? {
            switch day.dayNumber - dayNumber {
            case ...0: dueToday
            case 1: dueTomorrow
            default: nil
            }
        }

        public func lines(on day: LocalDay) -> [Line] { lines.filter { $0.dueDayNumber <= day.dayNumber } }
    }

    /// One subject's marks for the grades widget.
    public struct GradeLine: Codable, Sendable, Hashable, Identifiable {
        public var subjectID: UUID
        public var shortTitle: String
        public var colorHex: String
        /// "4,25"
        public var average: String
        /// What it rounds to, 2…5.
        public var rounded: Int
        /// Latest marks, newest first (at most 4).
        public var recent: [Int]

        public var id: UUID { subjectID }

        public init(subjectID: UUID, shortTitle: String, colorHex: String, average: String, rounded: Int, recent: [Int]) {
            self.subjectID = subjectID
            self.shortTitle = shortTitle
            self.colorHex = colorHex
            self.average = average
            self.rounded = rounded
            self.recent = recent
        }

        /// Subjects with marks, weakest first (then by name).
        public static func make(subjects: [Subject], grades: [Grade]) -> [GradeLine] {
            subjects.compactMap { s -> (Double, GradeLine)? in
                let list = grades.filter { $0.subjectID == s.id }.sorted { $0.dayNumber > $1.dayNumber }
                let sum = GradeSummary(list)
                guard let a = sum.average, let avg = sum.averageText, let r = sum.rounded else { return nil }
                return (a, GradeLine(subjectID: s.id, shortTitle: s.displayShort, colorHex: s.colorHex, average: avg,
                                     rounded: r, recent: list.prefix(4).map(\.value)))
            }
            .sorted { ($0.0, $0.1.shortTitle) < ($1.0, $1.1.shortTitle) }
            .map(\.1)
        }
    }

    public struct TaskLine: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var title: String
        /// Effective due day (follows a moved lesson).
        public var due: LocalDay?
        public var subject: String?
        public var colorHex: String?

        public init(id: UUID, title: String, due: LocalDay?, subject: String? = nil, colorHex: String? = nil) {
            self.id = id
            self.title = title
            self.due = due
            self.subject = subject
            self.colorHex = colorHex
        }
    }

    /// Tasks for the widget: overdue and due within `days`, soonest first.
    public func dueTasks(today: LocalDay, days: Int = 7) -> [TaskLine] {
        (tasks ?? [])
            .filter { $0.due.map { LocalDay.days(from: today, to: $0) <= days } ?? false }
            .sorted { ($0.due?.dayNumber ?? .max, $0.title) < ($1.due?.dayNumber ?? .max, $1.title) }
    }

    public struct Lesson: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var day: LocalDay
        public var start: TimeOfDay
        public var end: TimeOfDay
        public var pairNumber: Int
        public var part: LessonPart
        public var title: String
        public var shortTitle: String
        public var colorHex: String
        public var room: String?
        public var kind: LessonKind?
        public var isCancelled: Bool
        public var isMoved: Bool
        /// Open homework linked to this lesson (nil in snapshots from older app versions).
        public var homework: Int?

        public init(id: UUID, day: LocalDay, start: TimeOfDay, end: TimeOfDay, pairNumber: Int, part: LessonPart,
                    title: String, shortTitle: String, colorHex: String, room: String?, kind: LessonKind?,
                    isCancelled: Bool, isMoved: Bool, homework: Int? = nil) {
            self.homework = homework
            self.id = id
            self.day = day
            self.start = start
            self.end = end
            self.pairNumber = pairNumber
            self.part = part
            self.title = title
            self.shortTitle = shortTitle
            self.colorHex = colorHex
            self.room = room
            self.kind = kind
            self.isCancelled = isCancelled
            self.isMoved = isMoved
        }
    }

    public init(version: Int = WidgetSnapshot.currentVersion, generatedAt: Date, timetableName: String?,
                scheduleEnabled: Bool, lessons: [Lesson], tasks: [TaskLine]? = nil, grades: [GradeLine]? = nil,
                cards: CardsInfo? = nil) {
        self.grades = grades
        self.cards = cards
        self.version = version
        self.generatedAt = generatedAt
        self.timetableName = timetableName
        self.scheduleEnabled = scheduleEnabled
        self.lessons = lessons
        self.tasks = tasks
    }

    public static let empty = WidgetSnapshot(generatedAt: .distantPast, timetableName: nil, scheduleEnabled: true, lessons: [])

    /// Builds a snapshot covering `days` days from `today`.
    public static func make(
        timetable: Timetable?,
        stored: [LessonOccurrence],
        today: LocalDay,
        days: Int = 8,
        scheduleEnabled: Bool,
        homework: [UUID: Int] = [:],
        tasks: [HomeworkItem] = [],
        grades: [Grade] = [],
        flashcards: [UUID: [Flashcard]] = [:],
        now: Date = Date()
    ) -> WidgetSnapshot {
        guard let tt = timetable else {
            let lines = tasks.map { TaskLine(id: $0.id, title: $0.title, due: $0.dueDay) }
            return WidgetSnapshot(generatedAt: now, timetableName: nil, scheduleEnabled: scheduleEnabled, lessons: [], tasks: lines)
        }
        let resolved = ScheduleEngine.resolve(tt, stored: stored, from: today, through: today.adding(days: days - 1))
        let lessons = resolved.map { r in
            Lesson(id: r.id, day: r.day, start: r.time.start, end: r.time.end, pairNumber: r.slot.number,
                   part: r.occurrence.part, title: r.subject.name, shortTitle: r.subject.displayShort,
                   colorHex: r.subject.colorHex, room: r.occurrence.room, kind: r.occurrence.kind,
                   isCancelled: r.occurrence.status == .cancelled, isMoved: r.occurrence.isMoved,
                   homework: homework[r.id].flatMap { $0 > 0 ? $0 : nil })
        }
        // Linked homework follows its lesson; look further back too, for overdue ones.
        let around = ScheduleEngine.resolve(tt, stored: stored, from: today.adding(days: -60), through: today.adding(days: 60))
        let byID = Dictionary(around.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let lines = tasks.map { t -> TaskLine in
            let l = t.occurrenceID.flatMap { byID[$0] }
            return TaskLine(id: t.id, title: t.title, due: l?.day ?? t.dueDay,
                            subject: l?.subject.displayShort, colorHex: l?.subject.colorHex)
        }
        return WidgetSnapshot(generatedAt: now, timetableName: tt.name, scheduleEnabled: scheduleEnabled, lessons: lessons, tasks: lines,
                              grades: GradeLine.make(subjects: tt.subjects, grades: grades),
                              cards: CardsInfo.make(subjects: tt.subjects, cards: flashcards, today: today))
    }

    /// Lessons that haven't ended yet at `day`/`time`, cancelled ones excluded.
    public func upcoming(after day: LocalDay, time: TimeOfDay, limit: Int = 4) -> [Lesson] {
        Array(lessons
            .filter { !$0.isCancelled && ($0.day > day || ($0.day == day && $0.end > time)) }
            .prefix(limit))
    }

    /// The lesson worth a Live Activity at `now`: one in progress or starting within `lead` minutes,
    /// plus the one after it on the same day.
    public func liveLesson(at now: Date, lead: Int = 15, calendar: Calendar = .current) -> (lesson: Lesson, next: Lesson?)? {
        let day = LocalDay(date: now, calendar: calendar)
        let time = TimeOfDay(minutes: calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now))
        let soon = upcoming(after: day, time: time, limit: 2)
        guard let first = soon.first, first.day == day, first.start.minutes - time.minutes <= lead else { return nil }
        let next = soon.dropFirst().first.flatMap { $0.day == day ? $0 : nil }
        return (first, next)
    }

    public func lessons(on day: LocalDay) -> [Lesson] {
        lessons.filter { $0.day == day }
    }

    /// Moments the widget content changes (each lesson start and end), for the WidgetKit timeline.
    public func changeTimes(from day: LocalDay, calendar: Calendar = .current) -> [Date] {
        lessons.filter { $0.day >= day }
            .flatMap { [$0.day.date(at: $0.start, calendar: calendar), $0.day.date(at: $0.end, calendar: calendar)] }
            .compactMap { $0 }
            .sorted()
    }
}
