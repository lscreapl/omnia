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

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Новая задача", text: $newTitle).onSubmit(add)
                    Button("Добавить", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            Section("Открытые") {
                if open.isEmpty { Text("Всё сделано").foregroundStyle(.secondary) }
                ForEach(open) { TaskRow(task: $0) }
                    .onDelete { $0.map { open[$0] }.forEach(context.delete); try? context.save() }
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
    }

    private func add() {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        context.insert(TaskRecord(title: t))
        try? context.save()
        newTitle = ""
    }
}

struct TaskRow: View {
    @Bindable var task: TaskRecord
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                task.isDone.toggle()
                task.completedAt = task.isDone ? Date() : nil
                try? context.save()
            } label: {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(task.isDone ? Color.secondary : Color.accentColor)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).strikethrough(task.isDone)
                if let caption { Text(caption).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }

    /// "Китайский · Чт 12.12" — follows the lesson if it was moved.
    private var caption: String? {
        var parts: [String] = []
        var day = task.due
        if let occ = task.occurrenceID, let due = task.due, let lesson = schedule.lesson(id: occ, around: due) {
            parts.append(lesson.subject.displayShort)
            day = lesson.day
        } else if let sid = task.subjectID, let s = schedule.active?.subject(id: sid) {
            parts.append(s.displayShort)
        }
        if let day { parts.append("\(day.weekday.shortRu) \(day.day).\(String(format: "%02d", day.month))") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
