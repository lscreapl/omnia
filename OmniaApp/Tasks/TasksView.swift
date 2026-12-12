import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// Homework and to-dos. Homework is linked to a concrete lesson and survives its moves.
struct TasksView: View {
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Query(filter: #Predicate<TaskRecord> { !$0.isDone }, sort: \TaskRecord.createdAt) private var open: [TaskRecord]
    @Query(filter: #Predicate<TaskRecord> { $0.isDone }, sort: \TaskRecord.completedAt, order: .reverse) private var done: [TaskRecord]
    @State private var newTitle = ""
    @State private var showDone = false
    /// When set, a new task becomes homework for the next lesson of this subject.
    @State private var linkSubjectID: UUID?
    @State private var showPlan = false

    var body: some View {
        List {
            Section {
                HStack {
                    TextField(linkSubjectID == nil ? "Новая задача" : "Домашка к следующей паре", text: $newTitle).onSubmit(add)
                    if let subjects = schedule.active?.subjects, !subjects.isEmpty {
                        Menu {
                            Picker("Предмет", selection: $linkSubjectID) {
                                Text("Без предмета").tag(UUID?.none)
                                ForEach(subjects) { s in
                                    Text(s.name).tag(Optional(s.id))
                                }
                            }
                        } label: {
                            Image(systemName: linkSubjectID == nil ? "book.closed" : "book.closed.fill")
                        }
                        .accessibilityLabel("Привязать к паре")
                    }
                    Button("Добавить", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                let typed = newTitle.trimmingCharacters(in: .whitespaces)
                if !typed.isEmpty, let summary = TaskCreation.plan(typed, schedule: schedule, forcedSubjectID: linkSubjectID).summary {
                    Label(summary, systemImage: "calendar.badge.clock")
                } else if typed.isEmpty {
                    Text("Можно писать как говоришь: «решить №5 по физике», «эссе к пятнице».")
                }
            }
            if open.isEmpty {
                Section { Text("Всё сделано").foregroundStyle(.secondary) }
            }
            let today = LocalDay.today()
            let lessonDays = linkedLessonDays(today: today)
            ForEach(TaskGroup.group(open, today: today) { t in t.occurrenceID.flatMap { lessonDays[$0] } ?? t.due }, id: \.0) { group, items in
                Section {
                    ForEach(items) { TaskRow(task: $0) }
                        .onDelete { $0.map { items[$0] }.forEach(context.delete); try? context.save(); schedule.refreshWidgets() }
                } header: {
                    Text(group.titleRu).foregroundStyle(group == .overdue ? Color.red : Color.secondary)
                }
            }
            if !done.isEmpty {
                Section(isExpanded: $showDone) {
                    ForEach(done.prefix(50)) { TaskRow(task: $0) }
                } header: {
                    Text("Выполненные (\(done.count))")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Задачи")
        .toolbar {
            if !plannable.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Распланировать неделю", systemImage: "calendar.badge.plus") { showPlan = true }
                }
            }
        }
        .sheet(isPresented: $showPlan) { PlanWeekSheet(tasks: plannable) }
    }

    /// Open tasks with neither a date nor a lesson.
    private var undated: [TaskRecord] { open.filter { $0.due == nil && $0.occurrenceID == nil } }

    /// What "Распланировать неделю" spreads out: undated tasks and own-dated ones that are overdue
    /// (homework linked to a lesson keeps following its lesson).
    private var plannable: [TaskRecord] {
        let today = LocalDay.today()
        return open.filter { $0.occurrenceID == nil && ($0.due.map { $0 < today } ?? true) }
    }

    /// Current day of every linked lesson (follows moves), resolved once for the whole list.
    private func linkedLessonDays(today: LocalDay) -> [UUID: LocalDay] {
        let ids = Set(open.compactMap(\.occurrenceID))
        guard !ids.isEmpty else { return [:] }
        var days: [UUID: LocalDay] = [:]
        for l in schedule.lessons(from: today.adding(days: -60), through: today.adding(days: 90)) where ids.contains(l.id) {
            days[l.id] = l.day
        }
        return days
    }

    private func add() {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        TaskCreation.create(TaskCreation.plan(t, schedule: schedule, forcedSubjectID: linkSubjectID),
                            schedule: schedule, context: context)
        newTitle = ""
        linkSubjectID = nil
    }
}

struct TaskRow: View {
    @Bindable var task: TaskRecord
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @State private var prepDay: PrepTarget?
    @State private var showFocus = false
    @State private var showDetail = false
    @State private var showTickets = false

    struct PrepTarget: Identifiable {
        let day: LocalDay
        var id: Int { day.dayNumber }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                TaskCompletion.toggle(task, schedule: schedule, context: context)
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isDone ? Color.secondary : Color.accentColor)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).strikethrough(task.isDone)
                if let tickets = ExamTickets.caption(ExamTicketStore.shared.tickets(for: task.id)) {
                    Label("билеты: " + tickets, systemImage: "list.number").font(.caption).foregroundStyle(.secondary)
                }
                if let steps = Subtasks.caption(TaskSubtaskStore.shared.steps(for: task.id)) {
                    Label(steps, systemImage: "checklist").font(.caption).foregroundStyle(.secondary)
                }
                if let cd = captionAndDay {
                    Group {
                        if repeatRule != nil {
                            Text("\(Image(systemName: "repeat")) \(cd.0)")
                        } else {
                            Text(cd.0)
                        }
                    }
                    .font(.caption)
                        .foregroundStyle(!task.isDone && (cd.1.map { $0 < LocalDay.today() } ?? false) ? Color.red : Color.secondary)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { showDetail = true }
        .sheet(isPresented: $showDetail) { TaskDetailSheet(task: task) }
        .sheet(isPresented: $showTickets) {
            NavigationStack {
                ExamTicketsView(examID: task.id, examTitle: task.title, examDay: captionAndDay?.1)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { showTickets = false } } }
            }
        }
        .swipeActions(edge: .leading) {
            if !task.isDone {
                Button("Завтра", systemImage: "arrow.turn.up.right") { reschedule(to: LocalDay.today().adding(days: 1)) }
                    .tint(.orange)
            }
        }
        .contextMenu {
            if !task.isDone {
                Section("Срок") {
                    Button("Сегодня", systemImage: "sun.max") { reschedule(to: LocalDay.today()) }
                    Button("Завтра", systemImage: "arrow.turn.up.right") { reschedule(to: LocalDay.today().adding(days: 1)) }
                    if let next = nextLesson {
                        Button("К следующей паре (\(next.day.weekday.shortRu))", systemImage: "graduationcap") { link(to: next) }
                    }
                    Button("Через неделю", systemImage: "calendar") { reschedule(to: LocalDay.today().adding(days: 7)) }
                    if task.due != nil || task.occurrenceID != nil {
                        Button("Без срока", systemImage: "calendar.badge.minus") { reschedule(to: nil) }
                    }
                }
                Menu {
                    ForEach(Recurrence.allCases.filter { $0 != .nextLesson || task.subjectID != nil }, id: \.self) { r in
                        Button {
                            TaskRecurrenceStore.shared.set(r, for: task.id)
                            if task.due == nil && task.occurrenceID == nil {
                                if r == .nextLesson, let l = nextLessonAny { link(to: l) }
                                else { task.due = r.next(after: nil, today: LocalDay.today().adding(days: -1)); save() }
                            }
                        } label: {
                            if repeatRule == r { Label(r.titleRu, systemImage: "checkmark") } else { Text(r.titleRu) }
                        }
                    }
                    if repeatRule != nil {
                        Button("Не повторять", role: .destructive) { TaskRecurrenceStore.shared.set(nil, for: task.id) }
                    }
                } label: {
                    Label("Повторять", systemImage: "repeat")
                }
                FocusStartMenu(title: task.title, subjectID: task.subjectID, taskID: task.id) { showFocus = true }
                if UpcomingExams.isExam(task.title) {
                    Button("Билеты", systemImage: "list.number") { showTickets = true }
                }
                if UpcomingExams.isExam(task.title), let day = captionAndDay?.1, day > LocalDay.today() {
                    Button("Спланировать подготовку", systemImage: "list.bullet.clipboard") { prepDay = PrepTarget(day: day) }
                }
            }
        }
        .sheet(isPresented: $showFocus) { FocusSheet() }
        .sheet(item: $prepDay) { target in
            ExamPrepSheet(exam: task, examDay: target.day)
        }
    }

    private var repeatRule: Recurrence? { TaskRecurrenceStore.shared.rule(for: task.id) }

    private var nextLessonAny: ResolvedLesson? {
        task.subjectID.flatMap { schedule.nextLesson(subjectID: $0) }
    }

    /// The subject's next lesson after now (if the task has a subject and it isn't already linked to it).
    private var nextLesson: ResolvedLesson? {
        guard let sid = task.subjectID, let l = schedule.nextLesson(subjectID: sid) else { return nil }
        return l.id == task.occurrenceID ? nil : l
    }

    private func reschedule(to day: LocalDay?) {
        task.occurrenceID = nil
        task.due = day
        save()
    }

    private func link(to lesson: ResolvedLesson) {
        schedule.pin(lesson)
        task.occurrenceID = lesson.id
        task.due = lesson.day
        save()
    }

    private func save() {
        try? context.save()
        schedule.refreshWidgets()
    }

    /// "Китайский · Чт 12.12" — follows the lesson if it was moved.
    private var captionAndDay: (String, LocalDay?)? {
        var parts: [String] = []
        var day = task.due
        if let occ = task.occurrenceID, let due = task.due, let lesson = schedule.lesson(id: occ, around: due) {
            parts.append(lesson.subject.displayShort)
            day = lesson.day
        } else if let sid = task.subjectID, let s = schedule.active?.subject(id: sid) {
            parts.append(s.displayShort)
        }
        if let day { parts.append("\(day.weekday.shortRu) \(day.day).\(String(format: "%02d", day.month))") }
        return parts.isEmpty ? nil : (parts.joined(separator: " · "), day)
    }
}
