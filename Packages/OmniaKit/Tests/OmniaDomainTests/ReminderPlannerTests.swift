import Foundation
import Testing
@testable import OmniaDomain

@Suite struct ReminderPlannerTests {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        return c
    }

    let monday = Fixture.weekA // Mon 2026-09-07
    var lessonsOn: ReminderSettings { ReminderSettings(lessonsEnabled: true, minutesBefore: 10) }

    func at(_ day: LocalDay, _ h: Int, _ m: Int = 0) -> Date {
        day.date(at: TimeOfDay(hour: h, minute: m), calendar: calendar)!
    }

    func lessons(_ f: Fixture, stored: [LessonOccurrence] = [], days: Int = 14) -> [ResolvedLesson] {
        ScheduleEngine.resolve(f.tt, stored: stored, from: monday, through: monday.adding(days: days))
    }

    @Test func lessonReminderFiresMinutesBeforeStart() throws {
        let f = Fixture()
        let all = lessons(f)
        let first = try #require(all.first)
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        let r = try #require(plan.first)
        #expect(r.kind == .lesson)
        #expect(r.fireDate == first.day.date(at: first.time.start, calendar: calendar)!.addingTimeInterval(-600))
        #expect(r.title == first.subject.displayShort)
        #expect(r.body.hasPrefix("Через 10 мин"))
    }

    @Test func subjectExtraLine() throws {
        let f = Fixture()
        let all = lessons(f)
        let first = try #require(all.first)
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar,
                                        subjectExtras: [first.subject.id: "Карточки: 5 к повторению"])
        #expect(plan.first?.body.hasSuffix("\nКарточки: 5 к повторению") == true)
    }

    @Test func departureBeforeFirstLessonOfEachDay() throws {
        let f = Fixture()
        let all = lessons(f, days: 6)
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: ReminderSettings(departureEnabled: true),
                                        now: at(monday, 0), calendar: calendar, travelMinutes: 40)
        let departures = plan.filter { $0.kind == .departure }
        let days = Set(all.filter { $0.occurrence.status == .scheduled }.map(\.day))
        #expect(departures.count == days.count)
        let first = try #require(all.filter { $0.day == monday }.min { $0.time.start < $1.time.start })
        let r = try #require(departures.first)
        #expect(r.title == "Пора выходить")
        #expect(r.fireDate == first.day.date(at: first.time.start, calendar: calendar)!.addingTimeInterval(-2400))
        #expect(r.body.hasPrefix("\(first.subject.displayShort) в \(first.time.start)"))
    }

    @Test func settingsWithoutCommuteDecode() throws {
        let old = #"{"lessonsEnabled":true,"minutesBefore":5}"#
        let s = try JSONDecoder().decode(ReminderSettings.self, from: Data(old.utf8))
        #expect(!s.departureEnabled && s.minutesBefore == 5)
    }

    @Test func disabledProducesNothing() {
        let f = Fixture()
        let plan = ReminderPlanner.plan(lessons: lessons(f), homework: [], settings: ReminderSettings(), now: at(monday, 0), calendar: calendar)
        #expect(plan.isEmpty)
    }

    @Test func pastLessonsAreSkipped() {
        let f = Fixture()
        let all = lessons(f)
        let now = at(monday.adding(days: 1), 23)
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: now, calendar: calendar)
        #expect(plan.allSatisfy { $0.fireDate > now })
        #expect(plan.count == all.filter { $0.day > monday.adding(days: 1) }.count)
    }

    @Test func cancelledLessonGetsNoReminder() throws {
        let f = Fixture()
        let tue = monday.adding(days: 1)
        var occ = try #require(lessons(f).first { $0.day == tue && $0.subject.id == f.chinese.id }).occurrence
        occ.status = .cancelled
        let plan = ReminderPlanner.plan(lessons: lessons(f, stored: [occ]), homework: [], settings: lessonsOn,
                                        now: at(monday, 0), calendar: calendar)
        #expect(!plan.contains { $0.id.contains(occ.id.uuidString) })
    }

    @Test func movedLessonFollowsNewDayAndSaysSo() throws {
        let f = Fixture()
        let tue = monday.adding(days: 1)
        let occ = try #require(lessons(f).first { $0.day == tue && $0.subject.id == f.chinese.id }).occurrence
        let wed = tue.adding(days: 1)
        let moved = ScheduleEngine.move(occ, to: wed)
        let all = lessons(f, stored: [moved])
        let lesson = try #require(all.first { $0.id == occ.id })
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        let r = try #require(plan.first { $0.id.contains(occ.id.uuidString) })
        #expect(r.fireDate == wed.date(at: lesson.time.start, calendar: calendar)!.addingTimeInterval(-600))
        #expect(r.body.contains("Перенесена с Вт 08.09"))
        #expect(r.body.contains("ауд. 301"))
    }

    @Test func budgetKeepsSoonest() {
        var tt = Fixture().tt
        for w in [Weekday.monday, .tuesday, .wednesday, .thursday, .friday] {
            for n in 1...4 { tt.rules.append(LessonRule(subjectID: tt.subjects[0].id, weekday: w, slotID: tt.grid.slot(number: n)!.id)) }
        }
        let all = ScheduleEngine.resolve(tt, stored: [], from: monday, through: monday.adding(days: 27))
        #expect(all.count > 64)
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        #expect(plan.count == ReminderPlanner.defaultBudget)
        #expect(plan.map(\.fireDate) == plan.map(\.fireDate).sorted())
        let huge = ReminderPlanner.plan(lessons: all, homework: [], settings: lessonsOn, now: at(monday, 0),
                                        calendar: calendar, budget: 500)
        #expect(huge.count == ReminderPlanner.systemLimit)
    }

    @Test func homeworkEveningBefore() throws {
        let hw = HomeworkItem(id: UUID(), title: "Упр. 5", dueDay: monday.adding(days: 3))
        let settings = ReminderSettings(homeworkEnabled: true, homeworkDaysBefore: 1, homeworkTime: TimeOfDay(hour: 19))
        let plan = ReminderPlanner.plan(lessons: [], homework: [hw], settings: settings, now: at(monday, 0), calendar: calendar)
        let r = try #require(plan.first)
        #expect(plan.count == 1)
        #expect(r.fireDate == at(monday.adding(days: 2), 19))
        #expect(r.title == "Задание на завтра")
        #expect(r.body == "Упр. 5")
    }

    @Test func homeworkFollowsMovedLesson() throws {
        let f = Fixture()
        let tue = monday.adding(days: 1)
        let occ = try #require(lessons(f).first { $0.day == tue && $0.subject.id == f.chinese.id }).occurrence
        let moved = ScheduleEngine.move(occ, to: tue.adding(days: 3)) // Friday
        let hw = HomeworkItem(id: UUID(), title: "Иероглифы", dueDay: tue, occurrenceID: occ.id)
        let settings = ReminderSettings(homeworkEnabled: true)
        let plan = ReminderPlanner.plan(lessons: lessons(f, stored: [moved]), homework: [hw], settings: settings,
                                        now: at(monday, 0), calendar: calendar)
        let r = try #require(plan.first)
        #expect(r.fireDate == at(tue.adding(days: 2), 19)) // Thursday evening
        #expect(r.title == "Китайский: задание на завтра")
    }

    @Test func homeworkWithoutDayOrInPastIsSkipped() {
        let settings = ReminderSettings(homeworkEnabled: true)
        let items = [
            HomeworkItem(id: UUID(), title: "Без даты", dueDay: nil),
            HomeworkItem(id: UUID(), title: "Вчера", dueDay: monday),
        ]
        let plan = ReminderPlanner.plan(lessons: [], homework: items, settings: settings, now: at(monday, 12), calendar: calendar)
        #expect(plan.isEmpty)
    }

    @Test func idsAreStableAndChangeWithContent() throws {
        let f = Fixture()
        let a = ReminderPlanner.plan(lessons: lessons(f), homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        let b = ReminderPlanner.plan(lessons: lessons(f), homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        #expect(a.map(\.id) == b.map(\.id))
        var s = lessonsOn
        s.minutesBefore = 15
        let c = ReminderPlanner.plan(lessons: lessons(f), homework: [], settings: s, now: at(monday, 0), calendar: calendar)
        #expect(Set(a.map(\.id)).isDisjoint(with: c.map(\.id)))
        #expect(a.allSatisfy { $0.id.hasPrefix(ReminderPlanner.idPrefix) })
    }

    @Test func diffTouchesOnlyChangedAndOwnIDs() {
        let f = Fixture()
        let plan = ReminderPlanner.plan(lessons: lessons(f), homework: [], settings: lessonsOn, now: at(monday, 0), calendar: calendar)
        let stale = ReminderPlanner.idPrefix + "lesson.old"
        let foreign = "voice.done.123"
        let pending = Array(plan.prefix(3).map(\.id)) + [stale, foreign]
        let d = ReminderPlanner.diff(pending: pending, planned: plan)
        #expect(d.remove == [stale])
        #expect(d.add.count == plan.count - 3)
        #expect(!d.add.contains { pending.contains($0.id) })
    }

    @Test func morningOverviewPerStudyDay() throws {
        let f = Fixture()
        let all = lessons(f, days: 6)
        let tue = monday.adding(days: 1)
        let chinese = try #require(all.first { $0.day == tue && $0.subject.id == f.chinese.id })
        let hw = HomeworkItem(id: UUID(), title: "Иероглифы", dueDay: tue, occurrenceID: chinese.id)
        let settings = ReminderSettings(morningEnabled: true, morningTime: TimeOfDay(hour: 7, minute: 30))
        let plan = ReminderPlanner.plan(lessons: all, homework: [hw], settings: settings, now: at(monday, 8), calendar: calendar)
        #expect(plan.allSatisfy { $0.kind == .morning })
        #expect(!plan.contains { $0.fireDate == at(monday, 7, 30) }) // already past
        let tuesday = try #require(plan.first { $0.fireDate == at(tue, 7, 30) })
        let count = all.filter { $0.day == tue }.count
        #expect(tuesday.title.hasPrefix("Сегодня \(count) "))
        #expect(tuesday.body.contains("Китайский"))
        #expect(tuesday.body.contains("сдать: 1 задание"))
    }

    @Test func oldSettingsJSONStillDecodes() throws {
        let json = #"{"lessonsEnabled":true,"minutesBefore":15,"homeworkEnabled":false,"homeworkDaysBefore":1,"homeworkTime":"19:00"}"#
        let s = try JSONDecoder().decode(ReminderSettings.self, from: Data(json.utf8))
        #expect(s.lessonsEnabled && s.minutesBefore == 15)
        #expect(!s.morningEnabled)
    }

    @Test func settingsRoundTrip() throws {
        let s = ReminderSettings(lessonsEnabled: true, minutesBefore: 30, homeworkEnabled: true, homeworkDaysBefore: 0,
                                 homeworkTime: TimeOfDay(hour: 8, minute: 30))
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(ReminderSettings.self, from: data) == s)
    }

    @Test func examHeadsUp() {
        var settings = ReminderSettings()
        settings.homeworkEnabled = true
        let exam = HomeworkItem(id: UUID(), title: "Зачёт по физике", dueDay: monday.adding(days: 10))
        let plain = HomeworkItem(id: UUID(), title: "Реферат", dueDay: monday.adding(days: 10))
        let plan = ReminderPlanner.plan(lessons: [], homework: [exam, plain], settings: settings, now: at(monday, 0), calendar: calendar)
        let exams = plan.filter { $0.kind == .exam }
        #expect(exams.map(\.title) == ["Через 7 дней: Зачёт по физике", "Через 3 дня: Зачёт по физике"])
        #expect(exams[0].fireDate == at(monday.adding(days: 3), settings.homeworkTime.hour, settings.homeworkTime.minute))
        #expect(plan.filter { $0.kind == .homework }.count == 2)
        // A week-ahead reminder that is already in the past is skipped.
        let late = ReminderPlanner.plan(lessons: [], homework: [exam], settings: settings, now: at(monday.adding(days: 5), 0), calendar: calendar)
        #expect(late.filter { $0.kind == .exam }.count == 1)
    }

    @Test func morningIncludesWeather() throws {
        let f = Fixture()
        let settings = ReminderSettings(morningEnabled: true, morningTime: TimeOfDay(hour: 7, minute: 30))
        let all = lessons(f)
        let first = try #require(all.first)
        let w = DailyWeather(day: first.day, code: WeatherCode(73), temperatureMin: -3.4, temperatureMax: 0.6,
                             precipitationProbabilityMax: 80)
        #expect(w.briefRu == "−3…+1°, снег")
        let plan = ReminderPlanner.plan(lessons: all, homework: [], settings: settings, now: at(monday, 0),
                                        calendar: calendar, weather: [first.day: w.briefRu])
        let r = try #require(plan.first { $0.fireDate == at(first.day, 7, 30) })
        #expect(r.body.hasSuffix("\n−3…+1°, снег"))
        let other = try #require(plan.first { $0.fireDate != at(first.day, 7, 30) })
        #expect(!other.body.contains("°"))
    }
}
