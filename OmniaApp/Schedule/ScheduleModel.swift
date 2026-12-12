import Foundation
import Observation
import WidgetKit
import SwiftData
import OmniaDomain
import OmniaData

/// State and actions of the schedule module. Every mutation goes through here,
/// persists via the repository and refreshes the widget snapshot.
@Observable
final class ScheduleModel {
    private let repository: ScheduleRepository

    private(set) var timetables: [Timetable] = []
    private(set) var active: Timetable?
    private(set) var stored: [LessonOccurrence] = []
    private(set) var marks: [UUID: AttendanceStatus] = [:]
    var lastError: String?
    var scheduleEnabled = true
    /// Morning reminders mention the day's weather when the weather module is on.
    var weatherEnabled = false

    init(repository: ScheduleRepository) {
        self.repository = repository
        reload()
    }

    func reload() {
        timetables = repository.timetables()
        active = repository.activeTimetable()
        stored = active.map { repository.storedOccurrences(of: $0.id) } ?? []
        marks = repository.attendance()
    }

    func widgetSnapshot(today: LocalDay = .today()) -> WidgetSnapshot {
        WidgetSnapshot.make(timetable: active, stored: stored, today: today, scheduleEnabled: scheduleEnabled)
    }

    /// Re-plans local notifications (also after a new forecast arrives).
    func refreshReminders() {
        var weather: [LocalDay: String] = [:]
        if weatherEnabled {
            for d in WeatherModel.shared.forecast?.daily ?? [] { weather[d.day] = d.briefRu }
        }
        ReminderScheduler.shared.refresh(lessons: scheduleEnabled ? lessons(from: .today(), through: .today().adding(days: ReminderPlanner.lessonHorizonDays)) : [],
                                         context: repository.context, weather: weather, extras: morningExtras(),
                                         subjectExtras: flashcardLines())
    }

    /// "Карточки: N к повторению" per subject, for the lesson reminders.
    private func flashcardLines() -> [UUID: String] {
        var out: [UUID: String] = [:]
        for (subjectID, cards) in FlashcardStore.shared.cards {
            let n = cards.filter { $0.isDue(today: .today()) }.count
            if n > 0 { out[subjectID] = "Карточки: \(n) к повторению" }
        }
        return out
    }

    /// Exam tickets and flashcards due, for the morning summary.
    private func morningExtras() -> [LocalDay: [String]] {
        var out = ticketLines()
        let cards = FlashcardStore.shared.cards.values.flatMap { $0 }
        for (day, line) in Flashcards.morningLines(cards, today: .today()) { out[day, default: []].append(line) }
        return out
    }

