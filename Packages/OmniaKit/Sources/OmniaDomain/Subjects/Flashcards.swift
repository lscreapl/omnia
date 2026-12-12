import Foundation

/// A question/answer card for spaced repetition (Leitner boxes).
public struct Flashcard: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var front: String
    public var back: String
    /// 0 = new, 1…5 = how well it is known.
    public var box: Int
    /// Day it is due again (nil = new, due now).
    public var dueDayNumber: Int?

    public init(id: UUID = UUID(), front: String, back: String, box: Int = 0, due: LocalDay? = nil) {
        self.id = id
        self.front = front
        self.back = back
        self.box = box
        self.dueDayNumber = due?.dayNumber
    }

    public var due: LocalDay? { dueDayNumber.map(LocalDay.init(dayNumber:)) }

    public func isDue(today: LocalDay) -> Bool { (dueDayNumber ?? .min) <= today.dayNumber }

    /// Days until the next review after landing in `box`.
    public static let intervals = [0, 1, 3, 7, 16, 35]

    /// "Знаю" moves the card up a box, "Не знаю" sends it back to box 1 for tomorrow.
    public func answered(knew: Bool, today: LocalDay) -> Flashcard {
        var c = self
        c.box = knew ? min(5, box + 1) : 1
        c.dueDayNumber = today.adding(days: Self.intervals[c.box]).dayNumber
        return c
    }
}

public enum Flashcards {
    /// One card per line: "вопрос — ответ", "вопрос - ответ", "вопрос: ответ" or "вопрос\tответ".
    /// `dashesOnly` skips "вопрос: ответ", for free text like lesson notes ("Контрольная: принести калькулятор").
    public static func parse(_ text: String, dashesOnly: Bool = false) -> [Flashcard] {
        let separators = dashesOnly ? ["\t", " — ", " – ", " - "] : ["\t", " — ", " – ", " - ", ": ", ";"]
        return text.split(whereSeparator: \.isNewline).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            for sep in separators {
                if let r = line.range(of: sep) {
                    let front = line[..<r.lowerBound].trimmingCharacters(in: .whitespaces)
                    let back = line[r.upperBound...].trimmingCharacters(in: .whitespaces)
                    if !front.isEmpty && !back.isEmpty { return Flashcard(front: front, back: back) }
                }
            }
            return nil
        }
    }

    /// "вопрос — ответ" lines, readable and importable back.
    public static func export(_ cards: [Flashcard]) -> String {
        cards.map { "\($0.front) — \($0.back)" }.joined(separator: "\n")
    }

    /// Due cards, most forgotten first, at most `limit`.
    public static func session(_ cards: [Flashcard], today: LocalDay, limit: Int = 20) -> [Flashcard] {
        Array(cards.filter { $0.isDue(today: today) }
            .sorted { ($0.box, $0.dueDayNumber ?? .min) < ($1.box, $1.dueDayNumber ?? .min) }
            .prefix(limit))
    }

    /// "12 карточек · 5 к повторению"
    public static func caption(_ cards: [Flashcard], today: LocalDay) -> String {
        let due = cards.filter { $0.isDue(today: today) }.count
        let total = RussianPlural.count(cards.count, "карточка", "карточки", "карточек")
        return due == 0 ? total + " · всё повторено" : total + " · \(due) к повторению"
    }

    /// Morning-summary lines for the next `days` days: "Карточки: 12 к повторению".
    public static func morningLines(_ cards: [Flashcard], today: LocalDay, days: Int = 7) -> [LocalDay: String] {
        var out: [LocalDay: String] = [:]
        for i in 0..<days {
            let d = today.adding(days: i)
            let n = cards.filter { $0.isDue(today: d) }.count
            if n > 0 { out[d] = "Карточки: \(n) к повторению" }
        }
        return out
    }
}
