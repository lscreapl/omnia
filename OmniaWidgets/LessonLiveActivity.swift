import ActivityKit
import WidgetKit
import SwiftUI

/// Lock Screen and Dynamic Island card of the current lesson: room and time left.
struct LessonLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LessonActivityAttributes.self) { context in
            let color = Color(widgetHex: context.attributes.colorHex)
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                    Text(details(context.state)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    if let next = context.state.next {
                        Text(next).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                    .font(.title2.weight(.semibold).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 100)
            }
            .padding()
            .activityBackgroundTint(nil)
        } dynamicIsland: { context in
            let color = Color(widgetHex: context.attributes.colorHex)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.room ?? "Пара", systemImage: "book.closed").font(.caption).foregroundStyle(color)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 90)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(context.attributes.title).lineLimit(1)
                        ProgressView(timerInterval: context.state.start...context.state.end, countsDown: false) {
                            EmptyView()
                        } currentValueLabel: {
                            EmptyView()
                        }
                        .tint(color)
                        if let next = context.state.next {
                            Text(next).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
            } compactLeading: {
                Circle().fill(color).frame(width: 10, height: 10)
            } compactTrailing: {
                Text(timerInterval: context.state.start...context.state.end, countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 44)
            } minimal: {
                Circle().fill(color).frame(width: 10, height: 10)
            }
        }
    }

    private func details(_ s: LessonActivityAttributes.ContentState) -> String {
        let time = s.start.formatted(date: .omitted, time: .shortened) + "–" + s.end.formatted(date: .omitted, time: .shortened)
        return [s.room.map { "ауд. \($0)" }, time].compactMap { $0 }.joined(separator: " · ")
    }
}