    /// "Билеты «…»: N на сегодня" for the mornings before exams that have tickets.
    private func ticketLines() -> [LocalDay: [String]] {
        let store = ExamTicketStore.shared
        guard !store.tickets.isEmpty else { return [:] }
        let open = (try? repository.context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        var out: [LocalDay: [String]] = [:]
        for t in open {
            let tickets = store.tickets(for: t.id)
            guard !tickets.isEmpty, let due = t.due else { continue }
            for (day, line) in ExamTickets.morningLines(examTitle: t.title, tickets: tickets, examDay: due, today: .today()) {
                out[day, default: []].append(line)
            }
        }
        return out
    }

    func refreshWidgets() {
        repository.writeWidgetSnapshot(scheduleEnabled: scheduleEnabled, grades: GradeStore.shared.grades,
                                        flashcards: FlashcardStore.shared.cards)
        WidgetCenter.shared.reloadAllTimelines()
        LessonActivity.update()
        refreshReminders()
        WeatherModel.shared.update(lessons: scheduleEnabled ? lessons(from: .today(), through: .today().adding(days: 8)) : [])
    }

    private func perform(_ body: () throws -> Void) {
        do {
            try body()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        reload()
        refreshWidgets()
    }

    // MARK: Queries

    func lessons(from: LocalDay, through: LocalDay) -> [ResolvedLesson] {
        guard let tt = active else { return [] }
        return ScheduleEngine.resolve(tt, stored: stored, from: from, through: through)
    }

    func visibleRange(days: [LocalDay]) -> TimeRange {
        guard let tt = active else { return TimeRange(start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 18)) }
        return ScheduleEngine.visibleRange(tt, stored: stored, days: days)
    }

    func upcoming(from day: LocalDay, time: TimeOfDay, limit: Int) -> [ResolvedLesson] {
        lessons(from: day, through: day.adding(days: 7))
            .filter { $0.occurrence.status == .scheduled && ($0.day > day || $0.time.end > time) }
            .prefix(limit)
            .map { $0 }
    }

    /// The next scheduled lesson of a subject that hasn't started yet (within ~2 months).
    func nextLesson(subjectID: UUID, after now: Date = Date()) -> ResolvedLesson? {
        let today = LocalDay(date: now)
        let time = TimeOfDay(date: now)
        return lessons(from: today, through: today.adding(days: 60))
            .first { $0.subject.id == subjectID && $0.occurrence.status == .scheduled && ($0.day > today || $0.time.start > time) }
    }

    func lesson(id: UUID, around day: LocalDay) -> ResolvedLesson? {
        lessons(from: day.adding(days: -60), through: day.adding(days: 60)).first { $0.id == id }
    }

    // MARK: Timetables

    func save(_ tt: Timetable, makeActive: Bool = false) {
        perform {
            try repository.save(tt, makeActive: makeActive)
            if tt.mode.semester != nil { try repository.materialize(tt) }
        }
    }

    func activate(_ id: UUID) {
        perform { try repository.setActive(id) }
    }

    func delete(_ id: UUID) {
        perform { try repository.delete(timetableID: id) }
    }

    /// Imports chatbot / exported JSON. Returns warnings for skipped lessons.
    @discardableResult
    func importJSON(_ text: String) throws -> [String] {
        let result = try TimetableImporter.decode(text)
        save(result.timetable, makeActive: true)
        return result.warnings
    }

    func createEmpty(name: String, cycleLength: Int) {
        let tt = Timetable(name: name, mode: .simple(anchorDay: .today()), cycleLength: cycleLength)
        save(tt, makeActive: true)
    }

    func createSample() {
        _ = try? importJSON(SampleData.timetableJSON(today: .today()))
    }

    // MARK: Rules

    func addRule(_ rule: LessonRule, newSubject: Subject?) {
        guard var tt = active else { return }
        if let s = newSubject { tt.subjects.append(s) }
        tt.rules.append(rule)
        save(tt)
    }

    func addOneOff(subject: Subject, isNew: Bool, day: LocalDay, slotID: UUID, part: LessonPart, room: String?) {
        guard var tt = active else { return }
        if isNew {
            tt.subjects.append(subject)
            save(tt)
        }
        let occ = ScheduleEngine.oneOff(timetableID: tt.id, subjectID: subject.id, day: day, slotID: slotID, part: part, room: room)
        perform { try repository.upsert(occ) }
    }

    func deleteRule(_ id: UUID) {
        guard var tt = active else { return }
        tt.rules.removeAll { $0.id == id }
        save(tt)
    }

    func updateActive(_ change: (inout Timetable) -> Void) {
        guard var tt = active else { return }
        change(&tt)
        save(tt)
    }

    // MARK: Lessons

    func move(_ lesson: ResolvedLesson, to day: LocalDay, slotID: UUID, part: LessonPart? = nil) {
        let moved = ScheduleEngine.move(lesson.occurrence, to: day, slotID: slotID, part: part)
        perform { try repository.upsert(moved) }
    }

    func setCancelled(_ lesson: ResolvedLesson, _ cancelled: Bool) {
        var o = lesson.occurrence
        o.status = cancelled ? .cancelled : .scheduled
        perform { try repository.upsert(o) }
    }

    func update(_ lesson: ResolvedLesson, room: String?, note: String?) {
        var o = lesson.occurrence
        o.room = room?.isEmpty == true ? nil : room
        o.note = note?.isEmpty == true ? nil : note
        perform { try repository.upsert(o) }
    }

    /// Back to what the rule says (keeps the id, attendance and homework).
    func resetToRule(_ lesson: ResolvedLesson) {
        guard let tt = active, let ruleID = lesson.occurrence.ruleID,
              let rule = tt.rules.first(where: { $0.id == ruleID }) else { return }
        var o = lesson.occurrence
        o.scheduledDay = o.originalDay
        o.slotID = rule.slotID
        o.part = rule.part
        o.status = .scheduled
        o.room = rule.room ?? tt.subject(id: rule.subjectID)?.defaultRoom
        perform { try repository.upsert(o) }
    }

    func remove(_ lesson: ResolvedLesson) {
        perform { try repository.remove(lesson.occurrence) }
    }

    func mark(_ lesson: ResolvedLesson, _ status: AttendanceStatus?) {
        perform { try repository.mark(lesson.occurrence, status) }
    }

    /// Pins a virtual occurrence so homework can reference it.
    func pin(_ lesson: ResolvedLesson) {
        guard lesson.isVirtual else { return }
        perform { try repository.upsert(lesson.occurrence) }
    }

    func attendanceStats(through today: LocalDay) -> [AttendanceStats] {
        guard let tt = active else { return [] }
        let start: LocalDay = tt.mode.semester?.start ?? today.adding(days: -180)
        return AttendanceStats.compute(lessons: lessons(from: start, through: today), marks: marks, today: today)
    }
}

enum SampleData {
    static func timetableJSON(today: LocalDay) -> String {
        """
        {
          "format": "omnia.timetable", "version": 1, "name": "Пример",
          "mode": { "type": "simple", "start": "\(today.iso)" },
          "cycleWeeks": 2,
          "subjects": [
            { "name": "Китайский язык", "short": "Китайский", "room": "301" },
            { "name": "Математический анализ", "short": "Матан" },
            { "name": "Физика" },
            { "name": "История" }
          ],
          "lessons": [
            { "subject": "Математический анализ", "day": "mon", "pair": 1, "kind": "lecture", "room": "Б-1" },
            { "subject": "Китайский язык", "day": "mon", "pair": 2, "kind": "seminar" },
            { "subject": "Физика", "day": "tue", "pair": 2, "weeks": "A", "kind": "lecture" },
            { "subject": "История", "day": "tue", "pair": 2, "weeks": "B", "kind": "lecture" },
            { "subject": "Китайский язык", "day": "tue", "pair": 3, "kind": "seminar" },
            { "subject": "Математический анализ", "day": "wed", "pair": 2, "kind": "seminar" },
            { "subject": "Физика", "day": "wed", "pair": 3, "part": "first", "kind": "lab" },
            { "subject": "Китайский язык", "day": "thu", "pair": 3, "kind": "seminar" },
            { "subject": "История", "day": "thu", "pair": 4, "kind": "seminar" },
            { "subject": "Физика", "day": "fri", "pair": 2, "kind": "seminar" },
            { "subject": "Китайский язык", "day": "fri", "pair": 4, "part": "second" }
          ]
        }
        """
    }
}
