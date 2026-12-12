import SwiftUI
import UIKit
import OmniaDomain

/// A week of lessons as one tidy picture, to send to a group chat.
struct WeekPoster: View {
    let title: String
    let monday: LocalDay
    let lessons: [ResolvedLesson]

    var body: some View {
        let days = (0..<7).map { monday.adding(days: $0) }
        let byDay = Dictionary(grouping: lessons.filter { $0.occurrence.status == .scheduled }, by: \.day)
        let shown = days.filter { !(byDay[$0] ?? []).isEmpty || $0.weekday.rawValue <= 5 }
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.bold))
                Text(range(days)).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shown, id: \.self) { day in
                let list = (byDay[day] ?? []).sorted { $0.time.start < $1.time.start }
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(day.weekday.fullRu), \(day.day).\(String(format: "%02d", day.month))")
                        .font(.headline)
                    if list.isEmpty {
                        Text("Пар нет").font(.subheadline).foregroundStyle(.secondary)
                    }
                    ForEach(list) { l in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            RoundedRectangle(cornerRadius: 2).fill(Color(hex: l.subject.colorHex)).frame(width: 4, height: 16)
                            Text("\(l.time.start)–\(l.time.end)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                            Text(l.subject.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            Spacer(minLength: 4)
                            if let room = l.occurrence.room, !room.isEmpty {
                                Text(room).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(white: 0.96), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Text("Omnia").font(.caption2).foregroundStyle(.tertiary).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .frame(width: 400)
        .background(.white)
        .environment(\.colorScheme, .light)
    }

    private func range(_ days: [LocalDay]) -> String {
        guard let a = days.first, let b = days.last else { return "" }
        return String(format: "%02d.%02d – %02d.%02d.%04d", a.day, a.month, b.day, b.month, b.year)
    }

    /// The poster as an image, at 3× for crisp text.
    @MainActor
    static func image(title: String, monday: LocalDay, lessons: [ResolvedLesson]) -> UIImage? {
        let renderer = ImageRenderer(content: WeekPoster(title: title, monday: monday, lessons: lessons))
        renderer.scale = 3
        return renderer.uiImage
    }
}

struct SharedImage: Identifiable {
    let image: UIImage
    let id = UUID()
}
