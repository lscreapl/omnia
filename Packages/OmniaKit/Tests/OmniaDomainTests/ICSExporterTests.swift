import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ICSExporterTests {
    @Test func eventsForScheduledLessonsOnly() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        var all = ScheduleEngine.resolve(f.tt, stored: [], from: mon, through: mon.adding(days: 6))
        var cancelled = try #require(all.first)
        cancelled.occurrence.status = .cancelled
        all[0] = cancelled
        let ics = ICSExporter.make(lessons: all, calendarName: "Пары, весна", timeZone: TimeZone(identifier: "Europe/Moscow")!)
        #expect(ics.hasPrefix("BEGIN:VCALENDAR\r\n"))
        #expect(ics.hasSuffix("END:VCALENDAR\r\n"))
        #expect(ics.components(separatedBy: "BEGIN:VEVENT").count - 1 == all.count - 1)
        #expect(!ics.contains(cancelled.id.uuidString))
        #expect(ics.contains("X-WR-CALNAME:Пары\\, весна"))
    }

    @Test func utcTimes() {
        let d = Date(timeIntervalSince1970: 1_789_000_000)
        #expect(ICSExporter.utc(d) == "20260910T002640Z")
    }

    @Test func longLinesFold() {
        let line = "SUMMARY:" + String(repeating: "я", count: 60)
        let folded = ICSExporter.fold(line)
        for part in folded.components(separatedBy: "\r\n") { #expect(part.utf8.count <= 75) }
        #expect(folded.replacingOccurrences(of: "\r\n ", with: "") == line)
    }
}
