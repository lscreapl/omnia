import Foundation

/// Sections of the open-task list by effective due day.
public enum TaskGroup: Int, CaseIterable, Sendable, Comparable {
    case overdue, today, tomorrow, week, later, undated

    public static func < (a: TaskGroup, b: TaskGroup) -> Bool { a.rawValue < b.rawValue }

    public var titleRu: String {
        switch self {
        case .overdue: "Просрочено"
        case .today: "Сегодня"
        case .tomorrow: "Завтра"
        case .week: "На неделе"
        case .later: "Позже"
        case .undated: "Без срока"
        }
    }

    public static func of(due: LocalDay?, today: LocalDay) -> TaskGroup {
        guard let due else { return .undated }
        switch LocalDay.days(from: today, to: due) {
        case ..<0: return .overdue
        case 0: return .today
        case 1: return .tomorrow
        case 2...7: return .week
        default: return .later
        }
    }

    /// Groups items (keeping only non-empty groups, in order); inside a group: by due day, then input order.
    public static func group<T>(_ items: [T], today: LocalDay, due: (T) -> LocalDay?) -> [(TaskGroup, [T])] {
        let keyed = items.enumerated().map { (i, item) in (i, item, due(item)) }
        let byGroup = Dictionary(grouping: keyed) { of(due: $0.2, today: today) }
        return TaskGroup.allCases.compactMap { g in
            guard let list = byGroup[g], !list.isEmpty else { return nil }
            let sorted = list.sorted { ($0.2?.dayNumber ?? .max, $0.0) < ($1.2?.dayNumber ?? .max, $1.0) }
            return (g, sorted.map(\.1))
        }
    }
}
