import Foundation

/// WMO weather interpretation code, as returned by Open-Meteo (`weather_code`).
public struct WeatherCode: Hashable, Codable, Sendable {
    public var rawValue: Int

    public init(_ rawValue: Int) { self.rawValue = rawValue }

    public enum Condition: Sendable, Hashable {
        case clear, partlyCloudy, cloudy, fog
        case drizzle, rain, freezingRain, showers
        case snow, snowShowers
        case thunderstorm
    }

    public var condition: Condition {
        switch rawValue {
        case 0: .clear
        case 1, 2: .partlyCloudy
        case 3: .cloudy
        case 45, 48: .fog
        case 51, 53, 55: .drizzle
        case 56, 57, 66, 67: .freezingRain
        case 61, 63, 65: .rain
        case 80, 81, 82: .showers
        case 71, 73, 75, 77: .snow
        case 85, 86: .snowShowers
        case 95, 96, 99: .thunderstorm
        default: .cloudy
        }
    }

    public var isRain: Bool {
        switch condition {
        case .drizzle, .rain, .freezingRain, .showers, .thunderstorm: true
        default: false
        }
    }

    public var isSnow: Bool { condition == .snow || condition == .snowShowers }

    public var titleRu: String {
        switch rawValue {
        case 0: "Ясно"
        case 1: "Преимущественно ясно"
        case 2: "Переменная облачность"
        case 3: "Пасмурно"
        case 45, 48: "Туман"
        case 51, 53, 55: "Морось"
        case 56, 57: "Ледяная морось"
        case 61: "Небольшой дождь"
        case 63: "Дождь"
        case 65: "Сильный дождь"
        case 66, 67: "Ледяной дождь"
        case 71: "Небольшой снег"
        case 73: "Снег"
        case 75: "Сильный снег"
        case 77: "Снежная крупа"
        case 80: "Небольшой ливень"
        case 81: "Ливень"
        case 82: "Сильный ливень"
        case 85: "Снегопад"
        case 86: "Сильный снегопад"
        case 95: "Гроза"
        case 96, 99: "Гроза с градом"
        default: "—"
        }
    }

    /// SF Symbol name.
    public func symbol(isDay: Bool = true) -> String {
        switch condition {
        case .clear: isDay ? "sun.max" : "moon.stars"
        case .partlyCloudy: isDay ? "cloud.sun" : "cloud.moon"
        case .cloudy: "cloud"
        case .fog: "cloud.fog"
        case .drizzle: "cloud.drizzle"
        case .rain, .showers: rawValue == 65 || rawValue == 82 ? "cloud.heavyrain" : "cloud.rain"
        case .freezingRain: "cloud.sleet"
        case .snow, .snowShowers: "cloud.snow"
        case .thunderstorm: "cloud.bolt.rain"
        }
    }
}

/// Weather at one moment (current conditions) or for one hour starting at `time`.
public struct WeatherPoint: Hashable, Codable, Sendable {
    public var time: Date
    /// °C
    public var temperature: Double
    /// "Feels like", °C
    public var apparentTemperature: Double
    /// 0…100, nil for current conditions.
    public var precipitationProbability: Int?
    /// mm (rain + showers + snow water equivalent)
    public var precipitation: Double
    /// cm
    public var snowfall: Double
    public var code: WeatherCode
    /// km/h
    public var windSpeed: Double
    public var isDay: Bool

    public init(time: Date, temperature: Double, apparentTemperature: Double, precipitationProbability: Int? = nil,
                precipitation: Double = 0, snowfall: Double = 0, code: WeatherCode, windSpeed: Double = 0, isDay: Bool = true) {
        self.time = time
        self.temperature = temperature
        self.apparentTemperature = apparentTemperature
        self.precipitationProbability = precipitationProbability
        self.precipitation = precipitation
        self.snowfall = snowfall
        self.code = code
        self.windSpeed = windSpeed
        self.isDay = isDay
    }
}

public struct DailyWeather: Hashable, Codable, Sendable {
    public var day: LocalDay
    public var code: WeatherCode
    public var temperatureMin: Double
    public var temperatureMax: Double
    public var precipitationProbabilityMax: Int?

    public init(day: LocalDay, code: WeatherCode, temperatureMin: Double, temperatureMax: Double, precipitationProbabilityMax: Int? = nil) {
        self.day = day
        self.code = code
        self.temperatureMin = temperatureMin
        self.temperatureMax = temperatureMax
        self.precipitationProbabilityMax = precipitationProbabilityMax
    }
}

extension DailyWeather {
    /// "−3…+1°, снег" — one line for the morning overview.
    public var briefRu: String {
        func t(_ v: Double) -> String {
            let n = Int(v.rounded())
            return n > 0 ? "+\(n)" : n < 0 ? "−\(-n)" : "0"
        }
        let lo = t(temperatureMin), hi = t(temperatureMax)
        var s = (lo == hi ? lo : "\(lo)…\(hi)") + "°, " + code.titleRu.lowercased()
        if !code.isRain && !code.isSnow, let p = precipitationProbabilityMax, p >= 50 { s += ", осадки \(p)%" }
        return s
    }
}

public struct Forecast: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double
    /// Offset of the forecast location's time zone.
    public var utcOffsetSeconds: Int
    public var fetchedAt: Date
    public var current: WeatherPoint
    public var hourly: [WeatherPoint]
    public var daily: [DailyWeather]

    public init(latitude: Double, longitude: Double, utcOffsetSeconds: Int = 0, fetchedAt: Date,
                current: WeatherPoint, hourly: [WeatherPoint], daily: [DailyWeather]) {
        self.latitude = latitude
        self.longitude = longitude
        self.utcOffsetSeconds = utcOffsetSeconds
        self.fetchedAt = fetchedAt
        self.current = current
        self.hourly = hourly.sorted { $0.time < $1.time }
        self.daily = daily
    }

    /// Hours whose [time, time + 1h) overlaps `interval`.
    public func hours(overlapping interval: DateInterval) -> [WeatherPoint] {
        hourly.filter { $0.time < interval.end && $0.time.addingTimeInterval(3600) > interval.start }
    }

    /// Hours from the one containing `now`, at most `count`.
    public func hours(from now: Date, count: Int) -> [WeatherPoint] {
        Array(hourly.filter { $0.time.addingTimeInterval(3600) > now }.prefix(count))
    }

    /// True when the forecast still covers `date` and is younger than `maxAge`.
    public func isFresh(at now: Date, maxAge: TimeInterval = 3600) -> Bool {
        now.timeIntervalSince(fetchedAt) < maxAge
    }
}

/// A place picked by name instead of the current location.
public struct SavedPlace: Hashable, Codable, Sendable {
    public var name: String
    public var detail: String?
    public var latitude: Double
    public var longitude: Double

    public init(name: String, detail: String? = nil, latitude: Double, longitude: Double) {
        self.name = name
        self.detail = detail
        self.latitude = latitude
        self.longitude = longitude
    }
}
