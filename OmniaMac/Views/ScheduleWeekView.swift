import SwiftUI
import OmniaDomain

/// A week of lessons: seven columns, Monday to Sunday, with week navigation.
struct ScheduleWeekView: View {
    let archive: OmniaArchive
    @State private var monday = LocalDay.today().mondayOfWeek
    @State private var timetableID: UUID?
    @State private var selected: ResolvedLesson?

    private var timetable: Timetable? {
        if let timetableID, let tt = archive.timetables.first(where: { $0.id == timetableID }) { return tt }
        return archive.activeTimetable
    }

    private var days: [LocalDay] { (0..<7).map { monday.adding(days: $0) } }

    var body: some View {
        Group {
            if let tt = timetable {
                let lessons = archive.lessons(of: tt, from: monday, through: monday.adding(days: 6))
                let shownDays = days.filter { d in d.weekday.rawValue <= 5 || lessons.contains { $0.day == d } }
                HStack(alignment: .top, spacing: 10) {
                    ForEach(shownDays, id: \.self) { day in
                        DayColumn(day: day, lessons: lessons.filter { $0.day == day }, archive: archive, selected: $selected)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ContentUnavailableView("Нет расписания", systemImage: "calendar",
                                       description: Text("Создай расписание на телефоне и отправь архив."))
            }
        }
        .navigationTitle(timetable?.name ?? "Расписание")
        .navigationSubtitle(weekTitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button("Прошлая неделя", systemImage: "chevron.left") { monday = monday.adding(days: -7) }
                    .keyboardShortcut(.leftArrow, modifiers: .command)
                Button("Сегодня") { monday = LocalDay.today().mondayOfWeek }
                    .keyboardShortcut("t")
                Button("Следующая неделя", systemImage: "chevron.right") { monday = monday.adding(days: 7) }
                    .keyboardShortcut(.rightArrow, modifiers: .command)
            }
            if archive.timetables.count > 1 {
                ToolbarItem {
                    Picker("Расписание", selection: Binding(get: { timetable?.id }, set: { timetableID = $0 })) {
                        ForEach(archive.timetables) { Text($0.name).tag(Optional($0.id)) }
                    }
                }
            }
        }
        .sheet(item: $selected) { LessonDetailView(lesson: $0, archive: archive) }
    }

    private var weekTitle: String {
        let end = monday.adding(days: 6)
        return "\(Self.short(monday)) – \(Self.short(end))"
    }

    static func short(_ day: LocalDay) -> String {
        guard let date = day.date() else { return day.iso }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}

private struct DayColumn: View {
    let day: LocalDay
    let lessons: [ResolvedLesson]
    let archive: OmniaArchive
    @Binding var selected: ResolvedLesson?

    var body: some View {
        let isToday = day == LocalDay.today()
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(day.weekday.shortRu).font(.headline)
                Text(ScheduleWeekView.short(day)).foregroundStyle(.secondary)
            }
            .foregroundStyle(isToday ? Color.accentColor : .primary)
            .padding(.bottom, 2)
            if lessons.isEmpty {
                Text("Нет пар").font(.callout).foregroundStyle(.tertiary)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(lessons) { lesson in
                        LessonCard(lesson: lesson, mark: archive.attendanceStatus(of: lesson.id),
                                   homework: archive.tasks(for: lesson.id).filter { !$0.isDone }.count)
                            .onTapGesture { selected = lesson }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isToday ? Color.accentColor.opacity(0.06) : Color.secondary.opacity(0.04), in: .rect(cornerRadius: 12))
    }
}

private struct LessonCard: View {
    let lesson: ResolvedLesson
    let mark: AttendanceStatus?
    let homework: Int

    var body: some View {
        let cancelled = lesson.occurrence.status == .cancelled
        let color = Color(hex: lesson.subject.colorHex)
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(lesson.time.description).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Text(lesson.subject.name).font(.callout.weight(.medium)).strikethrough(cancelled).lineLimit(2)
                HStack(spacing: 6) {
                    if let room = lesson.occurrence.room ?? lesson.subject.defaultRoom { Text(room) }
                    if let kind = lesson.occurrence.kind { Text(kind.titleRu) }
                }
                .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    if cancelled { Text("Отменена").foregroundStyle(.red) }
                    if lesson.occurrence.isMoved { Image(systemName: "arrow.uturn.right").help("Перенесена") }
                    if homework > 0 { Label("\(homework)", systemImage: "book").help("Домашние задания") }
                    if let mark { Image(systemName: mark.symbol).help(mark.titleRu) }
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(color.opacity(cancelled ? 0.05 : 0.12), in: .rect(cornerRadius: 8))
        .opacity(cancelled ? 0.6 : 1)
        .contentShape(.rect)
    }
}

struct LessonDetailView: View {
    let lesson: ResolvedLesson
    let archive: OmniaArchive
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let o = lesson.occurrence
        Form {
            Section {
                LabeledContent("Когда", value: "\(lesson.day.weekday.fullRu), \(ScheduleWeekView.short(lesson.day)), \(lesson.time)")
                LabeledContent("Пара", value: "\(lesson.slot.number) · \(o.part.titleRu)")
                if let room = o.room ?? lesson.subject.defaultRoom { LabeledContent("Аудитория", value: room) }
                if let kind = o.kind { LabeledContent("Тип", value: kind.titleRu) }
                if let teacher = lesson.subject.teacher { LabeledContent("Преподаватель", value: teacher) }
                if o.status == .cancelled { LabeledContent("Статус", value: "Отменена") }
                if o.isMoved, let d = o.originalDay.date() {
                    LabeledContent("Перенесена с", value: d.formatted(.dateTime.weekday(.wide).day().month()))
                }
                if let mark = archive.attendanceStatus(of: o.id) { LabeledContent("Посещение", value: mark.titleRu) }
            }
            if let note = o.note, !note.isEmpty {
                Section("Заметка") { Text(note).textSelection(.enabled) }
            }
            let tasks = archive.tasks(for: o.id)
            if !tasks.isEmpty {
                Section("Домашнее задание") {
                    ForEach(tasks) { TaskRow(task: $0, subject: nil) }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(lesson.subject.name)
        .frame(minWidth: 420, minHeight: 320)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
        }
    }
}
