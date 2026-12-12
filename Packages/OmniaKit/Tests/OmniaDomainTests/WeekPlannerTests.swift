import Foundation
import Testing
@testable import OmniaDomain

@Suite struct WeekPlannerTests {
    let mon = LocalDay(year: 2026, month: 12, day: 14)

    @Test func lightestDaysFirst() {
        let ids = (0..<4).map { _ in UUID() }
        // Mon 4 lessons, Tue 1, Wed 0 + one task due, Thu 3; only 4 days considered.
        let plan = WeekPlanner.plan(undated: ids, today: mon, days: 4,
                                    lessonsPerDay: [mon: 4, mon.adding(days: 1): 1, mon.adding(days: 3): 3],
                                    tasksPerDay: [mon.adding(days: 2): 1])
        // Loads Mon 4, Tue 1, Wed 2, Thu 3 → Tue (3), Wed (4), Tue (5; tie with Thu goes earlier), Thu.
        #expect(plan[ids[0]] == mon.adding(days: 1))
        #expect(plan[ids[1]] == mon.adding(days: 2))
        #expect(plan[ids[2]] == mon.adding(days: 1))
        #expect(plan[ids[3]] == mon.adding(days: 3))
    }

    @Test func eveningSkipsToday() {
        let id = UUID()
        let plan = WeekPlanner.plan(undated: [id], today: mon, lessonsPerDay: [:], tasksPerDay: [:], includeToday: false)
        #expect(plan[id] == mon.adding(days: 1))
    }
}
