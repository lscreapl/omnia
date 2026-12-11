import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

struct TasksProvider: TimelineProvider {
    func placeholder(in context: Context) -> LessonsEntry {
        LessonsEntry(date: Date(), snapshot: .tasksPreview)
    }

    func getSnapshot(in context: Context, completion: @escaping (LessonsEntry) -> Void) {
        completion(LessonsEntry(date: Date(), snapshot: context.isPreview ? .tasksPreview : (SnapshotStore.read() ?? .tasksPreview)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LessonsEntry>) -> Void) {
        let now = Date()
        // "Today/overdue" changes at midnight; the app reloads widgets whenever tasks change.
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400))
        let snap = SnapshotStore.read() ?? .empty
        completion(Timeline(entries: [LessonsEntry(date: now, snapshot: snap), LessonsEntry(date: midnight.addingTimeInterval(5), snapshot: snap)],
                            policy: .after(midnight.addingTimeInterval(60))))
    }
}

struct TasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "omnia.tasks", provider: TasksProvider()) { entry in
            TasksWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Задачи")
        .description("Просроченные и ближайшие задачи и домашка.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct TasksWidgetView: View {
    let entry: LessonsEntry
    @Environment(\.widgetFamily) private var family

    private var today: LocalDay { LocalDay(date: entry.date) }

    var body: some View {
        let tasks = entry.snapshot.dueTasks(today: today)
        let urgent = tasks.filter { ($0.due ?? today) <= today }
        switch family {
        case .accessoryInline:
            Text(urgent.isEmpty ? "Задач на сегодня нет" : "Задачи: \(urgent.count)")
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text(urgent.isEmpty ? "Сегодня свободно" : "На сегодня: \(urgent.count)").font(.caption2)
                if let first = (urgent.first ?? tasks.first) {
                    Text(first.title).font(.headline).lineLimit(2)
                }
            }
        default:
            list(tasks)
        }
    }

    @ViewBuilder
    private func list(_ tasks: [WidgetSnapshot.TaskLine]) -> some View {
        let limit = family == .systemSmall ? 3 : 4
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Задачи").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if !tasks.isEmpty { Text("\(tasks.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
            }
            if tasks.isEmpty {
                Spacer()
                Text("На неделе всё сделано").font(.callout)
            }
            ForEach(tasks.prefix(limit)) { t in
                HStack(alignment: .top, spacing: 6) {
                    Circle().strokeBorder(t.colorHex.map { Color(widgetHex: $0) } ?? .accentColor, lineWidth: 1.5)
                        .frame(width: 11, height: 11)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.title).font(.caption.weight(.medium)).lineLimit(family == .systemSmall ? 1 : 2)
                        Text(label(t)).font(.caption2)
                            .foregroundStyle((t.due ?? today) < today ? Color.red : Color.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func label(_ t: WidgetSnapshot.TaskLine) -> String {
        var parts: [String] = []
        if let s = t.subject { parts.append(s) }
        if let d = t.due {
            switch LocalDay.days(from: today, to: d) {
            case ..<0: parts.append("просрочено")
            case 0: parts.append("сегодня")
            case 1: parts.append("завтра")
            default: parts.append(d.weekday.shortRu + " " + String(format: "%02d.%02d", d.day, d.month))
            }
        }
        return parts.joined(separator: " · ")
    }
}

extension WidgetSnapshot {
    static var tasksPreview: WidgetSnapshot {
        let today = LocalDay.today()
        return WidgetSnapshot(generatedAt: Date(), timetableName: "Пример", scheduleEnabled: true, lessons: [], tasks: [
            TaskLine(id: UUID(), title: "Сдать реферат", due: today.adding(days: -1)),
            TaskLine(id: UUID(), title: "Выучить 20 иероглифов", due: today, subject: "Китайский", colorHex: "#E5484D"),
            TaskLine(id: UUID(), title: "Решить №214–220", due: today.adding(days: 1), subject: "Матан", colorHex: "#4F7DF3"),
        ])
    }
}
