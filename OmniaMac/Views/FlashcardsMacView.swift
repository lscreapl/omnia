import SwiftUI
import OmniaDomain

/// Flashcards and exam tickets from the phone: browse and practise them on the Mac.
/// Practice here is a rehearsal; the spaced-repetition schedule lives on the phone.
struct FlashcardsMacView: View {
    let archive: OmniaArchive
    @State private var deckID: UUID?
    @State private var practising = false

    /// A subject's cards, or an exam's tickets as question → answer outline.
    struct Deck: Identifiable {
        let id: UUID
        let name: String
        let colorHex: String?
        let caption: String
        let cards: [Flashcard]
        let isExam: Bool
    }

    private var decks: [Deck] {
        let today = LocalDay(date: Date())
        let subjects = (archive.activeTimetable?.subjects ?? []).compactMap { s -> Deck? in
            let cards = archive.cards[s.id] ?? []
            return cards.isEmpty ? nil : Deck(id: s.id, name: s.name, colorHex: s.colorHex,
                                              caption: Flashcards.caption(cards, today: today), cards: cards, isExam: false)
        }
        let exams = archive.tasks.filter { !$0.isDone }.compactMap { t -> Deck? in
            let tickets = archive.tickets[t.id] ?? []
            guard !tickets.isEmpty else { return nil }
            let cards = tickets.map { Flashcard(id: $0.id, front: "\($0.number). \($0.title)", back: $0.answer ?? "Ответ не записан") }
            let color = t.subjectID.flatMap { id in archive.activeTimetable?.subjects.first { $0.id == id }?.colorHex }
            return Deck(id: t.id, name: t.title, colorHex: color, caption: "Билеты · " + (ExamTickets.caption(tickets) ?? ""),
                        cards: cards, isExam: true)
        }
        return subjects + exams
    }

    var body: some View {
        let decks = decks
        if decks.isEmpty {
            ContentUnavailableView("Карточек нет", systemImage: "rectangle.stack",
                                   description: Text("Добавь карточки на странице предмета или билеты к экзамену в Omnia на телефоне."))
        } else {
            HSplitView {
                List(decks, selection: $deckID) { d in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            if d.isExam {
                                Image(systemName: "graduationcap").font(.caption).foregroundStyle(d.colorHex.map { Color(hex: $0) } ?? .secondary)
                            } else {
                                Circle().fill(d.colorHex.map { Color(hex: $0) } ?? .secondary).frame(width: 8, height: 8)
                            }
                            Text(d.name)
                        }
                        Text(d.caption).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(d.id)
                }
                .frame(minWidth: 220, idealWidth: 260, maxWidth: 320)

                if let id = deckID ?? decks.first?.id, let deck = decks.first(where: { $0.id == id }) {
                    if practising {
                        MacPractice(source: deck.cards, title: deck.name) { practising = false }
                            .id(id)
                    } else {
                        List {
                            Section {
                                ForEach(deck.cards) { card in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(card.front).font(.headline)
                                        Text(card.back).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 2)
                                }
                            } header: {
                                HStack {
                                    Text(deck.name)
                                    Spacer()
                                    Button("Тренировка", systemImage: "play.fill") { practising = true }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Карточки")
            .onChange(of: deckID) { practising = false }
        }
    }
}

/// All cards of a subject in random order: Space shows the answer, ←/→ answer.
private struct MacPractice: View {
    let source: [Flashcard]
    let title: String
    let onDone: () -> Void
    /// Shuffled once per session.
    @State private var cards: [Flashcard] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var knew = 0

    var body: some View {
        VStack(spacing: 20) {
            if cards.isEmpty {
                ProgressView()
            } else if index < cards.count {
                let card = cards[index]
                Text("\(index + 1) из \(cards.count)").foregroundStyle(.secondary)
                Spacer()
                Text(card.front).font(.title.weight(.semibold)).multilineTextAlignment(.center)
                if revealed {
                    Divider().frame(width: 200)
                    ScrollView {
                        Text(card.back).font(.title3).multilineTextAlignment(card.back.contains("\n") ? .leading : .center)
                            .frame(maxWidth: 640)
                    }
                    .frame(maxHeight: 320)
                }
                Spacer()
                if revealed {
                    HStack(spacing: 16) {
                        Button("Не знаю") { next(false) }.keyboardShortcut(.leftArrow, modifiers: [])
                        Button("Знаю") { next(true) }.keyboardShortcut(.rightArrow, modifiers: []).buttonStyle(.borderedProminent)
                    }
                    .controlSize(.large)
                } else {
                    Button("Показать ответ") { revealed = true }
                        .keyboardShortcut(.space, modifiers: [])
                        .controlSize(.large)
                }
            } else {
                Spacer()
                ContentUnavailableView("Готово", systemImage: "checkmark.seal", description: Text("Знал \(knew) из \(cards.count)."))
                Button("Назад к списку", action: onDone)
                Spacer()
            }
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(title)
        .onAppear { if cards.isEmpty { cards = source.shuffled() } }
    }

    private func next(_ didKnow: Bool) {
        if didKnow { knew += 1 }
        revealed = false
        index += 1
    }
}
