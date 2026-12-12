import Foundation
import Observation
import SwiftData
import OmniaData
import OmniaDomain

/// Which tasks repeat. Kept beside the database (task id → rule) so no schema change is needed.
@Observable
final class TaskRecurrenceStore {
    static let shared = TaskRecurrenceStore()
    private static let key = "omnia.tasks.recurrence.v1"

    private(set) var rules: [UUID: Recurrence] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([UUID: Recurrence].self, from: data) {
            rules = decoded
        }
    }

    func rule(for id: UUID) -> Recurrence? { rules[id] }

    func set(_ rule: Recurrence?, for id: UUID) {
        rules[id] = rule
        if let data = try? JSONEncoder().encode(rules) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// Marking tasks done in one place, so repeating tasks spawn their next copy everywhere.
enum TaskCompletion {
    static func toggle(_ task: TaskRecord, schedule: ScheduleModel, context: ModelContext) {
        setDone(!task.isDone, task, schedule: schedule, context: context)
    }

    static func setDone(_ done: Bool, _ task: TaskRecord, schedule: ScheduleModel, context: ModelContext) {
        task.isDone = done
        task.completedAt = done ? Date() : nil
        if done { spawnNext(after: task, schedule: schedule, context: context) }
        try? context.save()
        schedule.refreshWidgets()
    }

    private static func spawnNext(after task: TaskRecord, schedule: ScheduleModel, context: ModelContext) {
        let store = TaskRecurrenceStore.shared
        guard let rule = store.rule(for: task.id) else { return }
        let today = LocalDay.today()
        let next = TaskRecord(title: task.title, notes: task.notes, subjectID: task.subjectID)
        if rule == .nextLesson {
            guard let sid = task.subjectID, let lesson = schedule.nextLesson(subjectID: sid) else { return }
            schedule.pin(lesson)
            next.occurrenceID = lesson.id
            next.due = lesson.day
        } else {
            next.due = rule.next(after: task.due, today: today)
        }
        context.insert(next)
        store.set(rule, for: next.id)
        let steps = TaskSubtaskStore.shared.steps(for: task.id)
        if !steps.isEmpty { TaskSubtaskStore.shared.set(Subtasks.reset(steps), for: next.id) }
        store.set(nil, for: task.id)
    }
}
