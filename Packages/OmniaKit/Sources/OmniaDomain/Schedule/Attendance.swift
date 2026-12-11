import Foundation

public enum AttendanceStatus: String, Codable, Sendable, CaseIterable, Hashable {
    case present
    case late
    case absent
    case excused

    public var titleRu: String {
        switch self {
        case .present: "Был"
        case .late: "Опоздал"
        case .absent: "Не был"
        case .excused: "Уважительная"
        }
    }

    public var symbol: String {
        switch self {
        case .present: "checkmark.circle.fill"
        case .late: "clock.badge.exclamationmark"
        case .absent: "xmark.circle.fill"
        case .excused: "doc.text"
        }
    }

    /// Counted as attended for the rate.
    public var countsAsAttended: Bool { self == .present || self == .late }
}

public struct AttendanceStats: Hashable, Sendable {
    public var subjectID: UUID
    public var total: Int
    public var present: Int
    public var late: Int
    public var absent: Int
    public var excused: Int
    public var unmarked: Int

    /// Share of attended lessons among marked ones (excused lessons excluded), 0...1.
    public var rate: Double? {
        let denominator = present + late + absent
        guard denominator > 0 else { return nil }
        return Double(present + late) / Double(denominator)
    }

    /// Stats for lessons that happened up to and including `today`.
    public static func compute(
        lessons: [ResolvedLesson],
        marks: [UUID: AttendanceStatus],
        today: LocalDay
    ) -> [AttendanceStats] {
        var bySubject: [UUID: AttendanceStats] = [:]
        for lesson in lessons where lesson.day <= today && lesson.occurrence.status == .scheduled {
            let sid = lesson.subject.id
            var s = bySubject[sid] ?? AttendanceStats(subjectID: sid, total: 0, present: 0, late: 0, absent: 0, excused: 0, unmarked: 0)
            s.total += 1
            switch marks[lesson.id] {
            case .present: s.present += 1
            case .late: s.late += 1
            case .absent: s.absent += 1
            case .excused: s.excused += 1
            case nil: s.unmarked += 1
            }
            bySubject[sid] = s
        }
        return Array(bySubject.values)
    }
}
