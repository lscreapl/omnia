import SwiftUI
import OmniaDomain

/// Flashcards from the phone: browse a subject's cards and practise them on the Mac.
/// Practice here is a rehearsal; the spaced-repetition schedule lives on the phone.
struct FlashcardsMacView: View {
    let archive: OmniaArchive
    @State private var subjectID: UUID?
    @State private var practising = false

    var body: some View {
        let subjects = (archive.activeTimetable?.subjects ?? []).filter { !(archive.cards[$0.id] ?? []).isEmpty }
        let today = LocalDay(date: Date())
        if subjects.isEmpty {
            ContentUnavailableView("Карточек нет", systemImage: "rectangle.stack",
                                   description: Text("Добавь карточки на странице предмета в Omnia на телефоне."))
        } else {
            HSplitView {
                List(subjects, selection: $subjectID) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Circle().fill(Color(hex: s.colorHex)).frame(width: 8, height: 8)
                            Text(s.name)
                        }
                        Text(Flashcards.caption(archive.cards[s.id] ?? [], today: today))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(s.id)
                }
                .frame(minWidth: 220, idealWidth: 260, maxWidth: 320)

                if let id = subjectID ?? subjects.first?.id, let subject = subjects.first(where: { $0.id == id }) {
                    let cards = archive.cards[id] ?? []
                    if practising {
                        MacPractice(source: cards, title: subject.name) { practising = false }
                            .id(id)
                    } else {
                        List {
                            Section {
                                ForEach(cards) { card in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(card.front).font(.headline)
                                        Text(card.back).foregroundStyle(.secondary)
                                    }
                                    .padding(.vertical, 2)
                                }
                            } header: {
                                HStack {
                                    Text(subject.name)
                                    Spacer()
                                    Button("Тренировка", systemImage: "play.fill") { practising = true }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Карточки")
            .onChange(of: subjectID) { practising = false }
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
                Text(card.front).font(.largeTitle.weight(.semibold)).multilineTextAlignment(.center)
                if revealed {
                    Divider().frame(width: 200)
                    Text(card.back).font(.title2).multilineTextAlignment(.center)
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
