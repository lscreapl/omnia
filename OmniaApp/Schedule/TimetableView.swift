import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// Day-column timetable: fixed time axis on the left, horizontally paging days.
/// 3-day mode snaps by day, 7-day mode pages by week. Pinch switches between them.
struct TimetableView: View {
    @Environment(ScheduleModel.self) private var schedule
    @Query(filter: #Predicate<TaskRecord> { !$0.isDone && $0.occurrenceID != nil }) private var homeworkTasks: [TaskRecord]
    let timetable: Timetable
    @Binding var dayCount: Int
    /// First visible day (kept in sync with scrolling).
    @Binding var firstVisible: LocalDay
    var onTap: (ResolvedLesson) -> Void

    /// Scroll window: a year around today, starting on a Monday so week pages align.
    private let window: [LocalDay] = {
        let start = LocalDay.today().mondayOfWeek.adding(days: -7 * 26)
        return (0..<(7 * 53)).map { start.adding(days: $0) }
    }()

    @State private var scrolledID: LocalDay?
    @GestureState private var pinch: CGFloat = 1

    private let axisWidth: CGFloat = 44
    private let headerHeight: CGFloat = 44

    var body: some View {
        GeometryReader { geo in
            let columnWidth = max(36, (geo.size.width - axisWidth) / CGFloat(dayCount))
            let bodyHeight = max(200, geo.size.height - headerHeight)
            let visibleDays = (0..<dayCount).map { firstVisible.adding(days: $0) }
            let range = schedule.visibleRange(days: visibleDays)
            let layout = TimelineLayout(range: range, height: bodyHeight)
            let lessons = schedule.lessons(from: window.first!, through: window.last!)
            let byDay = Dictionary(grouping: lessons, by: \.day)
            let homework = Set(homeworkTasks.compactMap(\.occurrenceID))

            HStack(alignment: .top, spacing: 0) {
                TimeAxis(layout: layout, boundaries: boundaries(range: range))
                    .frame(width: axisWidth, height: bodyHeight)
                    .padding(.top, headerHeight)

                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(window, id: \.self) { day in
                            DayColumn(
                                day: day,
                                timetable: timetable,
                                lessons: byDay[day] ?? [],
                                homework: homework,
                                layout: layout,
                                lines: boundaries(range: range),
                                headerHeight: headerHeight,
                                compact: dayCount > 3,
                                onTap: onTap
                            )
                            .frame(width: columnWidth, height: geo.size.height)
                            .id(day)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollPosition(id: $scrolledID, anchor: .leading)
                .modifier(PagingBehavior(byWeek: dayCount == 7))
                .animation(.smooth(duration: 0.25), value: range)
            }
            .scaleEffect(x: pinchPreviewScale, y: 1, anchor: .center)
            .gesture(
                MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        if value.magnification < 0.85, dayCount == 3 { switchTo(7) }
                        if value.magnification > 1.15, dayCount == 7 { switchTo(3) }
                    }
            )
        }
        .onAppear { scrolledID = firstVisible }
        .onChange(of: scrolledID) { _, new in
            if let new, new != firstVisible { firstVisible = new }
        }
        .onChange(of: firstVisible) { _, new in
            if scrolledID != new {
                withAnimation(.smooth) { scrolledID = new }
            }
        }
    }

    /// Subtle live feedback while pinching, clamped so it never looks broken.
    private var pinchPreviewScale: CGFloat {
        min(1.06, max(0.94, 1 + (pinch - 1) * 0.15))
    }

    private func switchTo(_ count: Int) {
        // Keep the day the user was looking at in view.
        let focus = dayCount == 3 ? firstVisible.adding(days: 1) : firstVisible.adding(days: 3)
        withAnimation(.smooth(duration: 0.35)) {
            dayCount = count
            firstVisible = count == 7 ? focus.mondayOfWeek : focus.adding(days: -1)
        }
    }

    private func boundaries(range: TimeRange) -> [TimeOfDay] {
        timetable.grid.boundaries.filter { $0 >= range.start && $0 <= range.end }
    }
}

private struct PagingBehavior: ViewModifier {
    let byWeek: Bool
    func body(content: Content) -> some View {
        if byWeek {
            content.scrollTargetBehavior(.paging)
        } else {
            content.scrollTargetBehavior(.viewAligned)
        }
    }
}

/// Left time labels; close labels are placed above/below their line so they don't collide.
struct TimeAxis: View {
    let layout: TimelineLayout
    let boundaries: [TimeOfDay]
    private let labelHeight: Double = 13

    var body: some View {
        let labels = layout.axisLabels(for: boundaries, labelHeight: labelHeight)
        ZStack(alignment: .topTrailing) {
            ForEach(labels, id: \.time) { label in
                Text(label.time.description)
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(height: labelHeight)
                    .position(x: 20, y: label.centerY(labelHeight: labelHeight))
            }
        }
    }
}

struct DayColumn: View {
    let day: LocalDay
    let timetable: Timetable
    let lessons: [ResolvedLesson]
    /// Lessons with open homework.
    var homework: Set<UUID> = []
    let layout: TimelineLayout
    let lines: [TimeOfDay]
    let headerHeight: CGFloat
    let compact: Bool
    var onTap: (ResolvedLesson) -> Void

    @Environment(ScheduleModel.self) private var schedule
    @Environment(AppModel.self) private var app
    @State private var isTargeted = false

