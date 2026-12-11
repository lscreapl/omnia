import Foundation
import Testing
@testable import OmniaDomain
@testable import OmniaServices

@Suite struct WeatherTests {
    static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func date(_ day: LocalDay, _ h: Int, _ m: Int = 0) -> Date {
        day.date(at: TimeOfDay(hour: h, minute: m), calendar: Self.utc)!
    }

    func lessons(_ f: Fixture, stored: [LessonOccurrence] = [], from: LocalDay) -> [ResolvedLesson] {
        ScheduleEngine.resolve(f.tt, stored: stored, from: from, through: from.adding(days: 7))
    }

    // MARK: Departure

    @Test func departureIsFirstLessonMinusTravel() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        let sunEvening = date(mon.adding(days: -1), 20)
        let d = try #require(DeparturePlanner.next(lessons: lessons(f, from: mon.adding(days: -1)), now: sunEvening,
                                                   travelMinutes: 40, calendar: Self.utc))
        #expect(d.day == mon)
        #expect(d.leaveTime == TimeOfDay(hour: 8, minute: 20))
        #expect(d.lessonTime == TimeOfDay(hour: 9))
        #expect(d.leaveAt == date(mon, 8, 20))
        #expect(d.subjectName == "Физика")
    }

    @Test func passedDepartureMovesToNextStudyDay() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        let d = try #require(DeparturePlanner.next(lessons: lessons(f, from: mon), now: date(mon, 8, 30),
                                                   travelMinutes: 40, calendar: Self.utc))
        #expect(d.day == mon.adding(days: 1))
        #expect(d.leaveTime == TimeOfDay(hour: 10))
        #expect(d.subjectName == "Китайский")
    }

    @Test func usesEarliestLessonOfDayAndSkipsCancelled() throws {
        let f = Fixture()
        let mon = Fixture.weekA
        // A one-off later on Monday must not change the departure.
        let extra = ScheduleEngine.oneOff(timetableID: f.tt.id, subjectID: f.chinese.id, day: mon,
                                          slotID: f.grid.slot(number: 3)!.id, part: .full, room: nil)
        var all = lessons(f, stored: [extra], from: mon)
        let early = try #require(DeparturePlanner.next(lessons: all, now: date(mon, 6), travelMinutes: 30, calendar: Self.utc))
        #expect(early.leaveTime == TimeOfDay(hour: 8, minute: 30))

        // Cancel the 9:00 lesson: Monday now starts at 12:40.
        if let i = all.firstIndex(where: { $0.day == mon && $0.time.start == TimeOfDay(hour: 9) }) {
            all[i].occurrence.status = .cancelled
        }
        let later = try #require(DeparturePlanner.next(lessons: all, now: date(mon, 6), travelMinutes: 30, calendar: Self.utc))
        #expect(later.day == mon)
        #expect(later.leaveTime == TimeOfDay(hour: 12, minute: 10))
    }

    @Test func noLessonsNoDeparture() {
        #expect(DeparturePlanner.next(lessons: [], now: Date(), travelMinutes: 30) == nil)
    }

    // MARK: Assessment

    func departure() -> Departure {
        let mon = Fixture.weekA
        return Departure(day: mon, leaveAt: date(mon, 8, 20), lessonStart: date(mon, 9),
                         leaveTime: TimeOfDay(hour: 8, minute: 20), lessonTime: TimeOfDay(hour: 9), subjectName: "Физика")
    }

    func forecast(_ hours: [(Int, WeatherPoint)]) -> Forecast {
        let pts = hours.map { h, p -> WeatherPoint in
            var p = p
            p.time = date(Fixture.weekA, h)
            return p
        }
        return Forecast(latitude: 55.75, longitude: 37.62, fetchedAt: date(Fixture.weekA, 0), current: pts[0], hourly: pts, daily: [])
    }

    func point(_ t: Double, prob: Int = 0, mm: Double = 0, snow: Double = 0, code: Int = 3) -> WeatherPoint {
        WeatherPoint(time: Date(), temperature: t, apparentTemperature: t - 3, precipitationProbability: prob,
                     precipitation: mm, snowfall: snow, code: WeatherCode(code))
    }

    @Test func rainOnTheWay() {
        let fc = forecast([(6, point(5)), (7, point(5)), (8, point(6, prob: 70, mm: 1.2, code: 61)),
                           (9, point(6, prob: 40, code: 3)), (11, point(7, prob: 90, mm: 3, code: 63))])
        let w = DepartureAssessor.assess(departure(), forecast: fc, settings: WeatherSettings())
        #expect(w.hazards == [.rain])
        #expect(w.maxPrecipitationProbability == 70) // 11:00 is outside the window
        #expect(w.titleRu == "Выход в 08:20: дождь")
        #expect(w.adviceRu == "Дождь до 70%, возьми зонт.")
    }

    @Test func snowAndColdOnTheWay() {
        let fc = forecast([(7, point(-14, prob: 20)), (8, point(-14, prob: 60, snow: 0.8, code: 73)), (9, point(-15))])
        let w = DepartureAssessor.assess(departure(), forecast: fc, settings: WeatherSettings())
        #expect(w.hazards == [.snow, .cold])
        #expect(w.minApparentTemperature == -18)
        #expect(w.titleRu == "Выход в 08:20: снег, сильный холод")
        #expect(w.adviceRu.contains("Ощущается как −18°"))
    }

    @Test func likelyPrecipitationWithDryCodeGuessesByTemperature() {
        let warm = forecast([(8, point(4, prob: 80))])
        #expect(DepartureAssessor.assess(departure(), forecast: warm, settings: WeatherSettings()).hazards == [.rain])
        let frosty = forecast([(8, point(-2, prob: 80))])
        #expect(DepartureAssessor.assess(departure(), forecast: frosty, settings: WeatherSettings()).hazards == [.snow])
    }

    @Test func calmWeatherAndThresholds() {
        let fc = forecast([(8, point(2, prob: 30)), (9, point(1, prob: 10))])
        var s = WeatherSettings()
        let w = DepartureAssessor.assess(departure(), forecast: fc, settings: s)
        #expect(w.hazards.isEmpty)
        #expect(w.adviceRu == "Без осадков, ощущается как −2°.")
        s.precipitationProbability = 25
        s.coldThreshold = 0
        #expect(DepartureAssessor.assess(departure(), forecast: fc, settings: s).hazards == [.rain, .cold])
    }

    @Test func forecastNotReachingDeparture() {
        let fc = forecast([(1, point(2)), (2, point(2))])
        let w = DepartureAssessor.assess(departure(), forecast: fc, settings: WeatherSettings())
        #expect(!w.isCovered)
        #expect(!w.isWarning)
    }

    @Test func notificationTime() {
        let d = departure()
        let s = WeatherSettings(leadMinutes: 30)
        #expect(DepartureAssessor.notificationDate(for: d, settings: s, now: date(Fixture.weekA, 6)) == date(Fixture.weekA, 7, 50))
        let late = date(Fixture.weekA, 8)
        #expect(DepartureAssessor.notificationDate(for: d, settings: s, now: late) == late.addingTimeInterval(5))
        #expect(DepartureAssessor.notificationDate(for: d, settings: s, now: date(Fixture.weekA, 8, 30)) == nil)
    }

    @Test func settingsDecodeWithMissingKeys() throws {
        let s = try JSONDecoder().decode(WeatherSettings.self, from: Data(#"{"travelMinutes": 25}"#.utf8))
        #expect(s.travelMinutes == 25)
        #expect(s.leadMinutes == WeatherSettings().leadMinutes)
        #expect(s.place == nil)
    }

    @Test func codesAndFormatting() {
        #expect(WeatherCode(63).isRain)
        #expect(WeatherCode(95).isRain)
        #expect(WeatherCode(75).isSnow)
        #expect(!WeatherCode(3).isRain && !WeatherCode(3).isSnow)
        #expect(WeatherCode(0).symbol(isDay: false) == "moon.stars")
        #expect(WeatherFormat.temperature(-4.6) == "−5°")
        #expect(WeatherFormat.temperature(-0.2) == "0°")
        #expect(WeatherFormat.temperature(12.4) == "12°")
    }

    // MARK: Open-Meteo

    @Test func parsesOpenMeteoForecast() throws {
        let json = """
        {"latitude":55.75,"longitude":37.625,"utc_offset_seconds":10800,"timezone":"Europe/Moscow",
         "current":{"time":1789275600,"interval":900,"temperature_2m":-3.1,"apparent_temperature":-7.5,"is_day":0,
                    "precipitation":0.0,"snowfall":0.0,"weather_code":3,"wind_speed_10m":12.3},
         "hourly":{"time":[1789272000,1789275600,1789279200],
                   "temperature_2m":[-3.0,-3.2,null],"apparent_temperature":[-7.0,-7.6,-8.0],
                   "precipitation_probability":[10,65,null],"precipitation":[0.0,0.4,0.0],"snowfall":[0.0,0.3,0.0],
                   "weather_code":[3,71,3],"wind_speed_10m":[10.0,12.0,11.0],"is_day":[0,0,0]},
         "daily":{"time":[1789246800],"weather_code":[71],"temperature_2m_max":[-1.0],"temperature_2m_min":[-6.0],
                  "precipitation_probability_max":[80]}}
        """
        let now = Date(timeIntervalSince1970: 1_789_276_000)
        let fc = try OpenMeteoClient.parseForecast(Data(json.utf8), fetchedAt: now)
        #expect(fc.utcOffsetSeconds == 10800)
        #expect(fc.current.temperature == -3.1)
        #expect(fc.current.isDay == false)
        #expect(fc.hourly.count == 2) // the hour without temperature is dropped
        #expect(fc.hourly[1].precipitationProbability == 65)
        #expect(fc.hourly[1].code.isSnow)
        // 1789246800 = 2026-09-12 21:00 UTC = 2026-09-13 00:00 in Moscow.
        #expect(fc.daily.first?.day == LocalDay(year: 2026, month: 9, day: 13))
        #expect(fc.daily.first?.precipitationProbabilityMax == 80)
        #expect(fc.hours(from: now, count: 5).count == 1)
    }

    @Test func rejectsGarbage() {
        #expect(throws: ServiceError.invalidResponse) {
            try OpenMeteoClient.parseForecast(Data("{}".utf8), fetchedAt: Date())
        }
    }

    @Test func forecastRequestHasAllFields() throws {
        let req = OpenMeteoClient().forecastRequest(latitude: 55.7558, longitude: 37.6173)
        let url = try #require(req.url?.absoluteString)
        #expect(url.hasPrefix("https://api.open-meteo.com/v1/forecast?"))
        #expect(url.contains("latitude=55.7558"))
        #expect(url.contains("timeformat=unixtime"))
        #expect(url.contains("precipitation_probability"))
        #expect(url.contains("timezone=auto"))
    }

    @Test func parsesPlaces() throws {
        let json = """
        {"results":[{"id":524901,"name":"Москва","latitude":55.75222,"longitude":37.61556,"country":"Россия","admin1":"Москва"},
                    {"id":1,"name":"Москва","latitude":57.0,"longitude":34.0,"country":"Россия","admin1":"Тверская область"}]}
        """
        let places = try OpenMeteoClient.parsePlaces(Data(json.utf8))
        #expect(places.count == 2)
        #expect(places[0].detail == "Россия")
        #expect(places[1].detail == "Тверская область, Россия")
        #expect(try OpenMeteoClient.parsePlaces(Data(#"{"generationtime_ms":0.5}"#.utf8)).isEmpty)
    }
}
