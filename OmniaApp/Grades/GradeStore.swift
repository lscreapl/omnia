import Foundation
import Observation
import OmniaDomain

/// Marks per subject. Kept beside the database so no schema change is needed.
@Observable
final class GradeStore {
    static let shared = GradeStore()
    private static let key = "omnia.grades.v1"

    private(set) var grades: [Grade] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([Grade].self, from: data) {
            grades = decoded
        }
    }

    func grades(subjectID: UUID) -> [Grade] {
        grades.filter { $0.subjectID == subjectID }.sorted { $0.dayNumber > $1.dayNumber }
    }

    func summary(subjectID: UUID) -> GradeSummary { GradeSummary(grades(subjectID: subjectID)) }

    func grade(lessonID: UUID) -> Grade? { grades.first { $0.lessonID == lessonID } }

    func add(_ grade: Grade) {
        grades.append(grade)
        save()
    }

    func remove(id: UUID) {
        grades.removeAll { $0.id == id }
        save()
    }

    /// One mark per lesson: tapping the same value again clears it.
    func toggle(value: Int, lesson: ResolvedLesson) {
        if let old = grade(lessonID: lesson.id) {
            remove(id: old.id)
            if old.value == value { return }
        }
        add(Grade(subjectID: lesson.subject.id, value: value, day: lesson.day, lessonID: lesson.id))
    }

    func thisWeek(today: LocalDay = .today()) -> [Int] {
        Grade.between(grades, from: today.adding(days: -6), through: today).map(\.value)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(grades) { UserDefaults.standard.set(data, forKey: Self.key) }
        // Deferred: the screenshot seed writes marks while the app model is still being created.
        Task { @MainActor in AppEnvironment.model.schedule.refreshWidgets() }
    }
}
