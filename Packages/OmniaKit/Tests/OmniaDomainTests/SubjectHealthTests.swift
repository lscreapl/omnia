import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubjectHealthTests {
    let sid = UUID()
    func att(present: Int, absent: Int) -> AttendanceStats {
        AttendanceStats(subjectID: sid, total: present + absent, present: present, late: 0, absent: absent, excused: 0, unmarked: 0)
    }
    func grades(_ v: [Int]) -> GradeSummary {
        GradeSummary(v.map { Grade(subjectID: sid, value: $0, day: LocalDay(year: 2026, month: 12, day: 1)) })
    }

    @Test func levels() {
        let ok = SubjectHealth.assess(subjectID: sid, name: "A", attendance: att(present: 9, absent: 1), grades: grades([5, 4]), overdue: 0)
        #expect(ok.level == .ok && ok.reasons.isEmpty)

        let risky = SubjectHealth.assess(subjectID: sid, name: "B", attendance: att(present: 5, absent: 5), grades: grades([3, 3, 4]), overdue: 1)
        #expect(risky.level == .risk)
        #expect(risky.reasons == ["посещаемость 50%", "средний 3,33", "просрочено 1"])

        let edge = SubjectHealth.assess(subjectID: sid, name: "C", attendance: att(present: 7, absent: 3), grades: grades([]), overdue: 4)
        #expect(edge.reasons == ["просрочено 4", "пропускать больше нельзя"])
    }

    @Test func ordering() {
        let a = SubjectHealth(subjectID: UUID(), name: "А", level: .attention, reasons: ["x"])
        let b = SubjectHealth(subjectID: UUID(), name: "Б", level: .risk, reasons: ["x"])
        let c = SubjectHealth(subjectID: UUID(), name: "В", level: .ok, reasons: [])
        #expect(SubjectHealth.needingAttention([a, b, c]).map(\.name) == ["Б", "А"])
    }

    @Test func fromArchive() throws {
        var a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        // The fixture has one absence (the cancelled lesson is not counted) and an overdue homework.
        a.grades = [Grade(subjectID: tt.subjects[0].id, value: 2, day: LocalDay(year: 2026, month: 12, day: 7))]
        let weak = a.subjectsNeedingAttention(today: LocalDay(year: 2026, month: 12, day: 20))
        #expect(weak.first?.reasons.contains("средний 2") == true)
    }
}
