import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

/// Flashcards due for review, with a peek at the first questions.
struct FlashcardsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "omnia.flashcards", provider: TasksProvider()) { entry in
            FlashcardsWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Карточки")
        .description("Сколько карточек пора повторить и первые вопросы.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct FlashcardsWidgetView: View {
    let entry: LessonsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let day = LocalDay(date: entry.date)
        let info = entry.snapshot.cards
        let count = info?.dueCount(on: day) ?? 0
        let lines = info?.lines(on: day) ?? []
        switch family {
        case .accessoryCircular:
            VStack(spacing: 0) {
                Image(systemName: "rectangle.stack").font(.caption)
                Text("\(count)").font(.title3.weight(.semibold).monospacedDigit())
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Карточки").font(.caption2)
                Text(count == 0 ? "Всё повторено" : RussianPlural.count(count, "карточка", "карточки", "карточек"))
                    .font(.headline)
                if let first = lines.first { Text(first.front).font(.caption).lineLimit(1) }
            }
        default:
            VStack(alignment: .leading, spacing: 5) {
                Label("Карточки", systemImage: "rectangle.stack")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if info == nil {
                    Spacer()
                    Text("Добавь карточки на странице предмета").font(.caption).foregroundStyle(.secondary)
                } else if count == 0 {
                    Spacer()
                    Label("Всё повторено", systemImage: "checkmark.seal").font(.subheadline.weight(.medium))
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(count)").font(.title.weight(.semibold).monospacedDigit())
                        Text("к повторению").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(lines.prefix(family == .systemSmall ? 2 : 3)) { l in
                        HStack(spacing: 6) {
                            Circle().fill(Color(widgetHex: l.colorHex)).frame(width: 6, height: 6)
                            Text(l.front).font(.caption).lineLimit(1)
                            if family != .systemSmall {
                                Spacer(minLength: 4)
                                Text(l.shortTitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
