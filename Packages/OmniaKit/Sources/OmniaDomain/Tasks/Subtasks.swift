import Foundation

/// One step of a task ("прочитать §3", "решить №5").
public struct Subtask: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var isDone: Bool

    public init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

public enum Subtasks {
    /// "2/5", or nil for a task without steps.
    public static func caption(_ steps: [Subtask]) -> String? {
        steps.isEmpty ? nil : "\(steps.filter(\.isDone).count)/\(steps.count)"
    }

    public static func allDone(_ steps: [Subtask]) -> Bool { !steps.isEmpty && steps.allSatisfy(\.isDone) }

    /// Turns pasted text into steps: one per line, list markers removed.
    /// "1. Прочитать\n- решить №5\n• [ ] конспект" → ["Прочитать", "решить №5", "конспект"]
    public static func split(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { raw in
            var s = raw.trimmingCharacters(in: .whitespaces)
            for marker in ["- [ ]", "- [x]", "[ ]", "[x]", "-", "•", "*", "–", "—", "☐", "☑"] where s.hasPrefix(marker) {
                s = String(s.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
                break
            }
            if s.hasPrefix("[ ]") || s.hasPrefix("[x]") { s = String(s.dropFirst(3)).trimmingCharacters(in: .whitespaces) }
            // "1." / "2)" numbering
            if let i = s.firstIndex(where: { !$0.isNumber }), i != s.startIndex, s[i] == "." || s[i] == ")" {
                s = String(s[s.index(after: i)...]).trimmingCharacters(in: .whitespaces)
            }
            return s.isEmpty ? nil : s
        }
    }

    /// Fresh copies (unchecked, new ids) for the next occurrence of a repeating task.
    public static func reset(_ steps: [Subtask]) -> [Subtask] {
        steps.map { Subtask(title: $0.title) }
    }
}

/// "Разбить на шаги": AI splits a task into small concrete steps.
public enum TaskBreakdown {
    public static let system = """
    Ты помогаешь студенту начать работу над задачей. Разбей её на 3–7 небольших конкретных шагов, \
    каждый на 15–60 минут, в порядке выполнения. Каждый шаг начинай с глагола, до 10 слов. \
    Ответ — только список шагов, по одному в строке, без вступлений и пояснений.
    """

    public static func request(title: String, notes: String, subject: String?, due: String?) -> String {
        var s = "Задача: \(title)"
        if let subject, !subject.isEmpty { s += "\nПредмет: \(subject)" }
        if let due, !due.isEmpty { s += "\nСрок: \(due)" }
        let n = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { s += "\nЗаметки: \(n)" }
        return s
    }

    /// Steps from the reply (numbering, bullets and bold removed; at most 10; no repeats of existing).
    public static func parse(_ reply: String, existing: [Subtask] = []) -> [String] {
        let have = Set(existing.map { $0.title.lowercased() })
        var seen = Set<String>()
        return Subtasks.split(reply.replacingOccurrences(of: "**", with: ""))
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .;")) }
            .filter { !$0.isEmpty && !$0.hasSuffix(":") && !have.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }
            .prefix(10)
            .map { $0 }
    }
}
