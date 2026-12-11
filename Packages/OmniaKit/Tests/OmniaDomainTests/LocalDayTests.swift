import Foundation
import Testing
@testable import OmniaDomain

@Suite struct LocalDayTests {
    @Test func epochIsThursday() {
        let d = LocalDay(year: 1970, month: 1, day: 1)
        #expect(d.dayNumber == 0)
        #expect(d.weekday == .thursday)
    }

    @Test func roundTripsCivilDates() {
        for n in stride(from: -800_000, through: 800_000, by: 997) {
            let d = LocalDay(dayNumber: n)
            let c = d.components
            #expect(LocalDay(year: c.year, month: c.month, day: c.day).dayNumber == n)
        }
    }

    @Test func knownWeekdays() {
        #expect(LocalDay(year: 2026, month: 12, day: 10).weekday == .thursday)
        #expect(LocalDay(year: 2026, month: 9, day: 1).weekday == .tuesday)
        #expect(LocalDay(year: 2024, month: 2, day: 29).weekday == .thursday)
    }

    @Test func mondayOfWeek() {
        let sunday = LocalDay(year: 2026, month: 12, day: 13)
        #expect(sunday.weekday == .sunday)
        #expect(sunday.mondayOfWeek == LocalDay(year: 2026, month: 12, day: 7))
        #expect(LocalDay(year: 2026, month: 12, day: 7).mondayOfWeek == LocalDay(year: 2026, month: 12, day: 7))
    }

    @Test func weeksBetween() {
        let a = LocalDay(year: 2026, month: 9, day: 1) // Tue
        #expect(LocalDay.weeks(from: a, to: LocalDay(year: 2026, month: 9, day: 6)) == 0) // Sun same week
        #expect(LocalDay.weeks(from: a, to: LocalDay(year: 2026, month: 9, day: 7)) == 1)
        #expect(LocalDay.weeks(from: a, to: LocalDay(year: 2026, month: 8, day: 30)) == -1)
    }

    @Test func isoParsing() throws {
        #expect(LocalDay(iso: "2026-09-01") == LocalDay(year: 2026, month: 9, day: 1))
        #expect(LocalDay(iso: "2026-02-31") == nil)
        #expect(LocalDay(iso: "nope") == nil)
        let data = try JSONEncoder().encode(LocalDay(year: 2026, month: 1, day: 5))
        #expect(String(decoding: data, as: UTF8.self) == "\"2026-01-05\"")
        #expect(try JSONDecoder().decode(LocalDay.self, from: data) == LocalDay(year: 2026, month: 1, day: 5))
    }

    @Test func weekdayTokens() {
        #expect(Weekday(token: "Tue") == .tuesday)
        #expect(Weekday(token: "чт") == .thursday)
        #expect(Weekday(token: "7") == .sunday)
        #expect(Weekday(token: "xyz") == nil)
    }

    @Test func timeOfDayParsing() {
        #expect(TimeOfDay("9:05")?.minutes == 545)
        #expect(TimeOfDay("09.30")?.description == "09:30")
        #expect(TimeOfDay("25:00") == nil)
    }
}
