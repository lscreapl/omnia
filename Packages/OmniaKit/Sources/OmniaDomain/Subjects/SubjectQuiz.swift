import Foundation

/// "Тест по конспектам": multiple-choice questions written by AI from the subject's material.
public struct QuizQuestion: Hashable, Sendable, Identifiable {
    public var id: Int { number }
    public var number: Int
    public var question: String
    public var options: [String]
    /// Index into `options`.
    public var correct: Int
    public var explanation: String?

    public init(number: Int, question: String, options: [String], correct: Int, explanation: String? = nil) {
        self.number = number
        self.question = question
        self.options = options
        self.correct = correct
        self.explanation = explanation
    }

    public var correctText: String { options[correct] }
}

public enum SubjectQuiz {
    public static let letters: [Character] = ["А", "Б", "В", "Г"]

    public static func system(subject: String, count: Int) -> String {
        """
        Ты составляешь тест для студента по предмету «\(subject)» по его материалам ниже. \
        Сделай \(count) вопросов с четырьмя вариантами ответа, ровно один верный. Вопросы на понимание, \
        а не на мелочи; неверные варианты правдоподобные. Если материалов мало, добавь вопросы по основам предмета.
        Формат строго такой, без вступлений:
        ### 1
        Вопрос: <текст>
        А) <вариант>
        Б) <вариант>
        В) <вариант>
        Г) <вариант>
        Ответ: <буква>
        Пояснение: <одна фраза>
        """
    }

    public static func parse(_ text: String) -> [QuizQuestion] {
        var result: [QuizQuestion] = []
        var question: String?
        var options: [String] = []
        var answer: Int?
        var explanation: String?

        func flush() {
            defer { question = nil; options = []; answer = nil; explanation = nil }
            guard let q = question, options.count >= 2, let a = answer, a < options.count else { return }
            result.append(QuizQuestion(number: result.count + 1, question: q, options: options, correct: a, explanation: explanation))
        }

        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "**", with: "")
            if line.hasPrefix("#") {
                flush()
            } else if let rest = value(line, after: "Вопрос") {
                if question != nil, !options.isEmpty { flush() }
                question = rest
            } else if let rest = value(line, after: "Ответ") {
                answer = rest.first.flatMap { letter in letters.firstIndex(of: Character(letter.uppercased())) }
            } else if let rest = value(line, after: "Пояснение") {
                explanation = rest
            } else if let (i, rest) = option(line), question != nil, i == options.count {
                options.append(rest)
            }
        }
        flush()
        return result
    }

    static func value(_ line: String, after label: String) -> String? {
        guard line.lowercased().hasPrefix(label.lowercased()) else { return nil }
        let rest = line.dropFirst(label.count).drop { $0 == ":" || $0 == " " || $0 == "—" || $0 == "-" }
        let s = String(rest).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? nil : s
    }

    /// "А) текст", "Б. текст", "в) текст" (Latin A/B/C/D too, since models sometimes switch).
    static func option(_ line: String) -> (Int, String)? {
        guard line.count > 2, let first = line.first else { return nil }
        let latin: [Character] = ["A", "B", "C", "D"]
        let up = Character(first.uppercased())
        guard let i = letters.firstIndex(of: up) ?? latin.firstIndex(of: up) else { return nil }
        let second = line[line.index(after: line.startIndex)]
        guard second == ")" || second == "." else { return nil }
        let rest = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : (i, rest)
    }

    /// "4 из 5"-style result line.
    public static func scoreLine(right: Int, total: Int) -> String {
        let verdict: String
        switch total == 0 ? 0 : Double(right) / Double(total) {
        case 0.9...: verdict = "Отлично"
        case 0.7..<0.9: verdict = "Хорошо"
        case 0.5..<0.7: verdict = "Есть что повторить"
        default: verdict = "Стоит вернуться к конспектам"
        }
        return "\(right) из \(total). \(verdict)."
    }

    /// Missed questions as flashcards: question → correct answer (+ explanation).
    public static func flashcards(missed: [QuizQuestion]) -> [Flashcard] {
        missed.map { q in
            Flashcard(front: q.question, back: q.correctText + (q.explanation.map { "\n\($0)" } ?? ""))
        }
    }
}
