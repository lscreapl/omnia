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

struct StartFocusIntent: AppIntent {
    static var title: LocalizedStringResource { "Начать фокус" }
    static var description: IntentDescription {
        IntentDescription("Запускает фокус-таймер. Без названия берёт домашку к следующей паре.")
    }

    @Parameter(title: "Минут", default: 25, inclusiveRange: (5, 180))
    var minutes: Int

    @Parameter(title: "Над чем")
    var title: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Фокус \(\.$minutes) мин") { \.$title }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let schedule = AppEnvironment.model.schedule
        schedule.reload()
        let now = Date()
        let today = LocalDay(date: now)
        let context = AppEnvironment.container.mainContext
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        let digest = TodayDigest.make(
            today: today, now: TimeOfDay(date: now),
            lessonsAhead: schedule.lessons(from: today, through: today.adding(days: 14)),
            openTasks: open.map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) })
        let homework = digest.homeworkForNext.first?.task
        let name = title?.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? homework?.title ?? "Учёба"
        FocusModel.shared.start(title: name, minutes: minutes,
                                subjectID: title == nil ? digest.nextLesson?.subject.id : nil,
                                taskID: title == nil ? homework?.id : nil, now: now)
        return .result(dialog: IntentDialog(stringLiteral: "Фокус \(FocusStats.format(minutes: minutes)): \(name)."))
    }
}

struct StopFocusIntent: AppIntent {
    static var title: LocalizedStringResource { "Остановить фокус" }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let focus = FocusModel.shared
        guard focus.active != nil else { return .result(dialog: "Фокус не запущен.") }
        focus.stop()
        return .result(dialog: IntentDialog(stringLiteral: "Остановил. За неделю в фокусе: \(FocusStats.format(minutes: focus.totalThisWeek()))."))
    }
}

struct AddGradeIntent: AppIntent {
    static var title: LocalizedStringResource { "Записать оценку" }
    static var description: IntentDescription {
        IntentDescription("«Пятёрка по физике», «четвёрка за контрольную». Без предмета — к паре, которая идёт или только что закончилась.")
    }

    @Parameter(title: "Оценка", requestValueDialog: IntentDialog("Что поставили?"))
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Записать оценку \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let schedule = AppEnvironment.model.schedule
        schedule.reload()
        let now = Date()
        let today = LocalDay(date: now)
        guard let cmd = GradeCommand.parse(text, subjects: schedule.active?.subjects ?? [],
                                           todayLessons: schedule.lessons(from: today, through: today),
                                           today: today, now: TimeOfDay(date: now)) else {
            return .result(dialog: "Не расслышал оценку. Скажи, например: «пятёрка по физике».")
        }
        guard let sid = cmd.subjectID, let subject = schedule.active?.subject(id: sid) else {
            return .result(dialog: IntentDialog(stringLiteral: "По какому предмету? Скажи, например: «\(cmd.value) по физике»."))
        }
        let store = GradeStore.shared
        if let lid = cmd.lessonID, let old = store.grade(lessonID: lid) { store.remove(id: old.id) }
        store.add(Grade(subjectID: sid, value: cmd.value, weight: cmd.weight, day: cmd.day, lessonID: cmd.lessonID))
        let summary = store.summary(subjectID: sid)
        var reply = "Записал \(cmd.value)\(cmd.weight > 1 ? " (×2)" : "") по предмету «\(subject.displayShort)»."
        if let avg = summary.averageText, let r = summary.rounded { reply += " Средний \(avg), выходит «\(r)»." }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct SubjectBriefIntent: AppIntent {
    static var title: LocalizedStringResource { "Что по предмету" }
    static var description: IntentDescription {
        IntentDescription("Следующая пара, что задано, средний балл и посещаемость по одному предмету.")
    }

    @Parameter(title: "Предмет", requestValueDialog: IntentDialog("По какому предмету?"))
    var text: String

    static var parameterSummary: some ParameterSummary {
        Summary("Что по предмету \(\.$text)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = AppEnvironment.container.mainContext
        let schedule = AppEnvironment.model.schedule
        schedule.reload()
        guard let subject = QuickTaskParser.match(subject: text, in: schedule.active?.subjects ?? []) else {
            return .result(dialog: IntentDialog(stringLiteral: "Не нашёл такой предмет в расписании."))
        }
        let now = Date()
        let today = LocalDay(date: now), time = TimeOfDay(date: now)
        let sid = subject.id
        let next = schedule.lessons(from: today, through: today.adding(days: 14))
            .first { $0.subject.id == sid && $0.occurrence.status == .scheduled && ($0.day > today || $0.time.end > time) }
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone && $0.subjectID == sid }))) ?? []
        let text = SubjectBrief.spoken(
            subject: subject, today: today, now: time, nextLesson: next,
            openTasks: open.map { (title: $0.title, due: $0.due) },
            grades: GradeStore.shared.summary(subjectID: sid),
            attendance: schedule.attendanceStats(through: today).first { $0.subjectID == sid })
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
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
        AppShortcut(intent: StartFocusIntent(), phrases: [
            "Начни фокус в \(.applicationName)",
            "Фокус в \(.applicationName)",
        ], shortTitle: "Начать фокус", systemImageName: "timer")
        AppShortcut(intent: StopFocusIntent(), phrases: [
            "Останови фокус в \(.applicationName)",
        ], shortTitle: "Остановить фокус", systemImageName: "stop.circle")
        AppShortcut(intent: SubjectBriefIntent(), phrases: [
            "Что по предмету в \(.applicationName)",
            "Как дела по предмету в \(.applicationName)",
        ], shortTitle: "Что по предмету", systemImageName: "book.closed")
        AppShortcut(intent: AddGradeIntent(), phrases: [
            "Запиши оценку в \(.applicationName)",
            "Оценка в \(.applicationName)",
        ], shortTitle: "Записать оценку", systemImageName: "graduationcap")
    }
}
