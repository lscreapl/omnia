import Foundation
import Testing
@testable import OmniaDomain

/// A small A/B timetable used across tests. Week A starts Mon 2026-09-07.
struct Fixture {
    let grid = BellGrid.standard
    let chinese = Subject(name: "Китайский")
    let physics = Subject(name: "Физика")
    let tt: Timetable
    let chineseRule: LessonRule
    let labRule: LessonRule

    init(mode: ScheduleMode = .simple(anchorDay: LocalDay(year: 2026, month: 9, day: 7))) {
        let s1 = grid.slot(number: 1)!, s2 = grid.slot(number: 2)!, s4 = grid.slot(number: 4)!
        chineseRule = LessonRule(subjectID: chinese.id, weekday: .tuesday, slotID: s2.id, pattern: .cycle(0), room: "301")
        labRule = LessonRule(subjectID: physics.id, weekday: .thursday, slotID: s4.id, part: .secondHalf, pattern: .weeks([3, 6, 11]))
        let every = LessonRule(subjectID: physics.id, weekday: .monday, slotID: s1.id)
        tt = Timetable(name: "Тест", mode: mode, cycleLength: 2, grid: grid,
                       subjects: [chinese, physics], rules: [chineseRule, labRule, every])
    }

    static let weekA = LocalDay(year: 2026, month: 9, day: 7) // Monday, week 1 (A)
}

@Suite struct ScheduleEngineTests {
    @Test func deterministicIDs() {
        let r = UUID()
        let d = LocalDay(year: 2026, month: 9, day: 8)
        #expect(ScheduleEngine.occurrenceID(ruleID: r, day: d) == ScheduleEngine.occurrenceID(ruleID: r, day: d))
        #expect(ScheduleEngine.occurrenceID(ruleID: r, day: d) != ScheduleEngine.occurrenceID(ruleID: r, day: d.adding(days: 7)))
        #expect(ScheduleEngine.occurrenceID(ruleID: r, day: d) != ScheduleEngine.occurrenceID(ruleID: UUID(), day: d))
    }

    @Test func abWeeks() {
        let f = Fixture()
        let tueA = Fixture.weekA.adding(days: 1)
        let tueB = tueA.adding(days: 7)
        let a = ScheduleEngine.resolve(f.tt, stored: [], from: tueA, through: tueA)
        let b = ScheduleEngine.resolve(f.tt, stored: [], from: tueB, through: tueB)
        #expect(a.map(\.subject.name) == ["Китайский"])
        #expect(b.isEmpty)
        // Before the anchor: week 0 is B, week -1 is A.
        #expect(ScheduleEngine.resolve(f.tt, stored: [], from: tueA.adding(days: -7), through: tueA.adding(days: -7)).isEmpty)
        #expect(ScheduleEngine.resolve(f.tt, stored: [], from: tueA.adding(days: -14), through: tueA.adding(days: -14)).count == 1)
    }

    @Test func explicitWeekNumbers() {
        let f = Fixture()
        let labs = ScheduleEngine.resolve(f.tt, stored: [], from: Fixture.weekA, through: Fixture.weekA.adding(days: 7 * 12 - 1))
            .filter { $0.occurrence.ruleID == f.labRule.id }
        #expect(labs.map { f.tt.weekNumber(of: $0.day) } == [3, 6, 11])
        #expect(labs.allSatisfy { $0.day.weekday == .thursday && $0.occurrence.part == .secondHalf })
    }

