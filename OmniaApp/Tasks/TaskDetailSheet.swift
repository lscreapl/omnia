import SwiftUI
import SwiftData
import Observation
import OmniaData
import OmniaDomain
import OmniaServices

/// Steps of each task. Kept beside the database (task id → steps) so no schema change is needed.
@Observable
final class TaskSubtaskStore {
    static let shared = TaskSubtaskStore()
    private static let key = "omnia.tasks.subtasks.v1"

    private(set) var steps: [UUID: [Subtask]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([UUID: [Subtask]].self, from: data) {
            steps = decoded
        }
    }

    func steps(for id: UUID) -> [Subtask] { steps[id] ?? [] }

    func set(_ list: [Subtask], for id: UUID) {
        steps[id] = list.isEmpty ? nil : list
        if let data = try? JSONEncoder().encode(steps) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// Everything about one task: title, notes, steps, due day, subject, repeat.
struct TaskDetailSheet: View {
    @Bindable var task: TaskRecord
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var steps: [Subtask] = []
    @State private var newStep = ""
    @State private var hasDue = false
    @State private var dueDate = Date()
    @State private var confirmDelete = false
    @State private var breaking = false
    @State private var breakError: String?
    private let store = TaskSubtaskStore.shared

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Задача", text: $task.title)
                        .font(.headline)
                    TextField("Заметки", text: $task.notes, axis: .vertical)
                        .lineLimit(2...8)
                }

                Section {
                    ForEach($steps) { $step in
                        Button {
                            step.isDone.toggle()
                            saveSteps()
                        } label: {
                            HStack {
                                Image(systemName: step.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(step.isDone ? Color.secondary : Color.accentColor)
                                Text(step.title).strikethrough(step.isDone)
                                    .foregroundStyle(step.isDone ? .secondary : .primary)
                            }
                        }
                    }
                    .onDelete { steps.remove(atOffsets: $0); saveSteps() }
                    HStack {
                        TextField("Добавить шаг", text: $newStep, axis: .vertical)
                            .onChange(of: newStep) { _, text in
                                // Return in a vertical field inserts a newline: treat it as "add".
                                if text.contains("\n") { addSteps() }
                            }
                        Button("Добавить", systemImage: "plus.circle.fill", action: addSteps)
                            .labelStyle(.iconOnly)
                            .disabled(newStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if breaking {
                        ProgressView("Разбиваю на шаги…")
                    } else if steps.filter({ !$0.isDone }).count < 3 {
                        Button("Разбить на шаги с ИИ", systemImage: "sparkles") { Task { await breakDown() } }
                            .disabled(task.title.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if let breakError { Text(breakError).font(.caption).foregroundStyle(.red) }
                } header: {
                    HStack {
                        Text("Шаги")
                        Spacer()
                        if let c = Subtasks.caption(steps) { Text(c) }
                    }
                } footer: {
                    if steps.isEmpty { Text("Можно вставить список целиком — каждая строка станет шагом.") }
                }

                Section("Срок") {
                    Toggle("Есть срок", isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker("Дата", selection: $dueDate, displayedComponents: .date)
                    }
                    if let subjects = schedule.active?.subjects, !subjects.isEmpty {
                        Picker("Предмет", selection: $task.subjectID) {
                            Text("Без предмета").tag(UUID?.none)
                            ForEach(subjects) { Text($0.name).tag(UUID?.some($0.id)) }
                        }
                    }
                    Picker("Повторять", selection: Binding(
                        get: { TaskRecurrenceStore.shared.rule(for: task.id) },
                        set: { TaskRecurrenceStore.shared.set($0, for: task.id) })) {
                        Text("Нет").tag(Recurrence?.none)
                        ForEach(Recurrence.allCases.filter { $0 != .nextLesson || task.subjectID != nil }, id: \.self) {
                            Text($0.titleRu).tag(Recurrence?.some($0))
                        }
                    }
                }

                Section {
                    Button("Удалить задачу", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle(task.isDone ? "Сделано" : "Задача")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { commit(); dismiss() }
                }
            }
            .confirmationDialog("Удалить задачу?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    store.set([], for: task.id)
                    TaskRecurrenceStore.shared.set(nil, for: task.id)
                    context.delete(task)
                    try? context.save()
                    schedule.refreshWidgets()
                    dismiss()
                }
            }
            .onAppear {
                steps = store.steps(for: task.id)
                hasDue = task.due != nil
                dueDate = task.due?.date() ?? Date()
            }
            .onDisappear { if !task.isDeleted { commit() } }
        }
    }

    private func addSteps() {
        let titles = Subtasks.split(newStep)
        guard !titles.isEmpty else { newStep = ""; return }
        steps += titles.map { Subtask(title: $0) }
        newStep = ""
        saveSteps()
    }

    private func breakDown() async {
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            breakError = "Добавь ключ Groq в настройках."
            return
        }
        breaking = true
        breakError = nil
        defer { breaking = false }
        let subject = task.subjectID.flatMap { schedule.active?.subject(id: $0)?.name }
        let due = task.due.map { "\($0.day).\(String(format: "%02d", $0.month))" }
        do {
            let reply = try await GroqClient(apiKey: key).chat(
                system: TaskBreakdown.system,
                user: TaskBreakdown.request(title: task.title, notes: task.notes, subject: subject, due: due))
            let titles = TaskBreakdown.parse(reply, existing: steps)
            if titles.isEmpty { breakError = "ИИ не предложил новых шагов." }
            steps += titles.map { Subtask(title: $0) }
            saveSteps()
        } catch {
            breakError = "ИИ не ответил: \(error.localizedDescription)"
        }
    }

    private func saveSteps() {
        store.set(steps, for: task.id)
        // All steps ticked off: the task is done.
        if Subtasks.allDone(steps), !task.isDone {
            TaskCompletion.setDone(true, task, schedule: schedule, context: context)
        }
    }

    private func commit() {
        let title = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty { task.title = "Без названия" } else if title != task.title { task.title = title }
        let newDue = hasDue ? LocalDay(date: dueDate) : nil
        if newDue != task.due {
            // A manual date detaches the task from its lesson.
            task.occurrenceID = nil
            task.due = newDue
        }
        try? context.save()
        schedule.refreshWidgets()
    }
}
