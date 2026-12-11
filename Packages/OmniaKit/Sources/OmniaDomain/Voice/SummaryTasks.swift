import Foundation

/// Pulls action items out of a recording summary: the bullet lines under a "Задачи" header.
public enum SummaryTasks {
    public static func extract(_ summary: String) -> [String] {
        var result: [String] = []
        var inSection = false
        for raw in summary.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let plain = line.trimmingCharacters(in: CharacterSet(charactersIn: "*#_ "))
            let lower = plain.lowercased()
            if isHeader(lower) {
                inSection = true
                // "Задачи: конспект главы 4" on one line.
                if let colon = plain.firstIndex(of: ":") {
                    let rest = clean(String(plain[plain.index(after: colon)...]))
                    if let rest { result.append(rest) }
                }
                continue
            }
            guard inSection else { continue }
            if line.isEmpty { if !result.isEmpty { inSection = false }; continue }
            if let item = bullet(line) {
                if let c = clean(item) { result.append(c) }
            } else if plain.hasSuffix(":") || startsNumberedHeader(plain) {
                inSection = false
            }
        }
        return result
    }

    static func isHeader(_ lower: String) -> Bool {
        let stripped = lower.drop { $0.isNumber || $0 == ")" || $0 == "." || $0 == " " }
        return ["задачи", "задания", "домашнее задание", "домашние задания", "задачи и сроки", "задачи, сроки и домашние задания"]
            .contains { stripped.hasPrefix($0) && (stripped.count == $0.count || stripped.dropFirst($0.count).first == ":") }
    }

    static func startsNumberedHeader(_ s: String) -> Bool {
        guard let f = s.first, f.isNumber else { return false }
        return s.dropFirst().first == ")"
    }

    static func bullet(_ line: String) -> String? {
        for p in ["- ", "– ", "— ", "• ", "* "] where line.hasPrefix(p) { return String(line.dropFirst(p.count)) }
        // "1. text"
        let digits = line.prefix { $0.isNumber }
        if !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") { return String(line.dropFirst(digits.count + 2)) }
        return nil
    }

    static func clean(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: " *_.;"))
        let l = t.lowercased()
        if t.isEmpty || l.hasPrefix("нет") || l.hasPrefix("не упоминал") || l.hasPrefix("не было") { return nil }
        return t.prefix(1).uppercased() + t.dropFirst()
    }
}
