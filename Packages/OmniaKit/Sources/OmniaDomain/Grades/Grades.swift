import Foundation

/// One mark in the 2…5 scale. A test ("контрольная") can count twice.
public struct Grade: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var subjectID: UUID
    public var value: Int
    public var weight: Int
    public var dayNumber: Int
    public var note: String?
    /// The lesson the mark was given at, when entered from a lesson.
    public var lessonID: UUID?

    public init(id: UUID = UUID(), subjectID: UUID, value: Int, weight: Int = 1, day: LocalDay, note: String? = nil, lessonID: UUID? = nil) {
        self.id = id
        self.subjectID = subjectID
        self.value = min(5, max(2, value))
        self.weight = max(1, weight)
        self.dayNumber = day.dayNumber
        self.note = note
        self.lessonID = lessonID
    }

    public var day: LocalDay { LocalDay(dayNumber: dayNumber) }
}

/// Averages and "how many fives until the next mark" for a set of grades.
public struct GradeSummary: Equatable, Sendable {
    public let count: Int
    public let sum: Int
    public let weight: Int

    public init(_ grades: [Grade]) {
        count = grades.count
        sum = grades.reduce(0) { $0 + $1.value * $1.weight }
        weight = grades.reduce(0) { $0 + $1.weight }
    }

    public var average: Double? { weight == 0 ? nil : Double(sum) / Double(weight) }

    /// "4,25" — Russian decimal comma, at most two digits.
    public var averageText: String? {
        guard let a = average else { return nil }
        let hundredths = Int((a * 100).rounded())
        let whole = hundredths / 100, frac = hundredths % 100
        if frac == 0 { return "\(whole)" }
        if frac % 10 == 0 { return "\(whole),\(frac / 10)" }
        return "\(whole),\(frac < 10 ? "0" : "")\(frac)"
    }

    /// The final mark the average rounds to (x.5 rounds up, as teachers usually do).
    public var rounded: Int? {
        guard let a = average else { return nil }
        return min(5, max(2, Int((a + 1e-9 + 0.5).rounded(.down))))
    }

    /// How many more marks of `value` (weight 1) bring the average to at least `target`.
    /// 0 when it is already there; nil when `value` can never get there.
    public func needed(toReach target: Double, with value: Int = 5) -> Int? {
        if let a = average, a + 1e-9 >= target { return 0 }
        guard Double(value) > target + 1e-9 else { return nil }
        // (sum + n·v) / (w + n) ≥ t  ⇔  n ≥ (t·w − sum) / (v − t)
        let n = (target * Double(weight) - Double(sum)) / (Double(value) - target)
        return max(1, Int((n - 1e-9).rounded(.up)))
    }

    /// One calm line about the next step: "До «5»: ещё 2 пятёрки".
    public var hint: String? {
        guard let r = rounded else { return nil }
        if r == 5 { return "Выходит «5»" }
        guard let n = needed(toReach: Double(r) + 0.5) else { return nil }
        return "До «\(r + 1)»: ещё \(n) \(Grade.fivesRu(n))"
    }
}

extension Grade {
    /// "пятёрка / пятёрки / пятёрок" for a count.
    public static func fivesRu(_ n: Int) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "пятёрка" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "пятёрки" }
        return "пятёрок"
    }

    /// Grades received in [from, through], newest first.
    public static func between(_ grades: [Grade], from: LocalDay, through: LocalDay) -> [Grade] {
        grades.filter { $0.dayNumber >= from.dayNumber && $0.dayNumber <= through.dayNumber }
            .sorted { $0.dayNumber > $1.dayNumber }
    }
}

/// How the average moved over time: one point per day that got a mark.
public enum GradeTrend {
    public struct Point: Hashable, Sendable {
        public var day: LocalDay
        /// Cumulative weighted average up to and including this day.
        public var average: Double
    }

    public static func running(_ grades: [Grade]) -> [Point] {
        var sum = 0, weight = 0
        var out: [Point] = []
        for (dayNumber, group) in Dictionary(grouping: grades, by: \.dayNumber).sorted(by: { $0.key < $1.key }) {
            for g in group { sum += g.value * g.weight; weight += g.weight }
            out.append(Point(day: LocalDay(dayNumber: dayNumber), average: Double(sum) / Double(weight)))
        }
        return out
    }

    /// Change of the average over the last `days` (nil without marks before and inside the window).
    public static func change(_ grades: [Grade], today: LocalDay, days: Int = 14) -> Double? {
        let cutoff = today.adding(days: -days).dayNumber
        let before = grades.filter { $0.dayNumber <= cutoff }
        guard !before.isEmpty, before.count < grades.count,
              let old = GradeSummary(before).average, let now = GradeSummary(grades).average else { return nil }
        return now - old
    }
}