    private var isToday: Bool { day == LocalDay.today() }
    private var isStudyDay: Bool { timetable.isStudyDay(day) }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: headerHeight)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    for t in lines {
                        let y = layout.y(t)
                        var p = Path()
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(p, with: .color(.secondary.opacity(0.18)), lineWidth: 0.5)
                    }
                    var v = Path()
                    v.move(to: CGPoint(x: 0, y: 0))
                    v.addLine(to: CGPoint(x: 0, y: size.height))
                    ctx.stroke(v, with: .color(.secondary.opacity(0.12)), lineWidth: 0.5)
                }
                if !isStudyDay {
                    Rectangle().fill(.fill.quinary)
                }
                ForEach(lessons) { lesson in
                    let f = layout.frame(lesson.time)
                    LessonCard(lesson: lesson, compact: compact, attendance: schedule.marks[lesson.id],
                               hasHomework: homework.contains(lesson.id))
                        .frame(height: max(18, f.height - 2))
                        .padding(.horizontal, 2)
                        .offset(y: f.y + 1)
                        .onTapGesture { onTap(lesson) }
                        .draggable(lesson.id.uuidString) {
                            LessonCard(lesson: lesson, compact: true, attendance: nil)
                                .frame(width: 90, height: 50)
                        }
                }
                if isToday {
                    NowLine(layout: layout)
                }
            }
            .background(isTargeted ? Color.accentColor.opacity(0.08) : .clear)
            .dropDestination(for: String.self) { items, location in
                guard let idString = items.first, let id = UUID(uuidString: idString),
                      let lesson = schedule.lesson(id: id, around: day),
                      let slot = nearestSlot(atY: location.y) else { return false }
                schedule.move(lesson, to: day, slotID: slot.id)
                return true
            } isTargeted: { isTargeted = $0 }
        }
    }

    private var header: some View {
        VStack(spacing: 1) {
            HStack(spacing: 2) {
                Text(day.weekday.shortRu)
                    .foregroundStyle(isToday ? Color.accentColor : .secondary)
                if let w = weather {
                    Image(systemName: w.code.symbol())
                        .symbolRenderingMode(.multicolor)
                    if !compact {
                        Text(WeatherFormat.temperature(w.temperatureMax)).foregroundStyle(.secondary)
                    }
                }
            }
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Text("\(day.day)")
                .font(compact ? .footnote.weight(.semibold) : .callout.weight(.semibold))
                .foregroundStyle(isToday ? Color.white : Color.primary)
                .frame(width: 26, height: 22)
                .background(isToday ? Color.accentColor : .clear, in: Capsule())
        }
        .frame(maxWidth: .infinity)
    }

    /// Daily forecast for this column's day, when the weather module is on and the forecast reaches it.
    private var weather: DailyWeather? {
        guard app.modules.isEnabled(.weather) else { return nil }
        return WeatherModel.shared.forecast?.daily.first { $0.day == day }
    }

    private func nearestSlot(atY y: CGFloat) -> BellSlot? {
        let t = layout.time(atY: Double(y))
        return timetable.grid.slots.first { $0.range.contains(t) }
            ?? timetable.grid.slots.min { abs($0.start.minutes - t.minutes) < abs($1.start.minutes - t.minutes) }
    }
}

struct NowLine: View {
    let layout: TimelineLayout

    var body: some View {
        TimelineView(.everyMinute) { context in
            let c = Calendar.current.dateComponents([.hour, .minute], from: context.date)
            let now = TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
            if layout.range.contains(now) {
                Rectangle()
                    .fill(Color.red)
                    .frame(height: 1.5)
                    .overlay(alignment: .leading) {
                        Circle().fill(Color.red).frame(width: 6, height: 6).offset(x: -3)
                    }
                    .offset(y: layout.y(now))
                    .allowsHitTesting(false)
            }
        }
    }
}

struct LessonCard: View {
    let lesson: ResolvedLesson
    let compact: Bool
    let attendance: AttendanceStatus?
    var hasHomework = false

    private var color: Color { Color(hex: lesson.subject.colorHex) }
    private var cancelled: Bool { lesson.occurrence.status == .cancelled }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(cancelled ? Color.gray : color).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 2) {
                    if lesson.occurrence.isMoved {
                        Image(systemName: "arrow.turn.down.right").font(.system(size: 8, weight: .bold))
                    }
                    if let attendance {
                        Image(systemName: attendance.symbol).font(.system(size: 8))
                    }
                    if let n = lesson.occurrence.note, !n.isEmpty {
                        Image(systemName: "note.text").font(.system(size: 8)).foregroundStyle(.secondary)
                            .accessibilityLabel("Заметка: \(n)")
                    }
                    if hasHomework {
                        Image(systemName: "book.closed.fill").font(.system(size: 8)).foregroundStyle(.orange)
                            .accessibilityLabel("Есть домашка")
                    }
                }
                Text(compact ? lesson.subject.displayShort : lesson.subject.name)
                    .font(.system(size: compact ? 10 : 12, weight: .semibold))
                    // Shrink instead of breaking words in narrow week columns.
                    .lineLimit(compact ? 2 : 2)
                    .minimumScaleFactor(compact ? 0.6 : 0.85)
                    .allowsTightening(true)
                    .strikethrough(cancelled)
                if !compact, let room = lesson.occurrence.room {
                    Text(room).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                }
                if !compact, let kind = lesson.occurrence.kind {
                    Text(kind.titleRu).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, compact ? 3 : 5)
            .padding(.vertical, 3)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background((cancelled ? Color.gray : color).opacity(cancelled ? 0.10 : 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .opacity(cancelled ? 0.6 : 1)
        .contentShape(Rectangle())
    }
}
