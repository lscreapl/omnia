import Foundation
import Observation
import SwiftData
import UserNotifications
import OmniaDomain
import OmniaData

/// Keeps pending local notifications in sync with the schedule and open homework.
/// The plan itself is pure (`ReminderPlanner`); this only talks to UNUserNotificationCenter.
@Observable
final class ReminderScheduler {
    static let shared = ReminderScheduler()

    var settings: ReminderSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) {
                UserDefaults.standard.set(data, forKey: ReminderSettings.defaultsKey)
            }
        }
    }
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var pendingCount = 0
    private(set) var nextFire: Date?

    private let center = UNUserNotificationCenter.current()
    private let presenter = ForegroundPresenter()
    private var work: Task<Void, Never>?

    private init() {
        if let data = UserDefaults.standard.data(forKey: ReminderSettings.defaultsKey),
           let decoded = try? JSONDecoder().decode(ReminderSettings.self, from: data) {
            settings = decoded
        } else {
            settings = ReminderSettings()
        }
        center.delegate = presenter
    }

    /// Asks for permission if it hasn't been asked yet. Returns whether notifications may be shown.
    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await updateAuthorization()
        return granted
    }

    func updateAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    var isAllowed: Bool {
        authorization == .authorized || authorization == .provisional || authorization == .ephemeral
    }

    /// Recomputes reminders. Cheap to call often: runs are coalesced and only changed
    /// requests are removed or added.
    func refresh(lessons: [ResolvedLesson], context: ModelContext, weather: [LocalDay: String] = [:],
                 extras: [LocalDay: [String]] = [:], subjectExtras: [UUID: String] = [:]) {
        let homework = Self.openHomework(context)
        let settings = settings
        let travel = WeatherModel.shared.settings.travelMinutes
        work?.cancel()
        work = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let planned = ReminderPlanner.plan(lessons: lessons, homework: homework, settings: settings, now: Date(), weather: weather,
                                               morningExtras: extras, subjectExtras: subjectExtras, travelMinutes: travel)
            await apply(planned)
        }
    }

    private func apply(_ planned: [PlannedReminder]) async {
        await updateAuthorization()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let target = isAllowed ? planned : []
        let diff = ReminderPlanner.diff(pending: pending, planned: target)
        if !diff.remove.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: diff.remove)
        }
        for reminder in diff.add {
            guard !Task.isCancelled else { return }
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            content.threadIdentifier = reminder.threadID
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: reminder.fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
        pendingCount = target.count
        nextFire = target.first?.fireDate
    }

    private static func openHomework(_ context: ModelContext) -> [HomeworkItem] {
        let d = FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone })
        let tasks = (try? context.fetch(d)) ?? []
        return tasks.compactMap { t in
            guard t.dueDay != nil else { return nil }
            return HomeworkItem(id: t.id, title: t.title, dueDay: t.due, occurrenceID: t.occurrenceID)
        }
    }
}

/// Shows reminders as banners even while the app is open.
nonisolated final class ForegroundPresenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
