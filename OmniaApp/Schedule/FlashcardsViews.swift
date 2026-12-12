import SwiftUI
import Observation
import OmniaDomain

/// Flashcards per subject. Kept beside the database so no schema change is needed.
@Observable
final class FlashcardStore {
    static let shared = FlashcardStore()
    private static let key = "omnia.flashcards.v1"

    private(set) var cards: [UUID: [Flashcard]] = [:]

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([UUID: [Flashcard]].self, from: data) {
            cards = decoded
        }
    }

    func cards(subjectID: UUID) -> [Flashcard] { cards[subjectID] ?? [] }

    /// Cards due today across all subjects.
    func dueCount(today: LocalDay = .today()) -> Int {
        cards.values.reduce(0) { $0 + $1.filter { $0.isDue(today: today) }.count }
    }

    func add(_ new: [Flashcard], subjectID: UUID) {
        set(cards(subjectID: subjectID) + new, subjectID: subjectID)
    }

    func update(_ card: Flashcard, subjectID: UUID) {
        var list = cards(subjectID: subjectID)
        guard let i = list.firstIndex(where: { $0.id == card.id }) else { return }
        list[i] = card
        set(list, subjectID: subjectID)
    }

    func remove(ids: Set<UUID>, subjectID: UUID) {
        set(cards(subjectID: subjectID).filter { !ids.contains($0.id) }, subjectID: subjectID)
    }

    private func set(_ list: [Flashcard], subjectID: UUID) {
        cards[subjectID] = list.isEmpty ? nil : list
        if let data = try? JSONEncoder().encode(cards) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    /// Updates the morning summary's flashcard line (after a review or edit, not on every answer).
    func refreshReminders() {
        AppEnvironment.model.schedule.refreshReminders()
    }
}

/// "Карточки" on the subject page: count, what is due, review and edit.
struct SubjectFlashcardsSection: View {
    let subjectID: UUID
    let subjectName: String
    private var store: FlashcardStore { .shared }
    @State private var reviewing = false

    var body: some View {
        let cards = store.cards(subjectID: subjectID)
        let due = Flashcards.session(cards, today: .today())
        Section("Карточки") {
            if !cards.isEmpty {
                Button {
                    reviewing = true
                } label: {
                    Label(due.isEmpty ? "Всё повторено" : "Повторить \(due.count)", systemImage: "rectangle.on.rectangle.angled")
                }
                .disabled(due.isEmpty)
            }
            NavigationLink {
                FlashcardsListView(subjectID: subjectID, subjectName: subjectName)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(cards.isEmpty ? "Добавить карточки" : "Все карточки")
                    Text(cards.isEmpty ? "Вопрос — ответ: термины, формулы, слова" : Flashcards.caption(cards, today: .today()))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .fullScreenCover(isPresented: $reviewing, onDismiss: { store.refreshReminders() }) {
            FlashcardReviewView(subjectID: subjectID, title: subjectName)
        }
    }
}

struct FlashcardsListView: View {
    let subjectID: UUID
    let subjectName: String
    private var store: FlashcardStore { .shared }
    @State private var adding = false

    var body: some View {
        let cards = store.cards(subjectID: subjectID)
        List {
            ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.front)
                    Text(card.back).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                store.remove(ids: Set(offsets.map { cards[$0].id }), subjectID: subjectID)
            }
        }
        .overlay {
            if cards.isEmpty {
                ContentUnavailableView("Карточек нет", systemImage: "rectangle.on.rectangle.angled",
                                       description: Text("Добавь по одной или вставь список строк «вопрос — ответ»."))
            }
        }
        .navigationTitle("Карточки: \(subjectName)")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Добавить", systemImage: "plus") { adding = true }
            }
        }
        .sheet(isPresented: $adding) {
            AddFlashcardsSheet(subjectID: subjectID)
        }
    }
}

struct AddFlashcardsSheet: View {
    let subjectID: UUID
    @Environment(\.dismiss) private var dismiss
    @State private var front = ""
    @State private var back = ""
    @State private var bulk = ""

    var body: some View {
        let parsed = Flashcards.parse(bulk)
        NavigationStack {
            Form {
                Section("Одна карточка") {
                    TextField("Вопрос", text: $front, axis: .vertical)
                    TextField("Ответ", text: $back, axis: .vertical)
                }
                Section {
                    TextEditor(text: $bulk).frame(minHeight: 120)
                } header: {
                    Text("Или списком")
                } footer: {
                    Text(parsed.isEmpty ? "По строке на карточку: «вопрос — ответ»." : "Распознано: \(parsed.count)")
                }
            }
            .navigationTitle("Новые карточки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") {
                        var new = parsed
                        let f = front.trimmingCharacters(in: .whitespacesAndNewlines)
                        let b = back.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !f.isEmpty && !b.isEmpty { new.insert(Flashcard(front: f, back: b), at: 0) }
                        FlashcardStore.shared.add(new, subjectID: subjectID)
                        FlashcardStore.shared.refreshReminders()
                        dismiss()
                    }
                    .disabled(parsed.isEmpty && (front.trimmingCharacters(in: .whitespaces).isEmpty
                                                 || back.trimmingCharacters(in: .whitespaces).isEmpty))
                }
            }
        }
    }
}

/// One card at a time: think, reveal, then "Знаю" / "Не знаю".
struct FlashcardReviewView: View {
    let subjectID: UUID
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var queue: [Flashcard] = []
    @State private var total = 0
    @State private var revealed = false
    @State private var knew = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let card = queue.first {
                    Text("\(total - queue.count + 1) из \(total)").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Text(card.front).font(.title2.weight(.semibold)).multilineTextAlignment(.center).padding(.horizontal)
                    if revealed {
                        Divider().padding(.horizontal, 60)
                        Text(card.back).font(.title3).multilineTextAlignment(.center).padding(.horizontal)
                    }
                    Spacer()
                    if revealed {
                        HStack(spacing: 12) {
                            Button { answer(card, knew: false) } label: {
                                Label("Не знаю", systemImage: "xmark").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered).tint(.orange)
                            Button { answer(card, knew: true) } label: {
                                Label("Знаю", systemImage: "checkmark").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent).tint(.green)
                        }
                        .controlSize(.large)
                        .padding(.horizontal)
                    } else {
                        Button { withAnimation { revealed = true } } label: {
                            Text("Показать ответ").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent).controlSize(.large).padding(.horizontal)
                    }
                } else {
                    Spacer()
                    ContentUnavailableView("Готово", systemImage: "checkmark.seal",
                                           description: Text(total == 0 ? "На сегодня повторять нечего." : "Знал \(knew) из \(total)."))
                    Spacer()
                }
            }
            .padding(.vertical, 24)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
            }
            .onAppear {
                guard total == 0 else { return }
                queue = Flashcards.session(FlashcardStore.shared.cards(subjectID: subjectID), today: .today())
                total = queue.count
            }
        }
    }

    private func answer(_ card: Flashcard, knew didKnow: Bool) {
        FlashcardStore.shared.update(card.answered(knew: didKnow, today: .today()), subjectID: subjectID)
        if didKnow { knew += 1 }
        revealed = false
        queue.removeFirst()
    }
}
