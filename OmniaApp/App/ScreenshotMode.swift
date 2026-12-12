import SwiftUI
import SwiftData
import WidgetKit
import OmniaDomain
import OmniaData

/// `-screenshot <screen>` launch argument: in-memory store with demo data, opens one screen.
/// Used by `.github/workflows/screenshots.yml`; never active in normal launches.
enum ScreenshotMode {
    enum Screen: String {
        case home, schedule, schedule7, lesson, tasks, inbox, voice, weather, settings, widgets
    }

    static let screen: Screen? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-screenshot"), i + 1 < args.count else { return nil }
        return Screen(rawValue: args[i + 1])
    }()

    static var isActive: Bool { screen != nil }

    /// Runs before models are created.
    static func prepareDefaults() {
        guard let screen else { return }
        let d = UserDefaults.standard
        d.removeObject(forKey: ModuleSettings.defaultsKey)
        d.set(screen == .schedule7 ? 7 : 3, forKey: "schedule.dayCount")
        let weather = WeatherSettings(notificationsEnabled: false,
                                      place: SavedPlace(name: "Москва", detail: "Россия", latitude: 55.7558, longitude: 37.6173))
        if let data = try? JSONEncoder().encode(weather) {
            d.set(data, forKey: WeatherSettings.defaultsKey)
        }
    }

    static func seed(context: ModelContext, schedule: ScheduleModel) {
        guard isActive else { return }
        schedule.createSample()
        let today = LocalDay.today()
        let upcoming = schedule.lessons(from: today, through: today.adding(days: 6))
        if let chinese = upcoming.first(where: { $0.subject.name.hasPrefix("Китай") }) {
            schedule.pin(chinese)
            context.insert(TaskRecord(title: "Выучить 20 иероглифов, урок 7", dueDay: chinese.day, occurrenceID: chinese.id, subjectID: chinese.subject.id))
        }
        if let math = upcoming.first(where: { $0.subject.name.hasPrefix("Матем") }) {
            schedule.pin(math)
            context.insert(TaskRecord(title: "Решить №214–220", dueDay: math.day, occurrenceID: math.id, subjectID: math.subject.id))
        }
        // A moved lesson and some attendance so the timetable shows those states.
        let past = schedule.lessons(from: today.adding(days: -7), through: today.adding(days: -1))
        for (i, l) in past.enumerated() { schedule.mark(l, i % 5 == 3 ? .absent : .present) }
        if FlashcardStore.shared.cards.isEmpty, let chinese = schedule.active?.subjects.first(where: { $0.name.hasPrefix("Китай") }) {
            FlashcardStore.shared.add(Flashcards.parse("你好 — привет\n谢谢 — спасибо\n学生 — студент\n老师 — учитель"),
                                      subjectID: chinese.id)
        }
        if GradeStore.shared.grades.isEmpty {
            for (i, l) in past.prefix(6).enumerated() { GradeStore.shared.toggle(value: [5, 4, 5, 3, 4, 5][i], lesson: l) }
        }
        if let physics = upcoming.first(where: { $0.subject.name == "Физика" && $0.day > today }),
           let slot = schedule.active?.grid.slot(number: 5) {
            schedule.move(physics, to: physics.day.adding(days: 1), slotID: slot.id)
        }
        context.insert(TaskRecord(title: "Продлить пропуск в библиотеку"))
        context.insert(TaskRecord(title: "Записаться на консультацию", dueDay: today.adding(days: 3)))
        context.insert(TaskRecord(title: "Сдать реферат по истории", dueDay: today.adding(days: -1)))
        context.insert(TaskRecord(title: "Оплатить общежитие", dueDay: today))
        context.insert(TaskRecord(title: "Зачёт по математике", dueDay: today.adding(days: 9)))
        let prep = ExamPrepPlanner.plan(examTitle: "Зачёт по математике", examDay: today.adding(days: 9),
                                        today: today.adding(days: -3), sessions: 3)
        for (i, s) in prep.enumerated() {
            let t = TaskRecord(title: s.title, dueDay: s.day)
            if i == 0 { t.isDone = true; t.completedAt = Date() }
            context.insert(t)
        }
        context.insert(InboxRecord(text: "Идея: виджет с обратным отсчётом до сессии"))
        context.insert(InboxRecord(text: "Купить тетрадь в клетку и маркеры"))
        context.insert(InboxRecord(text: "Спросить у старосты про перенос лабы", source: "voice"))
        let rec = RecordingRecord(id: UUID(), title: "Лекция по истории", fileName: "demo.m4a", folder: "Лекции", duration: 4_980)
        rec.transcript = "Сегодня мы разбираем реформы середины девятнадцатого века…"
        rec.summary = "Реформы 1860-х: крестьянская, земская, судебная.\n\nЗадачи:\n- Конспект главы 4 к семинару в пятницу\n- Прочитать статью о судебной реформе"
        rec.state = .done
        context.insert(rec)
        let dream = RecordingRecord(id: UUID(), title: "Сон", fileName: "demo2.m4a", folder: "Сны", duration: 74)
        dream.transcript = "Мне снилось, что я опаздываю на пару по китайскому…"
        dream.state = .done
        context.insert(dream)
        try? context.save()
        schedule.reload()
    }
}

/// Root used in screenshot mode: opens the requested screen directly.
struct ScreenshotRootView: View {
    let screen: ScreenshotMode.Screen
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        NavigationStack {
            switch screen {
            case .home: HomeView().navigationDestination(for: AppModule.self) { ModuleView(module: $0) }
            case .schedule, .schedule7: ScheduleScreen()
            case .lesson: LessonDemo()
            case .tasks: TasksView()
            case .inbox: InboxView()
            case .voice: VoiceView()
            case .weather: WeatherView()
            case .settings: SettingsView()
            case .widgets: WidgetGallery()
            }
        }
    }
}

private struct LessonDemo: View {
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        let today = LocalDay.today()
        if let lesson = schedule.lessons(from: today, through: today.adding(days: 7)).first(where: { $0.subject.name.hasPrefix("Китай") }) {
            LessonDetailSheet(lessonID: lesson.id, day: lesson.day)
        } else {
            Text("Нет пар")
        }
    }
}

/// The real widget view in its three home-screen sizes.
struct WidgetGallery: View {
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        let snap = schedule.widgetSnapshot()
        let entry = LessonsEntry(date: Date(), snapshot: snap)
        ScrollView {
            VStack(spacing: 22) {
                HStack(spacing: 22) {
                    tile(entry, .systemSmall).frame(width: 170, height: 170)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("10:40").font(.system(size: 13, weight: .semibold))
                        tile(entry, .accessoryRectangular)
                            .frame(width: 160, height: 72)
                    }
                }
                tile(entry, .systemMedium).frame(width: 362, height: 170)
                tile(entry, .systemLarge).frame(width: 362, height: 382)
            }
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity)
        }
        .background(
            LinearGradient(colors: [Color(hex: "#3E63DD"), Color(hex: "#8E4EC6")], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        )
        .navigationTitle("Виджеты")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func tile(_ entry: LessonsEntry, _ family: WidgetFamily) -> some View {
        let isAccessory = family == .accessoryRectangular
        NextLessonsView(entry: entry, familyOverride: family)
            .padding(isAccessory ? 8 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(isAccessory ? Color.white : Color.primary)
            .background(isAccessory ? AnyShapeStyle(.white.opacity(0.18)) : AnyShapeStyle(.background),
                        in: RoundedRectangle(cornerRadius: isAccessory ? 14 : 24, style: .continuous))
    }
}
