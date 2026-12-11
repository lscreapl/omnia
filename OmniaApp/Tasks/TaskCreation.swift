import Foundation
import SwiftData
import OmniaDomain
import OmniaData

/// Turns typed or dictated text into a task: due day and subject are recognised
/// ("…по физике к пятнице"), and homework is linked to the matching lesson so it follows moves.
enum TaskCreation {
    struct Plan {
        var title: String
        var due: LocalDay?
        var subject: Subject?
        var lesson: ResolvedLesson?

        /// "Физика · Пт 18.12, 2 пара" for previews.
        var summary: String? {
            var parts: [String] = []
            if let subject { parts.append(subject.displayShort) }
            if let day = lesson?.day ?? due {
                var s = "\(day.weekday.shortRu) \(day.day).\(String(format: "%02d", day.month))"
                if let lesson { s += ", \(lesson.slot.number) пара" }
                parts.append(s)
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    @MainActor
    static func plan(_ text: String, schedule: ScheduleModel, forcedSubjectID: UUID? = nil, now: Date = Date()) -> Plan {
        let today = LocalDay(date: now)
        let subjects = schedule.active?.subjects ?? []
        let parsed = QuickTaskParser.parse(text, today: today, subjects: subjects)
        let sid = forcedSubjectID ?? parsed.subjectID
        let subject = sid.flatMap { schedule.active?.subject(id: $0) }
        var lesson: ResolvedLesson?
        if let sid {
            if let due = parsed.due {
                lesson = schedule.lessons(from: due, through: due)
                    .first { $0.subject.id == sid && $0.occurrence.status == .scheduled }
            } else {
                lesson = schedule.nextLesson(subjectID: sid, after: now)
            }
        }
        return Plan(title: parsed.title, due: lesson?.day ?? parsed.due, subject: subject, lesson: lesson)
    }

    @MainActor
    @discardableResult
    static func create(_ plan: Plan, schedule: ScheduleModel, context: ModelContext) -> TaskRecord {
        if let lesson = plan.lesson { schedule.pin(lesson) } // fixes the id so the link survives moves
        let task = TaskRecord(title: plan.title, dueDay: plan.due, occurrenceID: plan.lesson?.id, subjectID: plan.subject?.id)
        context.insert(task)
        try? context.save()
        schedule.refreshWidgets() // widget homework marks + reminders
        return task
    }
}
