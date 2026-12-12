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

    /// Fits a narrow button.
    public var shortTitleRu: String {
        self == .excused ? "Уваж." : titleRu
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

    /// Attended and marked counts that make up `rate`.
    private var attendedCount: Int { present + late }
    private var markedCount: Int { present + late + absent }

    /// How many more lessons can be missed while staying at or above `percent`
    /// (nil when nothing is marked yet or the rate is already below).
    public func absencesLeft(percent: Int = 70) -> Int? {
        guard markedCount > 0, percent > 0 else { return nil }
        let slack = 100 * attendedCount - percent * markedCount
        return slack >= 0 ? slack / percent : nil
    }

    /// How many lessons in a row must be attended to get back to `percent` (0 when already there).
    public func attendToRecover(percent: Int = 70) -> Int {
        guard percent < 100 else { return absent > 0 ? Int.max : 0 }
        let deficit = percent * markedCount - 100 * attendedCount
        guard deficit > 0 else { return 0 }
        return (deficit + (100 - percent) - 1) / (100 - percent)
    }

    /// One-line hint about the attendance margin, in Russian.
    public func marginHint(percent: Int = 70) -> String? {
        guard markedCount > 0 else { return nil }
        if let left = absencesLeft(percent: percent) {
            if left == 0 { return "Запаса нет: следующий пропуск опустит ниже \(percent)%" }
            return "Можно пропустить ещё \(RussianPlural.count(left, "пару", "пары", "пар")) (порог \(percent)%)"
        }
        let need = attendToRecover(percent: percent)
        return "Ниже \(percent)%: чтобы вернуться, посети \(RussianPlural.count(need, "пару", "пары", "пар")) подряд"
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
