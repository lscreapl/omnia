import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// Search across modules from the home screen: tasks, inbox, recordings (with transcripts) and subjects.
struct SearchResultsView: View {
    let query: String
    @Environment(AppModel.self) private var app
    @Environment(ScheduleModel.self) private var schedule
    @Query(sort: \TaskRecord.createdAt, order: .reverse) private var tasks: [TaskRecord]
    @Query(sort: \InboxRecord.createdAt, order: .reverse) private var inbox: [InboxRecord]
    @Query(sort: \RecordingRecord.createdAt, order: .reverse) private var recordings: [RecordingRecord]
    @State private var runner = VoiceJobRunner()

    var body: some View {
        let q = TextSearch(query)
        let subjects = app.modules.isEnabled(.schedule)
            ? (schedule.active?.subjects ?? []).filter { q.matches($0.name, $0.shortName, $0.teacher, $0.defaultRoom) } : []
        let foundTasks = app.modules.isEnabled(.tasks) ? tasks.filter { q.matches($0.title, $0.notes) } : []
        let foundInbox = app.modules.isEnabled(.inbox) ? inbox.filter { q.matches($0.text) } : []
        let foundRecs = app.modules.isEnabled(.voice)
            ? recordings.filter { q.matches($0.title, $0.folder, $0.summary, $0.transcript) } : []

        List {
            if !subjects.isEmpty {
                Section("Предметы") {
                    ForEach(subjects) { s in
                        NavigationLink {
                            SubjectDetailView(subjectID: s.id)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name)
                                if let next = schedule.nextLesson(subjectID: s.id) {
                                    Text("Следующая: \(next.day.weekday.shortRu) \(next.day.day).\(String(format: "%02d", next.day.month)), \(next.time.description)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            if !foundTasks.isEmpty {
                Section("Задачи") {
                    ForEach(foundTasks.prefix(30)) { TaskRow(task: $0) }
                }
            }
            if !foundInbox.isEmpty {
                Section("Входящие") {
                    ForEach(foundInbox.prefix(30)) { item in
                        NavigationLink(value: AppModule.inbox) {
                            Text(item.text).lineLimit(3)
                                .foregroundStyle(item.isArchived ? .secondary : .primary)
                        }
                    }
                }
            }
            if !foundRecs.isEmpty {
                Section("Записи") {
                    ForEach(foundRecs.prefix(30)) { rec in
                        NavigationLink {
                            RecordingDetail(recording: rec, runner: runner)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.title)
                                if let snip = [rec.summary, rec.transcript].compactMap({ $0 }).lazy.compactMap({ q.snippet(in: $0) }).first {
                                    Text(snip).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                    }
                }
            }
            if subjects.isEmpty && foundTasks.isEmpty && foundInbox.isEmpty && foundRecs.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .listStyle(.insetGrouped)
    }
}
