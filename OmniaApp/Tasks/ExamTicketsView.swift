import SwiftUI
import Observation
import OmniaData
import OmniaDomain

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
    private let store = ExamTicketStore.shared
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
                                Text(t.title).foregroundStyle(.primary)
                            }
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
        .fullScreenCover(isPresented: $showDrill) {
            TicketDrillView(examID: examID, examTitle: examTitle)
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

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                if let t = current {
                    Text("Билет \(t.number)").font(.headline).foregroundStyle(.secondary)
                    Text(t.title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                        .padding(.horizontal)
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
        current = ExamTickets.next(store.tickets(for: examID), after: id, seed: Int.random(in: 0..<10_000) + shown)
    }
}
