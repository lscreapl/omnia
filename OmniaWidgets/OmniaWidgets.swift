import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

@main
struct OmniaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextLessonsWidget()
    }
}

struct LessonsEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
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

struct NextLessonsView: View {
    let entry: LessonsEntry
    @Environment(\.widgetFamily) private var family

    private var day: LocalDay { LocalDay(date: entry.date) }
    private var time: TimeOfDay {
        let c = Calendar.current.dateComponents([.hour, .minute], from: entry.date)
        return TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }

    var body: some View {
        if !entry.snapshot.scheduleEnabled {
            Label("Модуль выключен", systemImage: "calendar.badge.minus").font(.caption)
        } else {
            let upcoming = entry.snapshot.upcoming(after: day, time: time, limit: limit)
            switch family {
            case .accessoryInline:
                if let l = upcoming.first { Text("\(l.start.description) \(l.shortTitle)") } else { Text("Пар нет") }
            case .accessoryRectangular:
                if let l = upcoming.first {
                    VStack(alignment: .leading) {
                        Text(header(for: l)).font(.caption2)
                        Text(l.shortTitle).font(.headline).lineLimit(1)
                        Text([l.start.description + "–" + l.end.description, l.room].compactMap { $0 }.joined(separator: " · ")).font(.caption2)
                    }
                } else {
                    Text("Пар нет")
                }
            default:
                list(upcoming)
            }
        }
    }

    private var limit: Int {
        switch family {
        case .systemSmall: 2
        case .systemMedium: 3
        case .systemLarge: 7
        default: 1
        }
    }

    private func header(for l: WidgetSnapshot.Lesson) -> String {
        if l.day == day && l.start <= time { return "Сейчас" }
        switch LocalDay.days(from: day, to: l.day) {
        case 0: return "Сегодня"
        case 1: return "Завтра"
        default: return l.day.weekday.fullRu
        }
    }

    @ViewBuilder
    private func list(_ lessons: [WidgetSnapshot.Lesson]) -> some View {
        if lessons.isEmpty {
            VStack(alignment: .leading) {
                Text("Omnia").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(entry.snapshot.timetableName == nil ? "Добавь расписание в приложении" : "Пар на неделе больше нет")
                    .font(.callout)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading, spacing: family == .systemSmall ? 6 : 8) {
                ForEach(Array(lessons.enumerated()), id: \.element.id) { index, l in
                    if index == 0 || lessons[index - 1].day != l.day {
                        Text(header(for: l))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 2).fill(Color(widgetHex: l.colorHex)).frame(width: 3)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 3) {
                                if l.isMoved { Image(systemName: "arrow.turn.down.right").font(.system(size: 8, weight: .bold)) }
                                Text(family == .systemSmall ? l.shortTitle : l.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            Text([l.start.description + "–" + l.end.description, l.room].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

extension Color {
    init(widgetHex hex: String) {
        var s = hex
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt32(s, radix: 16) ?? 0x888888
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension WidgetSnapshot {
    static var preview: WidgetSnapshot {
        let today = LocalDay.today()
        func lesson(_ t: String, _ h: Int, _ m: Int, _ color: String, _ room: String?) -> Lesson {
            let start = TimeOfDay(hour: h, minute: m)
            return Lesson(id: UUID(), day: today, start: start, end: start.adding(minutes: 95), pairNumber: 1, part: .full,
                          title: t, shortTitle: t, colorHex: color, room: room, kind: nil, isCancelled: false, isMoved: false)
        }
        return WidgetSnapshot(generatedAt: Date(), timetableName: "Пример", scheduleEnabled: true, lessons: [
            lesson("Китайский", 10, 40, "#E5484D", "301"),
            lesson("Матан", 12, 40, "#4F7DF3", "Б-1"),
            lesson("Физика", 14, 20, "#30A46C", nil),
        ])
    }
}
