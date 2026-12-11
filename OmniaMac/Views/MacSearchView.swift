import SwiftUI
import OmniaDomain

/// Search across the phone's archive: tasks, inbox, recordings (with transcripts) and subjects.
struct MacSearchView: View {
    let archive: OmniaArchive
    let query: String

    var body: some View {
        let q = TextSearch(query)
        let subjects = archive.activeTimetable?.subjects ?? []
        let foundSubjects = subjects.filter { q.matches($0.name, $0.shortName, $0.teacher, $0.defaultRoom) }
        let tasks = archive.sortedTasks.filter { q.matches($0.title, $0.notes) }
        let inbox = archive.inbox.filter { q.matches($0.text) }
        let recs = archive.recordings.filter { q.matches($0.title, $0.folder, $0.summary, $0.transcript) }

        List {
            if !foundSubjects.isEmpty {
                Section("Предметы") {
                    ForEach(foundSubjects) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name)
                            Text([s.teacher, s.defaultRoom].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !tasks.isEmpty {
                Section("Задачи") {
                    ForEach(tasks) { t in
                        TaskRow(task: t, subject: t.subjectID.flatMap { id in subjects.first { $0.id == id } })
                    }
                }
            }
            if !inbox.isEmpty {
                Section("Входящие") {
                    ForEach(inbox) { Text($0.text).textSelection(.enabled) }
                }
            }
            if !recs.isEmpty {
                Section("Записи") {
                    ForEach(recs) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title)
                            if let snip = [r.summary, r.transcript].compactMap({ $0 }).lazy.compactMap({ q.snippet(in: $0, radius: 80) }).first {
                                Text(snip).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            if foundSubjects.isEmpty && tasks.isEmpty && inbox.isEmpty && recs.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }
}
