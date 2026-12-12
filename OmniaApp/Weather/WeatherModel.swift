import Foundation
import Observation
import CoreLocation
import UserNotifications
import OmniaDomain
import OmniaServices

/// State of the weather module: forecast (cached), settings and the warning
/// notification before the next time the user leaves home for classes.
@Observable
final class WeatherModel {
    static let shared = WeatherModel()
    static let notificationID = "omnia.weather.departure"

    var settings: WeatherSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: WeatherSettings.defaultsKey)
            }
            if settings.place != oldValue.place {
                Task { await refresh(force: true) }
            } else {
                Task { await updateNotification() }
            }
        }
    }
    private(set) var forecast: Forecast?
    private(set) var isLoading = false
    private(set) var lessons: [ResolvedLesson] = []
    private(set) var notificationAuthorization: UNAuthorizationStatus = .notDetermined
    private(set) var scheduledNotification: Date?
    var lastError: String?

    let location = LocationProvider()
    private let client = OpenMeteoClient()
    private static let cacheKey = "omnia.weather.forecast.v1"

    private init() {
        if let data = UserDefaults.standard.data(forKey: WeatherSettings.defaultsKey),
           let decoded = try? JSONDecoder().decode(WeatherSettings.self, from: data) {
            settings = decoded
        } else {
            settings = WeatherSettings()
        }
        if let data = UserDefaults.standard.data(forKey: Self.cacheKey) {
            forecast = try? JSONDecoder().decode(Forecast.self, from: data)
        }
    }

    // MARK: Derived

    var placeTitle: String {
        settings.place?.name ?? "Текущее место"
    }

    func departure(now: Date = Date()) -> Departure? {
        DeparturePlanner.next(lessons: lessons, now: now, travelMinutes: settings.travelMinutes)
    }

    func departureWeather(now: Date = Date()) -> DepartureWeather? {
        guard let d = departure(now: now), let f = forecast else { return nil }
        return DepartureAssessor.assess(d, forecast: f, settings: settings)
    }

    // MARK: Inputs

    /// Called whenever the schedule changes or the app becomes active.
    func update(lessons: [ResolvedLesson]) {
        self.lessons = lessons
        Task {
            if forecast?.isFresh(at: Date()) != true {
                await refresh(force: false, prompt: false)
            } else {
                await updateNotification()
            }
        }
    }

    /// Fetches a new forecast. `prompt` allows asking for location permission (only from the weather screen).
    func refresh(force: Bool, prompt: Bool = true) async {
        guard !isLoading else { return }
        if !force, forecast?.isFresh(at: Date()) == true { return }
        isLoading = true
        defer { isLoading = false }
        do {
            guard let coords = await coordinates(prompt: prompt) else {
                if prompt { lastError = location.isDenied
                    ? "Нет доступа к геолокации. Разреши его в Настройках или выбери город."
                    : "Не удалось определить место. Выбери город в настройках погоды." }
                await updateNotification()
                return
            }
            let f = try await client.forecast(latitude: coords.latitude, longitude: coords.longitude)
            forecast = f
            AppEnvironment.model.schedule.refreshReminders()
            lastError = nil
            if let data = try? JSONEncoder().encode(f) {
                UserDefaults.standard.set(data, forKey: Self.cacheKey)
            }
        } catch {
            lastError = "Не удалось обновить прогноз: \(error.localizedDescription)"
        }
        await updateNotification()
    }

    private func coordinates(prompt: Bool) async -> Coordinates? {
        if let p = settings.place { return Coordinates(latitude: p.latitude, longitude: p.longitude) }
        if let c = await location.current(prompt: prompt) { return c }
        // Fall back to where the last forecast was for (e.g. permission not asked yet on launch).
        return forecast.map { Coordinates(latitude: $0.latitude, longitude: $0.longitude) }
    }

    func searchPlaces(_ query: String) async -> [SavedPlace] {
        (try? await client.searchPlaces(query)) ?? []
    }

    // MARK: Notification

    func requestNotifications() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await updateNotification()
    }

    /// Keeps exactly one pending warning: for the next departure, only if rain, snow or severe cold is expected.
    func updateNotification() async {
        let center = UNUserNotificationCenter.current()
        notificationAuthorization = await center.notificationSettings().authorizationStatus
        let allowed: Bool = [UNAuthorizationStatus.authorized, .provisional, .ephemeral].contains(notificationAuthorization)
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        scheduledNotification = nil

        let now = Date()
        guard settings.notificationsEnabled, allowed,
              let weather = departureWeather(now: now), weather.isWarning,
              let fire = DepartureAssessor.notificationDate(for: weather.departure, settings: settings, now: now)
        else { return }

        let content = UNMutableNotificationContent()
        content.title = weather.titleRu
        content.body = weather.adviceRu + " \(weather.departure.subjectName) в \(weather.departure.lessonTime)."
        content.sound = .default
        content.threadIdentifier = "omnia.weather"
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
            scheduledNotification = fire
        } catch {
            scheduledNotification = nil
        }
    }
}

struct Coordinates: Sendable, Hashable {
    var latitude: Double
    var longitude: Double
}

/// One-shot "where am I" on top of CLLocationUpdate.
@Observable
final class LocationProvider {
    private let manager = CLLocationManager()
    private(set) var status: CLAuthorizationStatus

    init() {
        status = manager.authorizationStatus
    }

    var isDenied: Bool { status == .denied || status == .restricted }

    /// nil when permission is missing (and `prompt` is false), denied, or no fix within 15 s.
    func current(prompt: Bool) async -> Coordinates? {
        status = manager.authorizationStatus
        if isDenied { return nil }
        if status == .notDetermined {
            guard prompt else { return nil }
            manager.requestWhenInUseAuthorization()
        }
        let session = CLServiceSession(authorization: .whenInUse)
        defer {
            session.invalidate()
            status = manager.authorizationStatus
        }
        let lookup = Task { () -> Coordinates? in
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let loc = update.location {
                        return Coordinates(latitude: loc.coordinate.latitude, longitude: loc.coordinate.longitude)
                    }
                    if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
                        return nil
                    }
                }
            } catch {}
            return nil
        }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(15))
            lookup.cancel()
        }
        defer { timeout.cancel() }
        return await lookup.value
    }
}
