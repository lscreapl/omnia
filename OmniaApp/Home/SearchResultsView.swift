import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// Search across modules from the home screen: tasks (and their steps), exam tickets, subject links, flashcards,
/// inbox, recordings (with transcripts) and subjects.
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
        let steps = TaskSubtaskStore.shared
        let foundTasks = app.modules.isEnabled(.tasks)
            ? tasks.filter { t in q.matches(t.title, t.notes) || steps.steps(for: t.id).contains { q.matches($0.title) } } : []
        let foundTickets = app.modules.isEnabled(.tasks) ? ticketHits(q) : []
        let foundLinks = app.modules.isEnabled(.schedule) ? linkHits(q) : []
        let foundCards = app.modules.isEnabled(.schedule) ? cardHits(q) : []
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
            if !foundTickets.isEmpty {
                Section("Билеты") {
                    ForEach(foundTickets.prefix(30), id: \.ticket.id) { hit in
                        NavigationLink {
                            ExamTicketsView(examID: hit.exam.id, examTitle: hit.exam.title, examDay: hit.exam.due, subjectID: hit.exam.subjectID)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(hit.ticket.number). \(hit.ticket.title)").lineLimit(2)
                                Text("\(hit.exam.title) · \(hit.ticket.state.titleRu.lowercased())")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if !foundLinks.isEmpty {
                Section("Ссылки") {
                    ForEach(foundLinks, id: \.link.id) { hit in
                        Link(destination: hit.link.url) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(hit.link.title, systemImage: hit.link.symbol)
                                Text("\(hit.subject) · \(hit.link.url.host ?? "")").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if !foundCards.isEmpty {
                Section("Карточки") {
                    ForEach(foundCards.prefix(30), id: \.card.id) { hit in
                        NavigationLink {
                            FlashcardsListView(subjectID: hit.subject.id, subjectName: hit.subject.displayShort)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.card.front).lineLimit(2)
                                Text("\(hit.card.back) · \(hit.subject.displayShort)")
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                    }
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
            if subjects.isEmpty && foundTasks.isEmpty && foundInbox.isEmpty && foundRecs.isEmpty
                && foundTickets.isEmpty && foundLinks.isEmpty && foundCards.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .listStyle(.insetGrouped)
    }

    /// Exam tickets whose question matches, with their exam task.
    private func ticketHits(_ q: TextSearch) -> [(exam: TaskRecord, ticket: ExamTicket)] {
        let store = ExamTicketStore.shared
        guard !store.tickets.isEmpty else { return [] }
        return tasks.flatMap { t in store.tickets(for: t.id).filter { q.matches($0.title) }.map { (exam: t, ticket: $0) } }
    }

    /// Flashcards whose question or answer matches.
    private func cardHits(_ q: TextSearch) -> [(subject: Subject, card: Flashcard)] {
        let store = FlashcardStore.shared
        guard !store.cards.isEmpty else { return [] }
        return (schedule.active?.subjects ?? []).flatMap { s in
            store.cards(subjectID: s.id).filter { q.matches($0.front, $0.back) }.map { (subject: s, card: $0) }
        }
    }

    /// Subject links whose title, address or subject matches.
    private func linkHits(_ q: TextSearch) -> [(subject: String, link: SubjectLink)] {
        (schedule.active?.subjects ?? []).flatMap { s in
            SubjectLinkStore.shared.links(for: s.id)
                .filter { q.matches($0.title, $0.url.absoluteString, s.name) }
                .map { (subject: s.displayShort, link: $0) }
        }
    }
}