    @Test func halfBoundariesAreExplicit() {
        let slot = BellSlot(number: 1, start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 10, minute: 35),
                            firstHalfEnd: TimeOfDay(hour: 9, minute: 45), secondHalfStart: TimeOfDay(hour: 9, minute: 50))
        #expect(slot.range(for: .firstHalf) == TimeRange(start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 9, minute: 45)))
        #expect(slot.range(for: .secondHalf) == TimeRange(start: TimeOfDay(hour: 9, minute: 50), end: TimeOfDay(hour: 10, minute: 35)))
        let plain = BellSlot(number: 2, start: TimeOfDay(hour: 11), end: TimeOfDay(hour: 12, minute: 30))
        #expect(plain.range(for: .firstHalf).end == TimeOfDay(hour: 11, minute: 45))
    }

    /// The prototype scenario: a lesson on Tuesday moves to Thursday, keeps its id.
    @Test func moveKeepsIdentity() throws {
        let f = Fixture()
        let tue = Fixture.weekA.adding(days: 1)
        let thu = Fixture.weekA.adding(days: 3)
        let original = try #require(ScheduleEngine.resolve(f.tt, stored: [], from: tue, through: tue).first)
        #expect(original.isVirtual)

        let slot5 = f.grid.slot(number: 5)!
        let moved = ScheduleEngine.move(original.occurrence, to: thu, slotID: slot5.id)
        let week = ScheduleEngine.resolve(f.tt, stored: [moved], from: Fixture.weekA, through: Fixture.weekA.adding(days: 6))

        let chinese = week.filter { $0.subject.id == f.chinese.id }
        #expect(chinese.count == 1)
        #expect(chinese[0].id == original.id)
        #expect(chinese[0].day == thu)
        #expect(chinese[0].slot.number == 5)
        #expect(chinese[0].occurrence.isMoved)
        #expect(!chinese[0].isVirtual)
        // Moving into the next week: shows there, not in the original week.
        let far = ScheduleEngine.move(original.occurrence, to: thu.adding(days: 7))
        #expect(ScheduleEngine.resolve(f.tt, stored: [far], from: Fixture.weekA, through: Fixture.weekA.adding(days: 6))
            .filter { $0.subject.id == f.chinese.id }.isEmpty)
        #expect(ScheduleEngine.resolve(f.tt, stored: [far], from: thu.adding(days: 7), through: thu.adding(days: 7)).count == 1)
    }

    @Test func removedTombstoneHides() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        var occ = try #require(ScheduleEngine.resolve(f.tt, stored: [], from: mon, through: mon).first).occurrence
        occ.status = .removed
        #expect(ScheduleEngine.resolve(f.tt, stored: [occ], from: mon, through: mon).isEmpty)
        occ.status = .cancelled
        #expect(ScheduleEngine.resolve(f.tt, stored: [occ], from: mon, through: mon).count == 1)
        #expect(ScheduleEngine.resolve(f.tt, stored: [occ], from: mon, through: mon, includeCancelled: false).isEmpty)
    }

    @Test func semesterMaterializesWithSameIDs() {
        let start = LocalDay(year: 2026, month: 9, day: 1)
        let end = start.adding(days: 18 * 7 - 1)
        let holiday = LocalDay(year: 2026, month: 11, day: 2) // a Monday
        let f = Fixture(mode: .semester(Semester(start: start, end: end, holidays: [holiday])))
        let all = ScheduleEngine.materialize(f.tt)
        #expect(!all.isEmpty)
        #expect(all.allSatisfy { $0.originalDay >= start && $0.originalDay <= end })
        #expect(!all.contains { $0.originalDay == holiday })
        let virtual = ScheduleEngine.virtualOccurrences(of: f.tt, from: start, through: end)
        #expect(Set(all.map(\.id)) == Set(virtual.map(\.id)))
        // Nothing outside the semester.
        #expect(ScheduleEngine.resolve(f.tt, stored: [], from: end.adding(days: 1), through: end.adding(days: 30)).isEmpty)
        // Stored + virtual don't duplicate.
        let week = ScheduleEngine.resolve(f.tt, stored: all, from: start, through: start.adding(days: 6))
        #expect(Set(week.map(\.id)).count == week.count)
    }

    @Test func oneOffLesson() {
        let f = Fixture()
        let fri = Fixture.weekA.adding(days: 4)
        let extra = ScheduleEngine.oneOff(timetableID: f.tt.id, subjectID: f.chinese.id, day: fri, slotID: f.grid.slot(number: 3)!.id)
        let r = ScheduleEngine.resolve(f.tt, stored: [extra], from: fri, through: fri)
        #expect(r.count == 1)
        #expect(!r[0].occurrence.isMoved)
    }

    /// The axis spans the whole week even if visible days start later.
    @Test func visibleRangeUsesWholeWeek() {
        let f = Fixture()
        let thu = Fixture.weekA.adding(days: 3), fri = thu.adding(days: 1), sat = thu.adding(days: 2)
        let range = ScheduleEngine.visibleRange(f.tt, stored: [], days: [thu, fri, sat])
        #expect(range.start == TimeOfDay(hour: 9)) // Monday's 1st pair
    }

    @Test func setCycleIndexReanchors() {
        var tt = Fixture().tt
        let day = LocalDay(year: 2026, month: 12, day: 10)
        tt.setCycleIndex(1, for: day)
        #expect(tt.cycleIndex(of: day) == 1)
        tt.setCycleIndex(0, for: day)
        #expect(tt.cycleIndex(of: day) == 0)
        #expect(tt.cycleIndex(of: day.adding(days: 7)) == 1)
    }
}
