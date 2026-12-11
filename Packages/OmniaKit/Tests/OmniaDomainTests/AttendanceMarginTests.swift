import Foundation
import Testing
@testable import OmniaDomain

@Suite struct AttendanceMarginTests {
    private func stats(present: Int, absent: Int, late: Int = 0) -> AttendanceStats {
        AttendanceStats(subjectID: UUID(), total: present + absent + late, present: present, late: late,
                        absent: absent, excused: 0, unmarked: 0)
    }

    @Test func margin() {
        // 9 of 10: can miss 2 more (9/12 = 75%), a third would be 9/13 ≈ 69%.
        #expect(stats(present: 9, absent: 1).absencesLeft() == 2)
        #expect(stats(present: 7, absent: 3).absencesLeft() == 0)
        #expect(stats(present: 7, absent: 3).marginHint()!.hasPrefix("Запаса нет"))
        #expect(stats(present: 9, absent: 1).marginHint() == "Можно пропустить ещё 2 пары (порог 70%)")
        #expect(stats(present: 0, absent: 0).marginHint() == nil)
    }

    @Test func recovery() {
        // 5 of 10: need j with (5+j)/(10+j) >= 0.7 → j = 7.
        let s = stats(present: 5, absent: 5)
        #expect(s.absencesLeft() == nil)
        #expect(s.attendToRecover() == 7)
        #expect(s.marginHint() == "Ниже 70%: чтобы вернуться, посети 7 пар подряд")
        #expect(stats(present: 2, absent: 1).attendToRecover() == 1)
        #expect(stats(present: 9, absent: 1).attendToRecover() == 0)
    }
}
