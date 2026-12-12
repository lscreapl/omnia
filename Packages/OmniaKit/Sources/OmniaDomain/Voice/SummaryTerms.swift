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
