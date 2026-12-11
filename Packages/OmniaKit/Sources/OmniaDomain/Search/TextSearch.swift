import Foundation

/// Simple, forgiving search used across modules: case-insensitive, «ё» = «е»,
/// every word of the query must occur somewhere in the text (any order).
public struct TextSearch: Sendable {
    public let words: [String]

    public init(_ query: String) {
        words = TextSearch.normalize(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public var isEmpty: Bool { words.isEmpty }

    public func matches(_ texts: String?...) -> Bool {
        guard !words.isEmpty else { return false }
        let hay = texts.compactMap { $0 }.map(TextSearch.normalize).joined(separator: "\n")
        return words.allSatisfy { hay.contains($0) }
    }

    /// A short excerpt around the first hit, for result rows ("…реформы середины века…").
    public func snippet(in text: String, radius: Int = 40) -> String? {
        guard let first = words.first else { return nil }
        let norm = TextSearch.normalize(text)
        guard let r = norm.range(of: first) else { return nil }
        // normalize keeps length (lowercasing Cyrillic/Latin and ё→е are 1:1), so offsets carry over.
        let offset = norm.distance(from: norm.startIndex, to: r.lowerBound)
        let chars = Array(text)
        guard chars.count == norm.count else { return String(text.prefix(radius * 2)) }
        let lo = max(0, offset - radius), hi = min(chars.count, offset + first.count + radius)
        var s = String(chars[lo..<hi]).replacingOccurrences(of: "\n", with: " ")
        if lo > 0 { s = "…" + s }
        if hi < chars.count { s += "…" }
        return s
    }

    static func normalize(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "ё", with: "е")
    }
}
