import SwiftUI
import OmniaDomain

struct ScheduleScreen: View {
    @Environment(ScheduleModel.self) private var schedule
    @AppStorage("schedule.dayCount") private var dayCount = 3
    @State private var firstVisible = LocalDay.today().adding(days: -1)
    @State private var selected: ResolvedLesson?
    @State private var sheet: Sheet?
    @State private var poster: SharedImage?

    enum Sheet: String, Identifiable {
        case addLesson, importJSON, timetables, stats, bells, subjects, semester
        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if let tt = schedule.active {
                VStack(spacing: 0) {
                    weekBar(tt)
                    TimetableView(timetable: tt, dayCount: $dayCount, firstVisible: $firstVisible) { selected = $0 }
                }
            } else {
                emptyState
            }
        }
        .navigationTitle(schedule.active?.name ?? "Расписание")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $selected) { lesson in
            LessonDetailSheet(lessonID: lesson.id, day: lesson.day)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .addLesson: AddLessonSheet(initialDay: firstVisible.adding(days: dayCount == 3 ? 1 : 0))
            case .importJSON: ImportSheet()
            case .timetables: TimetablesSheet()
            case .stats: AttendanceStatsView()
            case .bells: BellGridEditor()
            case .subjects: SubjectsAndRulesView()
            case .semester: SemesterEditor()
            }
        }
        .sheet(item: $poster) { p in
            ActivityView(items: [p.image])
                .presentationDetents([.medium, .large])
        }
        .onAppear { schedule.reload() }
    }

    /// The visible week (Monday to Sunday) as a picture.
    private func shareWeek() {
        guard let tt = schedule.active else { return }
        let focus = dayCount == 3 ? firstVisible.adding(days: 1) : firstVisible
        let monday = focus.mondayOfWeek
        let lessons = schedule.lessons(from: monday, through: monday.adding(days: 6))
        if let image = WeekPoster.image(title: tt.name, monday: monday, lessons: lessons) {
            poster = SharedImage(image: image)
        }
    }

    private func weekBar(_ tt: Timetable) -> some View {
        let focus = dayCount == 3 ? firstVisible.adding(days: 1) : firstVisible
        return HStack {
            Text(monthTitle(focus)).font(.subheadline.weight(.semibold))
            if let ab = tt.cycleTitle(of: focus) {
                Text("Неделя \(ab)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.fill.tertiary, in: Capsule())
            }
            if tt.mode.semester != nil {
                Text("\(tt.weekNumber(of: focus))-я неделя").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Дни", selection: Binding(get: { dayCount }, set: { new in
                let focusDay = dayCount == 3 ? firstVisible.adding(days: 1) : firstVisible.adding(days: 3)
                withAnimation(.smooth) {
                    dayCount = new
                    firstVisible = new == 7 ? focusDay.mondayOfWeek : focusDay.adding(days: -1)
                }
            })) {
                Text("3").tag(3)
                Text("7").tag(7)
            }
            .pickerStyle(.segmented)
            .frame(width: 90)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private func monthTitle(_ d: LocalDay) -> String {
        let months = ["Январь", "Февраль", "Март", "Апрель", "Май", "Июнь", "Июль", "Август", "Сентябрь", "Октябрь", "Ноябрь", "Декабрь"]
        return months[d.month - 1]
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Сегодня") {
                let today = LocalDay.today()
                withAnimation(.smooth) {
                    firstVisible = dayCount == 7 ? today.mondayOfWeek : today.adding(days: -1)
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button("Добавить пару", systemImage: "plus") { sheet = .addLesson }
                    .disabled(schedule.active == nil)
                Button("Предметы и пары", systemImage: "list.bullet") { sheet = .subjects }
                    .disabled(schedule.active == nil)
                Button("Звонки", systemImage: "bell") { sheet = .bells }
                    .disabled(schedule.active == nil)
                Button("Даты семестра и выходные", systemImage: "calendar") { sheet = .semester }
                    .disabled(schedule.active == nil)
                Button("Посещаемость", systemImage: "chart.bar") { sheet = .stats }
                    .disabled(schedule.active == nil)
                Button("Поделиться неделей картинкой", systemImage: "photo") { shareWeek() }
                    .disabled(schedule.active == nil)
                Divider()
                Button("Расписания", systemImage: "rectangle.stack") { sheet = .timetables }
                Button("Импорт из ИИ / JSON", systemImage: "square.and.arrow.down") { sheet = .importJSON }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Нет расписания", systemImage: "calendar.badge.plus")
        } description: {
            Text("Создай пустое, вставь JSON из чат-бота или посмотри пример.")
        } actions: {
            Button("Создать") { schedule.createEmpty(name: "Моё расписание", cycleLength: 1) }
                .buttonStyle(.borderedProminent)
            Button("Импорт из ИИ") { sheet = .importJSON }
            Button("Показать пример") { schedule.createSample() }
        }
    }
}

