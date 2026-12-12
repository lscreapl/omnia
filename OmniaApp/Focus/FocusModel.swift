import Foundation
import Observation
import UserNotifications
import ActivityKit
import OmniaDomain

/// The running focus block (survives app restarts) and the log of finished ones.
@Observable
final class FocusModel {
    static let shared = FocusModel()

    private(set) var active: FocusSession?
    private(set) var log: [FocusSession] = []

    private static let activeKey = "omnia.focus.active.v1"
    private static let logKey = "omnia.focus.log.v1"
    private static let notificationID = "omnia.focus.end"

    static let lengths = [15, 25, 45, 50, 90]

    private init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: Self.activeKey) { active = try? JSONDecoder().decode(FocusSession.self, from: data) }
        if let data = d.data(forKey: Self.logKey) { log = (try? JSONDecoder().decode([FocusSession].self, from: data)) ?? [] }
    }

    func start(title: String, minutes: Int, subjectID: UUID? = nil, taskID: UUID? = nil, now: Date = Date()) {
        if active != nil { stop(now: now) }
        let s = FocusSession(title: title, subjectID: subjectID, taskID: taskID, start: now, plannedMinutes: minutes)
        active = s
        persist()
        scheduleEndNotification(for: s)
        startLiveActivity(for: s)
    }

    /// Ends the running block (early or on time) and logs it if it was long enough.
    func stop(now: Date = Date()) {
        guard let s = active else { return }
        log = FocusStats.append(s.finished(at: now), to: log)
        active = nil
        persist()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        endLiveActivities()
    }

    // MARK: Live Activity

    private func startLiveActivity(for s: FocusSession) {
        endLiveActivities()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = FocusActivityAttributes.ContentState(start: s.start, end: s.plannedEnd)
        _ = try? Activity.request(attributes: FocusActivityAttributes(title: s.title),
                                  content: ActivityContent(state: state, staleDate: s.plannedEnd))
    }

    private func endLiveActivities() {
        guard !Activity<FocusActivityAttributes>.activities.isEmpty else { return }
        // Fetch and end them off the main actor so no Activity crosses isolation.
        Task.detached {
            for a in Activity<FocusActivityAttributes>.activities {
                await a.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func minutesThisWeek(subjectID: UUID?, now: Date = Date()) -> Int {
        FocusStats.minutesBySubject(log, since: now.addingTimeInterval(-7 * 86_400))[subjectID] ?? 0
    }

    func totalThisWeek(now: Date = Date()) -> Int {
        FocusStats.total(log, since: now.addingTimeInterval(-7 * 86_400))
    }

    private func persist() {
        let d = UserDefaults.standard
        if let active, let data = try? JSONEncoder().encode(active) { d.set(data, forKey: Self.activeKey) } else { d.removeObject(forKey: Self.activeKey) }
        if let data = try? JSONEncoder().encode(log) { d.set(data, forKey: Self.logKey) }
    }

    private func scheduleEndNotification(for s: FocusSession) {
        let content = UNMutableNotificationContent()
        content.title = "Фокус завершён"
        content.body = "\(s.title) · \(FocusStats.format(minutes: s.plannedMinutes)). Пора сделать перерыв."
        content.sound = .default
        content.threadIdentifier = "omnia.focus"
        let interval = max(1, s.plannedEnd.timeIntervalSinceNow)
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center.add(request)
    }
}
