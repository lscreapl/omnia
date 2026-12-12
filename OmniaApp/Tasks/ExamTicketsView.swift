import SwiftUI
import Observation
import OmniaData
import OmniaDomain
import OmniaServices

/// Exam tickets per exam task. Kept beside the database so no schema change is needed.
@Observable
final class ExamTicketStore {
    static let shared = ExamTicketStore()
    private static let key = "omnia.exam.tickets.v1"

    private(set) var tickets: [UUID: [ExamTicket]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([UUID: [ExamTicket]].self, from: data) {
            tickets = decoded
        }
    }

    func tickets(for id: UUID) -> [ExamTicket] { tickets[id] ?? [] }

    func set(_ list: [ExamTicket], for id: UUID) {
        tickets[id] = list.isEmpty ? nil : list
        if let data = try? JSONEncoder().encode(tickets) { UserDefaults.standard.set(data, forKey: Self.key) }
        AppEnvironment.model.schedule.refreshReminders()
    }

    func update(_ ticket: ExamTicket, in examID: UUID) {
        var list = tickets(for: examID)
        guard let i = list.firstIndex(where: { $0.id == ticket.id }) else { return }
        list[i] = ticket
        set(list, for: examID)
    }
}

private extension ExamTicket.State {
    var symbol: String {
        switch self {
        case .new: "circle"
        case .review: "arrow.triangle.2.circlepath.circle"
        case .known: "checkmark.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .new: .secondary
        case .review: .orange
        case .known: .green
        }
    }
    var next: ExamTicket.State {
        switch self {
        case .new: .review
        case .review: .known
        case .known: .new
        }
    }
}

/// "Билеты": the list, progress, pace to the exam, and a drill.
struct ExamTicketsView: View {
    let examID: UUID
    let examTitle: String
    let examDay: LocalDay?
    var subjectID: UUID? = nil
    @Environment(ScheduleModel.self) private var schedule
    private let store = ExamTicketStore.shared
    @State private var answering: (done: Int, total: Int)?
    @State private var aiMessage: String?
    @State private var editing: ExamTicket?
    @State private var pasted = ""
    @State private var newTicket = ""
    @State private var showDrill = false

