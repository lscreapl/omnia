import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ImportTests {
    let sample = """
    Вот ваш JSON:
    ```json
    {
      "format": "omnia.timetable", "version": 1, "name": "1 семестр",
      "mode": { "type": "simple", "start": "2026-09-01" },
      "bells": [
        { "number": 1, "start": "09:00", "end": "10:35", "firstHalfEnd": "09:45", "secondHalfStart": "09:50" },
        { "number": 2, "start": "10:45", "end": "12:20" }
      ],
      "subjects": [ { "name": "Китайский язык", "short": "Китайский", "color": "e5484d" } ],
      "lessons": [
        { "subject": "Китайский язык", "day": "tue", "pair": 2, "weeks": "A", "room": "301", "kind": "seminar" },
        { "subject": "Физика", "day": 4, "pair": 1, "part": "second", "weeks": "3,6-8" },
        { "subject": "Физика", "day": "funday", "pair": 1 },
        { "subject": "Физика", "day": "mon", "pair": 9 }
      ]
    }
    ```
    Удачи!
    """

    @Test func importsChatbotOutput() throws {
        let result = try TimetableImporter.decode(sample, today: LocalDay(year: 2026, month: 12, day: 10))
        let tt = result.timetable
        #expect(tt.name == "1 семестр")
        #expect(tt.cycleLength == 2)
        #expect(tt.subjects.map(\.name) == ["Китайский язык", "Физика"])
        #expect(tt.subjects[0].colorHex == "#E5484D")
        #expect(tt.rules.count == 2)
        #expect(result.warnings.count == 2)
        #expect(tt.rules[0].pattern == .cycle(0))
        #expect(tt.rules[0].kind == .seminar)
        #expect(tt.rules[1].pattern == .weeks([3, 6, 7, 8]))
        #expect(tt.rules[1].part == .secondHalf)
        #expect(tt.rules[1].weekday == .thursday)
    }

    @Test func exportRoundTrips() throws {
        let tt = try TimetableImporter.decode(sample).timetable
        let json = try TimetableImporter.exportJSON(tt)
        let back = try TimetableImporter.decode(json).timetable
        #expect(back.rules.count == tt.rules.count)
        #expect(back.rules.map(\.pattern) == tt.rules.map(\.pattern))
        #expect(back.grid.slots.map(\.range) == tt.grid.slots.map(\.range))
        #expect(back.cycleLength == tt.cycleLength)
    }

    @Test func semesterNeedsDates() {
        let bad = #"{"name":"x","mode":{"type":"semester"},"lessons":[]}"#
        #expect(throws: ImportIssue.self) { try TimetableImporter.decode(bad) }
    }

    @Test func weekParsing() {
        #expect(TimetableImporter.parseWeeks(nil) == .every)
        #expect(TimetableImporter.parseWeeks("Б") == .cycle(1))
        #expect(TimetableImporter.parseWeeks("1-3, 5") == .weeks([1, 2, 3, 5]))
        #expect(TimetableImporter.parseWeeks("??") == nil)
        #expect(WeekPattern.compactList([1, 2, 3, 5, 7, 8]) == "1–3, 5, 7–8")
    }
}

@Suite struct LayoutTests {
    @Test func linearMapping() {
        let l = TimelineLayout(range: TimeRange(start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 19)), height: 620, padding: 10)
        #expect(l.y(TimeOfDay(hour: 9)) == 10)
        #expect(l.y(TimeOfDay(hour: 19)) == 610)
        #expect(l.time(atY: l.y(TimeOfDay(hour: 12, minute: 30))) == TimeOfDay(hour: 12, minute: 30))
    }

    @Test func closeLabelsSplitAboveBelow() {
        let l = TimelineLayout(range: TimeRange(start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 13)), height: 400, padding: 0)
        let labels = l.axisLabels(for: [TimeOfDay(hour: 9), TimeOfDay(hour: 10, minute: 35), TimeOfDay(hour: 10, minute: 45), TimeOfDay(hour: 12, minute: 20)], labelHeight: 20)
        #expect(labels.map(\.anchor) == [.center, .above, .below, .center])
        #expect(labels[1].centerY(labelHeight: 20) < labels[1].y)
        #expect(labels[2].centerY(labelHeight: 20) > labels[2].y)
    }
}

