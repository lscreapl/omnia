import Foundation

/// "Распланировать неделю": spreads tasks without a date over the lightest days ahead.
/// A day's load counts its lessons and the tasks already due on it (a task weighs two lessons).
public enum WeekPlanner {
    public static let taskWeight = 2

    /// - Parameters:
    ///   - undated: tasks to place, in priority order (oldest first).
    ///   - lessonsPerDay: scheduled lessons per day.
    ///   - tasksPerDay: open tasks already due per day.
    ///   - includeToday: false in the evening, when today is effectively over.
    /// - Returns: the day chosen for each task.
    public static func plan(undated: [UUID], today: LocalDay, days: Int = 7,
                            lessonsPerDay: [LocalDay: Int], tasksPerDay: [LocalDay: Int],
                            includeToday: Bool = true) -> [UUID: LocalDay] {
        let first = includeToday ? today : today.adding(days: 1)
        let candidates = (0..<max(1, days)).map { first.adding(days: $0) }
        var load = Dictionary(uniqueKeysWithValues: candidates.map {
            ($0, (lessonsPerDay[$0] ?? 0) + taskWeight * (tasksPerDay[$0] ?? 0))
        })
        var result: [UUID: LocalDay] = [:]
        for id in undated {
            // Lightest day; ties go to the earlier one.
            guard let day = candidates.min(by: { (load[$0]!, $0) < (load[$1]!, $1) }) else { break }
            result[id] = day
            load[day, default: 0] += taskWeight
        }
        return result
    }
}
