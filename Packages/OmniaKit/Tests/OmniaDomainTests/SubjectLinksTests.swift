import Foundation
import Testing
@testable import OmniaDomain

@Suite struct SubjectLinksTests {
    @Test func parsing() throws {
        #expect(SubjectLinks.url(from: "t.me/matan_group")?.absoluteString == "https://t.me/matan_group")
        #expect(SubjectLinks.url(from: "Зум: https://us02web.zoom.us/j/123 пароль 1")?.host == "us02web.zoom.us")
        #expect(SubjectLinks.url(from: "просто текст") == nil)
        #expect(SubjectLinks.url(from: "") == nil)
        #expect(SubjectLinks.url(from: "ftp://x.y") == nil)
    }

    @Test func kindsAndTitles() throws {
        let zoom = try #require(SubjectLinks.url(from: "https://us02web.zoom.us/j/1"))
        #expect(SubjectLinks.kind(of: zoom) == .call)
        #expect(SubjectLinks.defaultTitle(for: zoom) == "Созвон")
        #expect(SubjectLinks.defaultTitle(for: try #require(SubjectLinks.url(from: "t.me/x"))) == "Чат")
        #expect(SubjectLinks.defaultTitle(for: try #require(SubjectLinks.url(from: "disk.yandex.ru/d/abc"))) == "Материалы")
        #expect(SubjectLinks.defaultTitle(for: try #require(SubjectLinks.url(from: "moodle.hse.ru/course/1"))) == "Курс")
        #expect(SubjectLinks.defaultTitle(for: try #require(SubjectLinks.url(from: "www.example.org/a"))) == "example.org")
    }
}
