import Foundation

/// Recognises a note in the inbox that is really a mark: "получил 5 по физике", "четвёрка за эссе".
/// Stricter than `GradeCommand.value`, because inbox notes are free text ("2 пары", "5 задач").
public enum InboxGrade {
    static let words = ["пятерк", "пятерочк", "четверк", "тройк", "троечк", "двойк", "отлично", "неуд"]
    static let cues = ["оценк", "отметк", "получил", "поставил", "балл", "за контрольн", "за экзамен", "за зачет", "за тест"]

    public static func value(in text: String) -> Int? {
        let t = QuickTaskParser.norm(text)
        let tokens = t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        if tokens.contains(where: { tok in words.contains { tok.hasPrefix($0) } }) {
            return GradeCommand.value(in: text)
        }
        guard cues.contains(where: { t.contains($0) }) else { return nil }
        return tokens.lazy.compactMap { Int($0) }.first { (2...5).contains($0) }
    }
}
