import Foundation

/// "Где проседаю": one subject's warning signs across attendance, marks and homework.
public struct SubjectHealth: Hashable, Sendable, Identifiable {
    public enum Level: Int, Comparable, Sendable {
        case ok = 0, attention = 1, risk = 2
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    public var subjectID: UUID
    public var name: String
    public var level: Level
    /// Short reasons, worst first: "посещаемость 62%", "средний 2,8", "просрочено 2".
    public var reasons: [String]

    public var id: UUID { subjectID }

    public init(subjectID: UUID, name: String, level: Level, reasons: [String]) {
        self.subjectID = subjectID
        self.name = name
        self.level = level
        self.reasons = reasons
    }

    /// - Parameters:
    ///   - attendance: the subject's attendance so far (nil if never marked).
    ///   - grades: its marks.
    ///   - overdue: open tasks of the subject whose due day has passed.
    public static func assess(subjectID: UUID, name: String, attendance: AttendanceStats?,
                              grades: GradeSummary, overdue: Int) -> SubjectHealth {
        var found: [(Level, String)] = []
        if let a = attendance, let rate = a.rate {
            let percent = Int((rate * 100).rounded())
            if a.absencesLeft() == nil {
                found.append((.risk, "посещаемость \(percent)%"))
            } else if a.absencesLeft() == 0 {
                found.append((.attention, "пропускать больше нельзя"))
            }
        }
        if let r = grades.rounded, let avg = grades.averageText {
            if r <= 2 { found.append((.risk, "средний \(avg)")) }
            else if r == 3 { found.append((.attention, "средний \(avg)")) }
        }
        if overdue >= 3 { found.append((.risk, "просрочено \(overdue)")) }
        else if overdue > 0 { found.append((.attention, "просрочено \(overdue)")) }

        found.sort { $0.0 > $1.0 }
        return SubjectHealth(subjectID: subjectID, name: name, level: found.first?.0 ?? .ok, reasons: found.map(\.1))
    }

    /// Subjects that need a look, worst first, at most `limit`.
    public static func needingAttention(_ all: [SubjectHealth], limit: Int = 3) -> [SubjectHealth] {
        Array(all.filter { $0.level > .ok }
            .sorted { ($0.level, $0.reasons.count, $1.name) > ($1.level, $1.reasons.count, $0.name) }
            .prefix(limit))
    }
}

extension OmniaArchive {
    /// Subjects that need a look, computed from what the phone sent.
    public func subjectsNeedingAttention(today: LocalDay, limit: Int = 3) -> [SubjectHealth] {
        guard let tt = activeTimetable else { return [] }
        let start = tt.mode.semester?.start ?? today.adding(days: -180)
        let marks = Dictionary(attendance.map { ($0.occurrenceID, $0.status) }, uniquingKeysWith: { a, _ in a })
        let stats = Dictionary(AttendanceStats.compute(lessons: lessons(of: tt, from: start, through: today), marks: marks, today: today)
            .map { ($0.subjectID, $0) }, uniquingKeysWith: { a, _ in a })
        var overdue: [UUID: Int] = [:]
        for t in tasks where !t.isDone {
            if let sid = t.subjectID, let due = t.due, due < today { overdue[sid, default: 0] += 1 }
        }
        let all = tt.subjects.map { s in
            SubjectHealth.assess(subjectID: s.id, name: s.displayShort, attendance: stats[s.id],
                                 grades: GradeSummary(grades.filter { $0.subjectID == s.id }), overdue: overdue[s.id] ?? 0)
        }
        return SubjectHealth.needingAttention(all, limit: limit)
    }
}
