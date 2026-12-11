import Foundation

/// User preferences of the weather module. Stored as JSON in UserDefaults.
public struct WeatherSettings: Hashable, Codable, Sendable {
    /// Door-to-classroom time; leaving = first lesson start minus this.
    public var travelMinutes: Int
    /// How long before leaving the notification fires.
    public var leadMinutes: Int
    /// "Feels like" at or below this counts as severe cold, °C.
    public var coldThreshold: Double
    /// Hourly precipitation probability at or above this counts as rain/snow, %.
    public var precipitationProbability: Int
    public var notificationsEnabled: Bool
    /// nil = current location.
    public var place: SavedPlace?

    public init(travelMinutes: Int = 40, leadMinutes: Int = 30, coldThreshold: Double = -15,
                precipitationProbability: Int = 50, notificationsEnabled: Bool = true, place: SavedPlace? = nil) {
        self.travelMinutes = travelMinutes
        self.leadMinutes = leadMinutes
        self.coldThreshold = coldThreshold
        self.precipitationProbability = precipitationProbability
        self.notificationsEnabled = notificationsEnabled
        self.place = place
    }

    // Tolerates settings saved by older versions (missing keys fall back to defaults).
    public init(from decoder: Decoder) throws {
        let d = WeatherSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        travelMinutes = try c.decodeIfPresent(Int.self, forKey: .travelMinutes) ?? d.travelMinutes
        leadMinutes = try c.decodeIfPresent(Int.self, forKey: .leadMinutes) ?? d.leadMinutes
        coldThreshold = try c.decodeIfPresent(Double.self, forKey: .coldThreshold) ?? d.coldThreshold
        precipitationProbability = try c.decodeIfPresent(Int.self, forKey: .precipitationProbability) ?? d.precipitationProbability
        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? d.notificationsEnabled
        place = try c.decodeIfPresent(SavedPlace.self, forKey: .place)
    }

    public static let defaultsKey = "omnia.weather.settings.v1"
}

/// The next time the user leaves home for classes.
public struct Departure: Hashable, Sendable {
    public var day: LocalDay
    public var leaveAt: Date
    public var lessonStart: Date
    public var leaveTime: TimeOfDay
    public var lessonTime: TimeOfDay
    public var subjectName: String
}

public enum DeparturePlanner {
    /// Leaving = start of the first scheduled lesson of a study day minus travel time.
    /// Takes the first day whose leaving time is still ahead of `now`
    /// (if today's departure already passed, the user is on the way or at class: next day).
    ///
    /// - Parameter lessons: resolved lessons for the coming days (cancelled ones are ignored).
    public static func next(lessons: [ResolvedLesson], now: Date, travelMinutes: Int,
                            calendar: Calendar = .current) -> Departure? {
        let scheduled = lessons.filter { $0.occurrence.status == .scheduled }
        let byDay = Dictionary(grouping: scheduled, by: \.day)
        let today = LocalDay(date: now, calendar: calendar)
        for day in byDay.keys.sorted() where day >= today {
            guard let first = byDay[day]?.min(by: { $0.time.start < $1.time.start }),
                  let start = day.date(at: first.time.start, calendar: calendar)
            else { continue }
            let leave = start.addingTimeInterval(TimeInterval(-max(0, travelMinutes) * 60))
            guard leave > now else { continue }
            return Departure(
                day: day,
                leaveAt: leave,
                lessonStart: start,
                leaveTime: TimeOfDay(date: leave, calendar: calendar),
                lessonTime: first.time.start,
                subjectName: first.subject.shortName ?? first.subject.name
            )
        }
        return nil
    }
}

extension TimeOfDay {
    /// Wall-clock time of `date` in `calendar`'s time zone.
    public init(date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }
}

public enum WeatherHazard: String, Hashable, Codable, Sendable, CaseIterable {
    case rain, snow, cold

    public var symbol: String {
        switch self {
        case .rain: "umbrella"
        case .snow: "snowflake"
        case .cold: "thermometer.snowflake"
        }
    }
}

/// What the weather is like on the way to the first lesson.
public struct DepartureWeather: Hashable, Sendable {
    public var departure: Departure
    public var hazards: [WeatherHazard]
    public var minApparentTemperature: Double?
    public var maxPrecipitationProbability: Int?
    /// Hours that were considered (empty = forecast doesn't reach that far).
    public var hours: [WeatherPoint]

