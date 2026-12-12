import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

@main
struct OmniaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextLessonsWidget()
        TasksWidget()
        ExamWidget()
        GradesWidget()
        FlashcardsWidget()
        FocusLiveActivity()
        LessonLiveActivity()
    }
}

struct LessonsProvider: TimelineProvider {
    func placeholder(in context: Context) -> LessonsEntry {
        LessonsEntry(date: Date(), snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (LessonsEntry) -> Void) {
        completion(LessonsEntry(date: Date(), snapshot: context.isPreview ? .preview : (SnapshotStore.read() ?? .preview)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LessonsEntry>) -> Void) {
        let snap = SnapshotStore.read() ?? .empty
        let now = Date()
        // One entry now and one at every lesson start/end, so "now/next" flips on time without the app.
        var dates = [now]
        dates += snap.changeTimes(from: LocalDay(date: now)).filter { $0 > now }.prefix(40)
        let entries = dates.map { LessonsEntry(date: $0, snapshot: snap) }
        // Ask again after midnight in case the app hasn't run (new day window).
        let tomorrow = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        completion(Timeline(entries: entries, policy: .after(min(tomorrow, dates.last ?? tomorrow).addingTimeInterval(60))))
    }
}

struct NextLessonsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "omnia.nextLessons", provider: LessonsProvider()) { entry in
            NextLessonsView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Ближайшие пары")
        .description("Что сейчас и что дальше по расписанию.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

