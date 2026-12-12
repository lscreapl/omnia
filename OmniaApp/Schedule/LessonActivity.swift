import Foundation
import ActivityKit
import OmniaDomain
import OmniaData

/// Keeps one Live Activity for the lesson in progress (or starting within 15 minutes):
/// title, room, a countdown to the bell and what comes next. Refreshed with the widgets.
enum LessonActivity {
    static let enabledKey = "lessonActivity.enabled"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    nonisolated struct Wanted: Sendable {
        var attributes: LessonActivityAttributes
        var state: LessonActivityAttributes.ContentState
    }

    static func update(now: Date = Date()) {
        guard !ScreenshotMode.isActive else { return }
        var wanted: Wanted?
        if isEnabled, let snap = SnapshotStore.read(), snap.scheduleEnabled, let pick = snap.liveLesson(at: now),
           let start = pick.lesson.day.date(at: pick.lesson.start), let end = pick.lesson.day.date(at: pick.lesson.end) {
            let next = pick.next.map { "Дальше: \($0.shortTitle) в \($0.start)" + ($0.room.map { ", \($0)" } ?? "") }
            wanted = Wanted(
                attributes: LessonActivityAttributes(lessonID: pick.lesson.id, title: pick.lesson.title, colorHex: pick.lesson.colorHex),
                state: .init(start: start, end: end, room: pick.lesson.room, next: next))
        }
        let request = wanted
        // Activities are touched off the main actor so none crosses isolation.
        Task.detached { await apply(request) }
    }

    nonisolated private static func apply(_ wanted: Wanted?) async {
        let all = Activity<LessonActivityAttributes>.activities
        for a in all where a.attributes.lessonID != wanted?.attributes.lessonID {
            await a.end(nil, dismissalPolicy: .immediate)
        }
        guard let wanted, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: wanted.state, staleDate: wanted.state.end)
        if let current = all.first(where: { $0.attributes.lessonID == wanted.attributes.lessonID }) {
            await current.update(content)
        } else {
            _ = try? Activity.request(attributes: wanted.attributes, content: content)
        }
    }
}