@Suite struct SnapshotAndAttendanceTests {
    @Test func snapshotUpcoming() {
        let f = Fixture()
        let mon = Fixture.weekA
        let snap = WidgetSnapshot.make(timetable: f.tt, stored: [], today: mon, days: 7, scheduleEnabled: true)
        #expect(snap.lessons.first?.title == "Физика")
        let next = snap.upcoming(after: mon, time: TimeOfDay(hour: 11))
        #expect(next.first?.title == "Китайский")
        let data = try! JSONEncoder().encode(snap)
        #expect(try! JSONDecoder().decode(WidgetSnapshot.self, from: data) == snap)
    }

    @Test func snapshotCarriesHomeworkAndReadsOldFormat() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        let plain = WidgetSnapshot.make(timetable: f.tt, stored: [], today: mon, days: 7, scheduleEnabled: true)
        let first = try #require(plain.lessons.first)
        let snap = WidgetSnapshot.make(timetable: f.tt, stored: [], today: mon, days: 7, scheduleEnabled: true,
                                       homework: [first.id: 2])
        #expect(snap.lessons.first?.homework == 2)
        #expect(snap.lessons.dropFirst().allSatisfy { $0.homework == nil })
        // Snapshots written by older versions have no "homework" key.
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(plain)) as? [String: Any])
        json["lessons"] = (json["lessons"] as? [[String: Any]])?.map { var l = $0; l.removeValue(forKey: "homework"); return l }
        let old = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.lessons.count == plain.lessons.count)
    }

    @Test func snapshotTasksFollowMovedLessons() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        let tue = mon.adding(days: 1)
        let occ = try #require(ScheduleEngine.resolve(f.tt, stored: [], from: tue, through: tue)
            .first { $0.subject.id == f.chinese.id }).occurrence
        let moved = ScheduleEngine.move(occ, to: tue.adding(days: 2))
        let tasks = [
            HomeworkItem(id: UUID(), title: "Иероглифы", dueDay: tue, occurrenceID: occ.id),
            HomeworkItem(id: UUID(), title: "Справка", dueDay: mon.adding(days: -1)),
            HomeworkItem(id: UUID(), title: "Далеко", dueDay: mon.adding(days: 30)),
        ]
        let snap = WidgetSnapshot.make(timetable: f.tt, stored: [moved], today: mon, days: 7, scheduleEnabled: true, tasks: tasks)
        let due = snap.dueTasks(today: mon)
        #expect(due.map(\.title) == ["Справка", "Иероглифы"])
        #expect(due[1].due == tue.adding(days: 2))
        #expect(due[1].subject == "Китайский")
    }

    @Test func attendanceRate() {
        let f = Fixture()
        let lessons = ScheduleEngine.resolve(f.tt, stored: [], from: Fixture.weekA, through: Fixture.weekA.adding(days: 13))
        let mondays = lessons.filter { $0.day.weekday == .monday }
        #expect(mondays.count == 2)
        let marks: [UUID: AttendanceStatus] = [mondays[0].id: .present, mondays[1].id: .absent]
        let stats = AttendanceStats.compute(lessons: lessons, marks: marks, today: Fixture.weekA.adding(days: 13))
        let physics = stats.first { $0.subjectID == f.physics.id }!
        #expect(physics.rate == 0.5)
    }

    @Test func moduleSettingsNormalize() {
        var s = ModuleSettings(order: [.voice, .voice, .schedule])
        #expect(s.order.count == AppModule.allCases.count)
        #expect(s.order.first == .voice)
        s.set(.weather, enabled: false)
        #expect(!s.enabled.contains(.weather))
    }
}