    var body: some View {
        let tickets = store.tickets(for: examID)
        List {
            if tickets.isEmpty {
                Section {
                    TextEditor(text: $pasted)
                        .frame(minHeight: 160)
                        .overlay(alignment: .topLeading) {
                            if pasted.isEmpty {
                                Text("Вставь список вопросов — по одному в строке")
                                    .foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    Button("Добавить билеты", systemImage: "plus") {
                        store.set(ExamTickets.make(from: pasted), for: examID)
                        pasted = ""
                    }
                    .disabled(Subtasks.split(pasted).isEmpty)
                } footer: {
                    Text("Нумерация и маркеры списка уберутся сами.")
                }
            } else {
                Section {
                    if let p = ExamTickets.progress(tickets) {
                        ProgressView(value: Double(p.known), total: Double(p.total)) {
                            Text(ExamTickets.caption(tickets) ?? "")
                        }
                        .tint(.green)
                    }
                    if let day = examDay, let pace = ExamTickets.perDay(tickets, today: .today(), examDay: day) {
                        Text("Чтобы успеть: \(RussianPlural.count(pace, "билет", "билета", "билетов")) в день")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Тренировка", systemImage: "rectangle.on.rectangle.angled") { showDrill = true }
                        .disabled(ExamTickets.next(tickets, after: nil, seed: 0) == nil)
                }
                answersSection(tickets)
                Section {
                    ForEach(tickets) { t in
                        Button {
                            var changed = t
                            changed.state = t.state.next
                            store.update(changed, in: examID)
                        } label: {
                            HStack(alignment: .firstTextBaseline) {
                                Image(systemName: t.state.symbol).foregroundStyle(t.state.color)
                                Text("\(t.number).").monospacedDigit().foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(t.title).foregroundStyle(.primary)
                                    if let a = t.answer, !a.isEmpty {
                                        Text(a).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                }
                            }
                        }
                        .contextMenu {
                            Button(t.answer == nil ? "Написать ответ" : "Изменить ответ", systemImage: "square.and.pencil") { editing = t }
                        }
                    }
                    .onDelete { offsets in
                        var list = tickets
                        list.remove(atOffsets: offsets)
                        store.set(list, for: examID)
                    }
                    HStack {
                        TextField("Ещё билет", text: $newTicket).onSubmit(addOne)
                        Button("Добавить", systemImage: "plus.circle.fill", action: addOne)
                            .labelStyle(.iconOnly)
                            .disabled(newTicket.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } footer: {
                    Text("Тап меняет отметку: не учил → повторить → знаю.")
                }
            }
        }
        .navigationTitle("Билеты")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { t in
            TicketAnswerEditor(ticket: t) { store.update($0, in: examID) }
        }
        .fullScreenCover(isPresented: $showDrill) {
            TicketDrillView(examID: examID, examTitle: examTitle)
        }
    }

    @ViewBuilder
    private func answersSection(_ tickets: [ExamTicket]) -> some View {
        let missing = tickets.filter { $0.answer?.isEmpty ?? true }
        let newCards = subjectID.map { TicketAnswers.flashcards(tickets, existing: FlashcardStore.shared.cards(subjectID: $0)) } ?? []
        if !missing.isEmpty || !newCards.isEmpty || aiMessage != nil {
            Section {
                if let p = answering {
                    ProgressView(value: Double(p.done), total: Double(max(p.total, 1))) {
                        Text("ИИ пишет ответы: \(p.done) из \(p.total)")
                    }
                } else if !missing.isEmpty {
                    Button("Ответы от ИИ", systemImage: "sparkles") { Task { await fillAnswers() } }
                }
                if !newCards.isEmpty, let sid = subjectID, answering == nil {
                    Button("В карточки предмета (\(newCards.count))", systemImage: "rectangle.stack.badge.plus") {
                        FlashcardStore.shared.add(newCards, subjectID: sid)
                        FlashcardStore.shared.refreshReminders()
                        aiMessage = "Добавлено \(RussianPlural.count(newCards.count, "карточка", "карточки", "карточек")): вопрос — ответ, повторение по расписанию."
                    }
                }
            } footer: {
                Text(aiMessage ?? "Краткий план ответа к каждому билету (ключ Groq из настроек). Ответ можно поправить долгим нажатием на билет.")
            }
        }
    }

    private func fillAnswers() async {
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            aiMessage = "Добавь ключ Groq в настройках, чтобы ИИ написал ответы."
            return
        }
        let missing = store.tickets(for: examID).filter { $0.answer?.isEmpty ?? true }
        let subject = subjectID.flatMap { schedule.active?.subject(id: $0)?.name }
        let system = TicketAnswers.system(examTitle: examTitle, subject: subject)
        let client = GroqClient(apiKey: key)
        answering = (0, missing.count)
        aiMessage = nil
        var failed = false
        for start in stride(from: 0, to: missing.count, by: TicketAnswers.batchSize) {
            let batch = Array(missing[start..<min(start + TicketAnswers.batchSize, missing.count)])
            do {
                let reply = try await client.chat(system: system, user: TicketAnswers.request(batch))
                store.set(TicketAnswers.apply(TicketAnswers.parse(reply), to: store.tickets(for: examID)), for: examID)
            } catch {
                aiMessage = "ИИ не ответил: \(error.localizedDescription)"
                failed = true
                break
            }
            answering = (min(start + batch.count, missing.count), missing.count)
        }
        answering = nil
        if !failed {
            let left = store.tickets(for: examID).filter { $0.answer?.isEmpty ?? true }.count
            aiMessage = left == 0 ? "Ответы готовы. Проверь их: ИИ может ошибаться." : "Без ответа осталось \(left). Можно запустить ещё раз."
        }
    }

    private func addOne() {
        let title = newTicket.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        var list = store.tickets(for: examID)
        list.append(ExamTicket(number: (list.map(\.number).max() ?? 0) + 1, title: title))
        store.set(list, for: examID)
        newTicket = ""
    }
}

/// One ticket at a time: answer in your head, then mark it.
struct TicketDrillView: View {
    let examID: UUID
    let examTitle: String
    private let store = ExamTicketStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var current: ExamTicket?
    @State private var shown = 0
    @State private var revealed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                if let t = current {
                    Text("Билет \(t.number)").font(.headline).foregroundStyle(.secondary)
                    Text(t.title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                        .padding(.horizontal)
                    if let a = t.answer, !a.isEmpty {
                        if revealed {
                            ScrollView {
                                Text(a).font(.body).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal)
                        } else {
                            Button("Показать ответ", systemImage: "eye") { revealed = true }
                                .buttonStyle(.bordered)
                        }
                    }
                    TicketVoiceCheck(ticket: t) { _ in revealed = true }
                        .id("\(t.id)-\(shown)")
                    Spacer()
                    HStack(spacing: 12) {
                        Button { mark(.review) } label: {
                            Label("Повторить", systemImage: "arrow.triangle.2.circlepath").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered).tint(.orange)
                        Button { mark(.known) } label: {
                            Label("Знаю", systemImage: "checkmark").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                    }
                    .controlSize(.large)
                    .padding(.horizontal)
                } else {
                    ContentUnavailableView("Все билеты выучены", systemImage: "checkmark.seal",
                                           description: Text(ExamTickets.caption(store.tickets(for: examID)) ?? ""))
                    Spacer()
                }
            }
            .padding(.bottom, 24)
            .navigationTitle(examTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
                ToolbarItem(placement: .status) {
                    if let c = ExamTickets.caption(store.tickets(for: examID)) { Text(c).font(.caption) }
                }
            }
            .onAppear { pick(after: nil) }
        }
    }

    private func mark(_ state: ExamTicket.State) {
        guard var t = current else { return }
        t.state = state
        store.update(t, in: examID)
        pick(after: t.id)
    }

    private func pick(after id: UUID?) {
        shown += 1
        revealed = false
        current = ExamTickets.next(store.tickets(for: examID), after: id, seed: Int.random(in: 0..<10_000) + shown)
    }
}

/// Edit (or write) the answer outline of one ticket.
private struct TicketAnswerEditor: View {
    let ticket: ExamTicket
    let onSave: (ExamTicket) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(ticket.title) {
                    TextEditor(text: $text).frame(minHeight: 200)
                }
            }
            .navigationTitle("Билет \(ticket.number)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        var t = ticket
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        t.answer = trimmed.isEmpty ? nil : trimmed
                        onSave(t)
                        dismiss()
                    }
                }
            }
            .onAppear { text = ticket.answer ?? "" }
        }
    }
}
