import Testing
@testable import OmniaDomain

@Suite struct TextSearchTests {
    @Test func allWordsAnyOrderAndYo() {
        let q = TextSearch("реформа Ёлка")
        #expect(q.matches("Елка и РЕФОРМА"))
        #expect(q.matches("Реформа", "ёлка"))
        #expect(!q.matches("Реформа"))
        #expect(!TextSearch("  ").matches("что угодно"))
    }

    @Test func snippetAroundHit() {
        let text = String(repeating: "а", count: 100) + " судебная реформа " + String(repeating: "б", count: 100)
        let s = TextSearch("судебная").snippet(in: text, radius: 5)
        #expect(s == "…аааа судебная рефо…")
    }
}
