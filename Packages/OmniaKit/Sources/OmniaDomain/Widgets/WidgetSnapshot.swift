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
                scheduleEnabled: Bool, lessons: [Lesson]) {
        self.version = version
        self.generatedAt = generatedAt
        self.timetableName = timetableName
        self.scheduleEnabled = scheduleEnabled
        self.lessons = lessons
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
        now: Date = Date()
    ) -> WidgetSnapshot {
        guard let tt = timetable else {
            return WidgetSnapshot(generatedAt: now, timetableName: nil, scheduleEnabled: scheduleEnabled, lessons: [])
        }
        let resolved = ScheduleEngine.resolve(tt, stored: stored, from: today, through: today.adding(days: days - 1))
        let lessons = resolved.map { r in
            Lesson(id: r.id, day: r.day, start: r.time.start, end: r.time.end, pairNumber: r.slot.number,
                   part: r.occurrence.part, title: r.subject.name, shortTitle: r.subject.displayShort,
                   colorHex: r.subject.colorHex, room: r.occurrence.room, kind: r.occurrence.kind,
                   isCancelled: r.occurrence.status == .cancelled, isMoved: r.occurrence.isMoved,
                   homework: homework[r.id].flatMap { $0 > 0 ? $0 : nil })
        }
        return WidgetSnapshot(generatedAt: now, timetableName: tt.name, scheduleEnabled: scheduleEnabled, lessons: lessons)
    }

    /// Lessons that haven't ended yet at `day`/`time`, cancelled ones excluded.
    public func upcoming(after day: LocalDay, time: TimeOfDay, limit: Int = 4) -> [Lesson] {
        Array(lessons
            .filter { !$0.isCancelled && ($0.day > day || ($0.day == day && $0.end > time)) }
            .prefix(limit))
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
