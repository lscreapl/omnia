import SwiftUI
import OmniaDomain

struct TasksListView: View {
    let archive: OmniaArchive
    @State private var showDone = false

    var body: some View {
        let sorted = archive.sortedTasks
        let open = sorted.filter { !$0.isDone }
        let done = sorted.filter(\.isDone)
        List {
            Section("Открытые") {
                if open.isEmpty { Text("Всё сделано").foregroundStyle(.secondary) }
                ForEach(open) { TaskRow(task: $0, subject: subject(for: $0), steps: archive.steps[$0.id] ?? [], tickets: archive.tickets[$0.id] ?? []) }
            }
            if !done.isEmpty {
                Section(isExpanded: $showDone) {
                    ForEach(done.prefix(100)) { TaskRow(task: $0, subject: subject(for: $0), steps: archive.steps[$0.id] ?? []) }
                } header: {
                    Text("Выполненные (\(done.count))")
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Задачи")
    }

    private func subject(for task: OmniaArchive.TaskItem) -> Subject? {
        guard let id = task.subjectID else { return nil }
        for tt in archive.timetables { if let s = tt.subject(id: id) { return s } }
        return nil
    }
}

struct TaskRow: View {
    let task: OmniaArchive.TaskItem
    let subject: Subject?
    var steps: [Subtask] = []
    var tickets: [ExamTicket] = []

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(task.isDone ? Color.secondary : Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title).strikethrough(task.isDone).foregroundStyle(task.isDone ? .secondary : .primary)
                if !task.notes.isEmpty { Text(task.notes).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                ForEach(steps) { step in
                    Label(step.title, systemImage: step.isDone ? "checkmark.square" : "square")
                        .font(.callout)
                        .foregroundStyle(step.isDone ? .secondary : .primary)
                }
                if let caption = ExamTickets.caption(tickets) {
                    Label("билеты: " + caption, systemImage: "list.number").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    if let subject {
                        Label(subject.displayShort, systemImage: "circle.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(Color(hex: subject.colorHex))
                    }
                    if let due = task.due, let date = due.date() {
                        Text("до " + date.formatted(.dateTime.weekday(.abbreviated).day().month()))
                            .foregroundStyle(!task.isDone && due < LocalDay.today() ? .red : .secondary)
                    }
                }
                .font(.caption)
            }
        }
        .padding(.vertical, 2)
    }
}

struct InboxListView: View {
    let archive: OmniaArchive
    @State private var showArchived = false

    var body: some View {
        let items = archive.inbox.filter { showArchived || !$0.isArchived }.sorted { $0.createdAt > $1.createdAt }
        List {
            if items.isEmpty { Text("Входящие пусты").foregroundStyle(.secondary) }
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.text).textSelection(.enabled).foregroundStyle(item.isArchived ? .secondary : .primary)
                    HStack(spacing: 6) {
                        Text(item.createdAt, format: .dateTime.day().month().hour().minute())
                        if item.source == "voice" { Image(systemName: "mic") }
                        if item.isArchived { Text("в архиве") }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
                .contextMenu {
                    Button("Скопировать") { copy(item.text) }
                }
            }
        }
        .navigationTitle("Входящие")
        .toolbar {
            ToolbarItem { Toggle("Показать архив", systemImage: "archivebox", isOn: $showArchived) }
        }
    }
}

struct RecordingsView: View {
    let archive: OmniaArchive
    @State private var selection: UUID?

    var body: some View {
        let folders = Dictionary(grouping: archive.recordings, by: \.folder).sorted { $0.key < $1.key }
        HSplitView {
            List(selection: $selection) {
                if archive.recordings.isEmpty { Text("Записей пока нет").foregroundStyle(.secondary) }
                ForEach(folders, id: \.key) { folder, items in
                    Section(folder) {
                        ForEach(items.sorted { $0.createdAt > $1.createdAt }) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.title.isEmpty ? "Без названия" : r.title)
                                HStack(spacing: 6) {
                                    Text(r.createdAt, format: .dateTime.day().month().hour().minute())
                                    Text(Duration.seconds(r.duration).formatted(.time(pattern: r.duration >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                                    if r.transcript == nil { Text(RecordingStateTitle.title(r.state)) }
                                }
                                .font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(r.id)
                        }
                    }
                }
            }
            .frame(minWidth: 240, idealWidth: 280, maxWidth: 360)

            Group {
                if let r = archive.recordings.first(where: { $0.id == selection }) {
                    RecordingDetail(recording: r)
                } else {
                    ContentUnavailableView("Выбери запись", systemImage: "waveform")
                }
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Записи")
    }
}

private struct RecordingDetail: View {
    let recording: OmniaArchive.RecordingItem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(recording.title.isEmpty ? "Без названия" : recording.title).font(.title2.weight(.semibold))
                if let summary = recording.summary, !summary.isEmpty {
                    block("Сводка", summary)
                }
                if let transcript = recording.transcript, !transcript.isEmpty {
                    block("Расшифровка", transcript)
                } else {
                    Text(RecordingStateTitle.title(recording.state)).foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 760, alignment: .leading)
        }
    }

    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Button("Скопировать", systemImage: "doc.on.doc") { copy(text) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            Text(text).textSelection(.enabled).lineSpacing(3)
        }
    }
}

enum RecordingStateTitle {
    static func title(_ raw: String) -> String {
        switch raw {
        case "recorded": "Ждёт расшифровки"
        case "transcribing": "Расшифровка…"
        case "transcribed": "Расшифровано"
        case "summarizing": "Сводка…"
        case "done": "Готово"
        case "failed": "Ошибка"
        default: raw
        }
    }
}

func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}
