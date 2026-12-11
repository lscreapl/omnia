import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

/// Countdown to the nearest exam-like task (экзамен, зачёт, контрольная…).
struct ExamWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "omnia.exam", provider: TasksProvider()) { entry in
            ExamWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("До экзамена")
        .description("Сколько дней до ближайшего экзамена, зачёта или контрольной.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct ExamWidgetView: View {
    let entry: LessonsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let exams = entry.snapshot.exams(today: LocalDay(date: entry.date))
        let next = exams.first
        switch family {
        case .accessoryInline:
            Text(next.map { "\($0.title) — \($0.countdown)" } ?? "Экзаменов не видно")
        case .accessoryCircular:
            VStack(spacing: 0) {
                Text(next.map { "\($0.daysLeft)" } ?? "—").font(.title2.weight(.semibold).monospacedDigit())
                Text("дн.").font(.caption2)
            }
            .widgetAccentable()
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text(next?.countdown.capitalizedFirst ?? "Экзаменов не видно").font(.caption2)
                if let next { Text(next.title).font(.headline).lineLimit(2) }
            }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Label("До экзамена", systemImage: "graduationcap")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let next {
                    Text("\(next.daysLeft)").font(.system(size: 44, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(next.daysLeft <= 2 ? Color.orange : Color.primary)
                    Text(next.title).font(.caption.weight(.medium)).lineLimit(2)
                    Text(next.dateLabel).font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("Добавь задачу «Экзамен по …» с датой").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
