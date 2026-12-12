import Foundation

/// Terms with definitions from a recording summary: bullet lines "термин — определение"
/// under a "Термины" header. They become flashcards of the lesson's subject.
public enum SummaryTerms {
    public static func extract(_ summary: String) -> [Flashcard] {
        var result: [Flashcard] = []
        var inSection = false
        for raw in summary.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let plain = line.trimmingCharacters(in: CharacterSet(charactersIn: "*#_ "))
            let lower = plain.lowercased()
            if isHeader(lower) { inSection = true; continue }
            guard inSection else { continue }
            if line.isEmpty { if !result.isEmpty { inSection = false }; continue }
            if let item = SummaryTasks.bullet(line) {
                let text = item.replacingOccurrences(of: "**", with: "")
                if let card = Flashcards.parse(text).first { result.append(card) }
            } else if plain.hasSuffix(":") || SummaryTasks.startsNumberedHeader(plain) {
                inSection = false
            }
        }
        return result
    }

    static func isHeader(_ lower: String) -> Bool {
        let stripped = lower.drop { $0.isNumber || $0 == ")" || $0 == "." || $0 == " " }
        return ["термины", "понятия", "определения", "ключевые термины", "ключевые понятия"]
            .contains { stripped.hasPrefix($0) && (stripped.count == $0.count || stripped.dropFirst($0.count).first == ":") }
    }
}

/// "Карточки по лекции": AI writes question → answer cards from a lecture transcript.
public enum LectureCards {
    public static let count = 8

    public static let system = """
    Ты помогаешь студенту повторять лекцию. По тексту лекции (распознан из речи, возможны ошибки) составь \
    \(count) карточек для интервального повторения: короткий вопрос — короткий ответ (до 15 слов). \
    Только самое важное: определения, формулы, причины и следствия, даты. Без вступлений.
    Формат строго: одна карточка в строке, вопрос и ответ через « — ».
    """

    /// Transcripts can be long; the head of the lecture plus the summary is enough for cards.
    public static func request(transcript: String, summary: String?, limit: Int = 14_000) -> String {
        var s = ""
        if let summary, !summary.isEmpty { s += "Сводка:\n\(summary)\n\n" }
        let room = max(0, limit - s.count)
        s += "Текст лекции:\n" + (transcript.count > room ? String(transcript.prefix(room)) + "…" : transcript)
        return s
    }

    /// Cards from the reply; numbering and bullets are ignored, existing fronts skipped.
    public static func parse(_ reply: String, existing: [Flashcard] = []) -> [Flashcard] {
        let have = Set(existing.map { $0.front.lowercased() })
        let lines = Subtasks.split(reply.replacingOccurrences(of: "**", with: "")).joined(separator: "\n")
        var seen = Set<String>()
        return Flashcards.parse(lines, dashesOnly: true).filter { card in
            let key = card.front.lowercased()
            return !have.contains(key) && seen.insert(key).inserted
        }
    }
}
