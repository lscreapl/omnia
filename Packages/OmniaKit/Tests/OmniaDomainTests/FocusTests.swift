import Foundation
import Testing
@testable import OmniaDomain

@Suite struct FocusTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func finishCapsAtPlan() {
        let s = FocusSession(title: "Матан", start: t0, plannedMinutes: 25)
        #expect(!s.isOver(at: t0.addingTimeInterval(60)))
        #expect(s.isOver(at: t0.addingTimeInterval(25 * 60)))
        #expect(s.finished(at: t0.addingTimeInterval(10 * 60 + 30)).minutes == 10)
        #expect(s.finished(at: t0.addingTimeInterval(90 * 60)).minutes == 25)
    }

    @Test func statsAndAppend() {
        let math = UUID()
        var log: [FocusSession] = []
        log = FocusStats.append(FocusSession(title: "a", subjectID: math, start: t0, plannedMinutes: 25, minutes: 25), to: log)
        log = FocusStats.append(FocusSession(title: "b", start: t0, plannedMinutes: 25, minutes: 3), to: log) // too short
        log = FocusStats.append(FocusSession(title: "c", subjectID: math, start: t0.addingTimeInterval(3600), plannedMinutes: 50, minutes: 50), to: log)
        log = FocusStats.append(FocusSession(title: "d", start: t0.addingTimeInterval(-86_400 * 8), plannedMinutes: 25, minutes: 25), to: log)
        #expect(log.count == 3)
        #expect(FocusStats.minutesBySubject(log, since: t0)[math] == 75)
        #expect(FocusStats.total(log, since: t0.addingTimeInterval(-86_400 * 30)) == 100)
        #expect(FocusStats.format(minutes: 75) == "1 ч 15 мин")
        #expect(FocusStats.format(minutes: 125) == "2 ч 05 мин")
        #expect(FocusStats.format(minutes: 60) == "1 ч")
        #expect(FocusStats.format(minutes: 45) == "45 мин")
        let capped = (0..<5).reduce([FocusSession]()) { l, i in
            FocusStats.append(FocusSession(title: "\(i)", start: t0, plannedMinutes: 25, minutes: 25), to: l, limit: 3)
        }
        #expect(capped.map(\.title) == ["2", "3", "4"])
    }
}
