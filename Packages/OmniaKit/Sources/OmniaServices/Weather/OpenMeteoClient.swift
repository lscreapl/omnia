import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import OmniaDomain

/// Open-Meteo: free forecast and geocoding, no API key.
/// Docs: https://open-meteo.com/en/docs, https://open-meteo.com/en/docs/geocoding-api
public struct OpenMeteoClient: Sendable {
    public var forecastURL: URL
    public var geocodingURL: URL
    private let session: URLSession

    public init(
        forecastURL: URL = URL(string: "https://api.open-meteo.com/v1/forecast")!,
        geocodingURL: URL = URL(string: "https://geocoding-api.open-meteo.com/v1/search")!,
        session: URLSession = .shared
    ) {
        self.forecastURL = forecastURL
        self.geocodingURL = geocodingURL
        self.session = session
    }

    static let currentFields = ["temperature_2m", "apparent_temperature", "is_day", "precipitation", "snowfall",
                                "weather_code", "wind_speed_10m"]
    static let hourlyFields = ["temperature_2m", "apparent_temperature", "precipitation_probability", "precipitation",
                               "snowfall", "weather_code", "wind_speed_10m", "is_day"]
    static let dailyFields = ["weather_code", "temperature_2m_max", "temperature_2m_min", "precipitation_probability_max"]

    public func forecastRequest(latitude: Double, longitude: Double, days: Int = 4) -> URLRequest {
        var c = URLComponents(url: forecastURL, resolvingAgainstBaseURL: false)!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", longitude)),
            URLQueryItem(name: "current", value: Self.currentFields.joined(separator: ",")),
            URLQueryItem(name: "hourly", value: Self.hourlyFields.joined(separator: ",")),
            URLQueryItem(name: "daily", value: Self.dailyFields.joined(separator: ",")),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "forecast_days", value: String(days)),
        ]
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 20
        return req
    }

    public func forecast(latitude: Double, longitude: Double, now: Date = Date()) async throws -> Forecast {
        let data = try await send(forecastRequest(latitude: latitude, longitude: longitude))
        return try Self.parseForecast(data, fetchedAt: now)
    }

    public func searchPlaces(_ query: String, count: Int = 8) async throws -> [SavedPlace] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 2 else { return [] }
        var c = URLComponents(url: geocodingURL, resolvingAgainstBaseURL: false)!
        c.queryItems = [
            URLQueryItem(name: "name", value: q),
            URLQueryItem(name: "count", value: String(count)),
            URLQueryItem(name: "language", value: "ru"),
            URLQueryItem(name: "format", value: "json"),
        ]
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 15
        return try Self.parsePlaces(try await send(req))
    }

    // MARK: Parsing

    struct ForecastResponse: Decodable {
        struct Current: Decodable {
            let time: Double
            let temperature_2m: Double?
            let apparent_temperature: Double?
            let is_day: Int?
            let precipitation: Double?
            let snowfall: Double?
            let weather_code: Int?
            let wind_speed_10m: Double?
        }
        struct Hourly: Decodable {
            let time: [Double]
            let temperature_2m: [Double?]?
            let apparent_temperature: [Double?]?
            let precipitation_probability: [Int?]?
            let precipitation: [Double?]?
            let snowfall: [Double?]?
            let weather_code: [Int?]?
            let wind_speed_10m: [Double?]?
            let is_day: [Int?]?
        }
        struct Daily: Decodable {
            let time: [Double]
            let weather_code: [Int?]?
            let temperature_2m_max: [Double?]?
            let temperature_2m_min: [Double?]?
            let precipitation_probability_max: [Int?]?
        }
        let latitude: Double
        let longitude: Double
        let utc_offset_seconds: Int?
        let current: Current?
        let hourly: Hourly?
        let daily: Daily?
    }

    public static func parseForecast(_ data: Data, fetchedAt: Date) throws -> Forecast {
        guard let r = try? JSONDecoder().decode(ForecastResponse.self, from: data) else { throw ServiceError.invalidResponse }
        let offset = r.utc_offset_seconds ?? 0

        func at<T>(_ a: [T?]?, _ i: Int) -> T? {
            guard let a, i < a.count else { return nil }
            return a[i]
        }

        var hourly: [WeatherPoint] = []
        if let h = r.hourly {
            for (i, t) in h.time.enumerated() {
                guard let temp = at(h.temperature_2m, i) else { continue }
                hourly.append(WeatherPoint(
                    time: Date(timeIntervalSince1970: t),
                    temperature: temp,
                    apparentTemperature: at(h.apparent_temperature, i) ?? temp,
                    precipitationProbability: at(h.precipitation_probability, i),
                    precipitation: at(h.precipitation, i) ?? 0,
                    snowfall: at(h.snowfall, i) ?? 0,
                    code: WeatherCode(at(h.weather_code, i) ?? 0),
                    windSpeed: at(h.wind_speed_10m, i) ?? 0,
                    isDay: (at(h.is_day, i) ?? 1) != 0
                ))
            }
        }

        let current: WeatherPoint
        if let c = r.current, let temp = c.temperature_2m {
            current = WeatherPoint(
                time: Date(timeIntervalSince1970: c.time),
                temperature: temp,
                apparentTemperature: c.apparent_temperature ?? temp,
                precipitation: c.precipitation ?? 0,
                snowfall: c.snowfall ?? 0,
                code: WeatherCode(c.weather_code ?? 0),
                windSpeed: c.wind_speed_10m ?? 0,
                isDay: (c.is_day ?? 1) != 0
            )
        } else if let first = hourly.last(where: { $0.time <= fetchedAt }) ?? hourly.first {
            current = first
        } else {
            throw ServiceError.invalidResponse
        }

        var daily: [DailyWeather] = []
        if let d = r.daily {
            for (i, t) in d.time.enumerated() {
                guard let lo = at(d.temperature_2m_min, i), let hi = at(d.temperature_2m_max, i) else { continue }
                // Daily `time` is local midnight as a unix timestamp.
                let local = Int(t) + offset
                let dayNumber = local >= 0 ? local / 86_400 : -((-local + 86_399) / 86_400)
                daily.append(DailyWeather(
                    day: LocalDay(dayNumber: dayNumber),
                    code: WeatherCode(at(d.weather_code, i) ?? 0),
                    temperatureMin: lo,
                    temperatureMax: hi,
                    precipitationProbabilityMax: at(d.precipitation_probability_max, i)
                ))
            }
        }

        return Forecast(latitude: r.latitude, longitude: r.longitude, utcOffsetSeconds: offset,
                        fetchedAt: fetchedAt, current: current, hourly: hourly, daily: daily)
    }

    struct GeocodingResponse: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
            let admin1: String?
        }
        let results: [Result]?
    }

    public static func parsePlaces(_ data: Data) throws -> [SavedPlace] {
        guard let r = try? JSONDecoder().decode(GeocodingResponse.self, from: data) else { throw ServiceError.invalidResponse }
        return (r.results ?? []).map { p in
            let detail = [p.admin1, p.country].compactMap { $0 }.filter { $0 != p.name }.joined(separator: ", ")
            return SavedPlace(name: p.name, detail: detail.isEmpty ? nil : detail, latitude: p.latitude, longitude: p.longitude)
        }
    }

    // MARK: Transport

    private func send(_ req: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw ServiceError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        return data
    }
}
