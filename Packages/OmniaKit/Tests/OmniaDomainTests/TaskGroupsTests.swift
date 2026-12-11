import Testing
@testable import OmniaDomain

@Suite struct TaskGroupsTests {
    let today = LocalDay(year: 2026, month: 12, day: 11)

    @Test func groupsInOrder() {
        let items: [(String, LocalDay?)] = [
            ("a", nil), ("b", today.adding(days: 3)), ("c", today.adding(days: -1)),
            ("d", today), ("e", today.adding(days: 1)), ("f", today.adding(days: 30)), ("g", today.adding(days: -5)),
        ]
        let groups = TaskGroup.group(items, today: today) { $0.1 }
        #expect(groups.map(\.0) == [.overdue, .today, .tomorrow, .week, .later, .undated])
        #expect(groups[0].1.map(\.0) == ["g", "c"])
    }

    @Test func emptyGroupsAreSkipped() {
        let groups = TaskGroup.group([("x", today)], today: today) { $0.1 }
        #expect(groups.map(\.0) == [.today])
    }
}