    public var isCovered: Bool { !hours.isEmpty }
    public var isWarning: Bool { !hazards.isEmpty }

    /// One-line advice, e.g. "Дождь до 70% — возьми зонт. Ощущается как −18°, оденься теплее."
    public var adviceRu: String {
        guard isCovered else { return "Прогноз пока не дотягивается до этого времени." }
        var parts: [String] = []
        let p = maxPrecipitationProbability.map { " до \($0)%" } ?? ""
        if hazards.contains(.rain) && hazards.contains(.snow) {
            parts.append("Дождь со снегом\(p), возьми зонт.")
        } else if hazards.contains(.rain) {
            parts.append("Дождь\(p), возьми зонт.")
        } else if hazards.contains(.snow) {
            parts.append("Снег\(p), обуй что-нибудь непромокаемое.")
        }
        if hazards.contains(.cold), let t = minApparentTemperature {
            parts.append("Ощущается как \(WeatherFormat.temperature(t)), оденься теплее.")
        }
        if parts.isEmpty {
            let t = minApparentTemperature.map { ", ощущается как \(WeatherFormat.temperature($0))" } ?? ""
            return "Без осадков\(t)."
        }
        return parts.joined(separator: " ")
    }

    /// Notification title, e.g. "Выход в 08:20: дождь".
    public var titleRu: String {
        let names = hazards.map { h -> String in
            switch h {
            case .rain: "дождь"
            case .snow: "снег"
            case .cold: "сильный холод"
            }
        }
        let what = names.isEmpty ? "без осадков" : names.joined(separator: ", ")
        return "Выход в \(departure.leaveTime): \(what)"
    }
}

public enum DepartureAssessor {
    /// Minutes before leaving and after the lesson start that still count as "the way".
    public static let marginMinutes = 30

    public static func assess(_ departure: Departure, forecast: Forecast, settings: WeatherSettings) -> DepartureWeather {
        let window = DateInterval(
            start: departure.leaveAt.addingTimeInterval(TimeInterval(-marginMinutes * 60)),
            end: max(departure.lessonStart, departure.leaveAt).addingTimeInterval(TimeInterval(marginMinutes * 60))
        )
        let hours = forecast.hours(overlapping: window)
        var hazards: [WeatherHazard] = []
        let threshold = settings.precipitationProbability
        // An hour counts when it is likely (probability) or the model already puts real precipitation in it.
        func likely(_ h: WeatherPoint) -> Bool {
            (h.precipitationProbability ?? 0) >= threshold || h.precipitation >= 0.5
        }
        var rain = false, snow = false
        for h in hours where likely(h) {
            // Type from the weather code; with a dry code, guess by temperature.
            let snowy = h.code.isSnow || h.snowfall > 0 || (!h.code.isRain && h.temperature <= 0)
            rain = rain || h.code.isRain || !snowy
            snow = snow || snowy
        }
        if rain { hazards.append(.rain) }
        if snow { hazards.append(.snow) }
        let minFeels = hours.map(\.apparentTemperature).min()
        if let minFeels, minFeels <= settings.coldThreshold {
            hazards.append(.cold)
        }
        return DepartureWeather(
            departure: departure,
            hazards: hazards,
            minApparentTemperature: minFeels,
            maxPrecipitationProbability: hours.compactMap(\.precipitationProbability).max(),
            hours: hours
        )
    }

    /// When to notify: `leadMinutes` before leaving, but never in the past.
    /// nil when it's too late (already time to leave).
    public static func notificationDate(for departure: Departure, settings: WeatherSettings, now: Date) -> Date? {
        guard departure.leaveAt > now else { return nil }
        let fire = departure.leaveAt.addingTimeInterval(TimeInterval(-max(0, settings.leadMinutes) * 60))
        return max(fire, now.addingTimeInterval(5))
    }
}

public enum WeatherFormat {
    /// "−5°", "0°", "12°" (proper minus sign, rounded).
    public static func temperature(_ t: Double) -> String {
        let r = Int(t.rounded())
        return r < 0 ? "−\(-r)°" : "\(r)°"
    }
}
