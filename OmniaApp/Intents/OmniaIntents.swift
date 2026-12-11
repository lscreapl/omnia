import AppIntents
import SwiftData
import OmniaDomain
import OmniaData

// Siri and Shortcuts: add a task or a note by voice, ask what's next.

struct AddTaskIntent: AppIntent {
    static var title: LocalizedStringResource { "Добавить задачу" }
    static var description: IntentDescription {
        IntentDescription("Добавляет задачу в Omnia. Понимает сроки и предметы: «решить №5 по физике к пятнице».")
    }

    @Parameter(title: "Задача", requestValueDialog: IntentDialog("Что добавить?"))
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Добавить задачу \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let schedule = AppEnvironment.model.schedule
        let plan = TaskCreation.plan(text, schedule: schedule)
        TaskCreation.create(plan, schedule: schedule, context: AppEnvironment.container.mainContext)
        let extra = plan.summary.map { " (\($0))" } ?? ""
        return .result(dialog: IntentDialog(stringLiteral: "Добавил: \(plan.title)\(extra)"))
    }
}

struct AddNoteIntent: AppIntent {
    static var title: LocalizedStringResource { "Записать во «Входящие»" }
    static var description: IntentDescription { IntentDescription("Быстрая заметка во «Входящие» Omnia.") }

    @Parameter(title: "Заметка", requestValueDialog: IntentDialog("Что записать?"))
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Записать \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppEnvironment.container.mainContext
        context.insert(InboxRecord(text: text, source: "voice"))
        try? context.save()
        return .result(dialog: IntentDialog(stringLiteral: "Записал во «Входящие»."))
    }
}

struct NextLessonIntent: AppIntent {
    static var title: LocalizedStringResource { "Следующая пара" }
    static var description: IntentDescription { IntentDescription("Какая пара следующая, когда и где, и есть ли к ней домашка.") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppEnvironment.container.mainContext
        let schedule = AppEnvironment.model.schedule
        schedule.reload()
        let now = Date()
        let today = LocalDay(date: now)
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        let digest = TodayDigest.make(
            today: today, now: TimeOfDay(date: now),
            lessonsAhead: schedule.lessons(from: today, through: today.adding(days: 14)),
            openTasks: open.map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) })
        guard let l = digest.nextLesson else {
            return .result(dialog: IntentDialog(stringLiteral: "В ближайшие две недели пар нет."))
        }
        let when: String
        switch LocalDay.days(from: today, to: l.day) {
        case 0: when = l.time.contains(TimeOfDay(date: now)) ? "Сейчас идёт" : "Сегодня в \(l.time.start)"
        case 1: when = "Завтра в \(l.time.start)"
        default: when = "\(l.day.weekday.fullRu), \(l.day.day).\(String(format: "%02d", l.day.month)), в \(l.time.start)"
        }
        var text = "\(when) — \(l.subject.name)"
        if let room = l.occurrence.room, !room.isEmpty { text += ", аудитория \(room)" }
        text += "."
        if !digest.homeworkForNext.isEmpty {
            text += " Домашка: " + digest.homeworkForNext.map(\.task.title).joined(separator: "; ") + "."
        }
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct DeadlinesIntent: AppIntent {
    static var title: LocalizedStringResource { "Что сдавать" }
    static var description: IntentDescription {
        IntentDescription("Просроченные задачи, задачи на сегодня и завтра и ближайший экзамен.")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppEnvironment.container.mainContext
        let schedule = AppEnvironment.model.schedule
        schedule.reload()
        let now = Date()
        let today = LocalDay(date: now)
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        let digest = TodayDigest.make(
            today: today, now: TimeOfDay(date: now),
            lessonsAhead: schedule.lessons(from: today, through: today.adding(days: 14)),
            openTasks: open.map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) })
        let exams = UpcomingExams.find(open.map { (id: $0.id, title: $0.title, due: $0.due) }, today: today)
        return .result(dialog: IntentDialog(stringLiteral: digest.spokenDeadlines(exams: exams)))
    }
}

struct OmniaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddTaskIntent(), phrases: [
            "Добавь задачу в \(.applicationName)",
            "Новая задача в \(.applicationName)",
        ], shortTitle: "Добавить задачу", systemImageName: "checklist")
        AppShortcut(intent: AddNoteIntent(), phrases: [
            "Запиши в \(.applicationName)",
            "Заметка в \(.applicationName)",
        ], shortTitle: "Во «Входящие»", systemImageName: "tray.and.arrow.down")
        AppShortcut(intent: NextLessonIntent(), phrases: [
            "Какая следующая пара в \(.applicationName)",
            "Следующая пара в \(.applicationName)",
        ], shortTitle: "Следующая пара", systemImageName: "calendar.day.timeline.left")
        AppShortcut(intent: DeadlinesIntent(), phrases: [
            "Что сдавать в \(.applicationName)",
            "Что горит в \(.applicationName)",
        ], shortTitle: "Что сдавать", systemImageName: "exclamationmark.circle")
    }
}
