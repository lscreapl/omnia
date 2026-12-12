import WidgetKit
import SwiftUI
import OmniaDomain
import OmniaData

/// Average mark per subject, weakest first.
struct GradesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "omnia.grades", provider: TasksProvider()) { entry in
            GradesWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Оценки")
        .description("Средний балл по предметам: сначала те, что стоит подтянуть.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct GradesWidgetView: View {
    let entry: LessonsEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let lines = entry.snapshot.grades ?? []
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Оценки").font(.caption2)
                if lines.isEmpty {
                    Text("Пока нет").font(.headline)
                }
                ForEach(lines.prefix(2)) { l in
                    Text("\(l.shortTitle) \(l.average)").font(.headline).lineLimit(1)
                }
            }
        default:
            VStack(alignment: .leading, spacing: 5) {
                Label("Оценки", systemImage: "graduationcap")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                if lines.isEmpty {
                    Spacer()
                    Text("Поставь первую оценку в карточке пары").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(lines.prefix(4)) { l in
                    HStack(spacing: 6) {
                        Circle().fill(Color(widgetHex: l.colorHex)).frame(width: 8, height: 8)
                        Text(l.shortTitle).font(.caption.weight(.medium)).lineLimit(1)
                        Spacer(minLength: 4)
                        if family != .systemSmall {
                            Text(l.recent.map(String.init).joined(separator: " "))
                                .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Text(l.average).font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(l.rounded <= 3 ? Color.orange : Color.primary)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
