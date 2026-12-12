import SwiftUI
import OmniaData
import OmniaDomain
import OmniaServices

/// "Тест по конспектам": five AI-written multiple-choice questions from the subject's material;
/// missed ones can go straight into the subject's flashcards.
struct SubjectQuizSheet: View {
    let subjectID: UUID
    let subjectName: String
    let sources: [SubjectAsk.Source]
    static let questionCount = 5
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int?
    @State private var missed: [QuizQuestion] = []
    @State private var loading = false
    @State private var error: String?
    @State private var cardsAdded = false

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView("Составляю вопросы…")
                } else if let error {
                    ContentUnavailableView {
                        Label("Не получилось", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Ещё раз") { Task { await load() } }
                    }
                } else if index < questions.count {
                    questionView(questions[index])
                } else if !questions.isEmpty {
                    resultView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Тест: \(subjectName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Готово") { dismiss() } }
                if index < questions.count {
                    ToolbarItem(placement: .status) { Text("\(index + 1) из \(questions.count)").font(.caption) }
                }
            }
            .task { if questions.isEmpty { await load() } }
        }
    }

    private func questionView(_ q: QuizQuestion) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(q.question).font(.title3.weight(.semibold))
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                    Button {
                        guard picked == nil else { return }
                        picked = i
                        if i != q.correct { missed.append(q) }
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(String(SubjectQuiz.letters[i]))").fontWeight(.semibold)
                            Text(option).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            if let picked, i == q.correct {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            } else if picked == i {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(background(for: i, in: q), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .foregroundStyle(.primary)
                }
                if picked != nil {
                    if let e = q.explanation { Text(e).font(.callout).foregroundStyle(.secondary) }
                    Button(index + 1 < questions.count ? "Дальше" : "Итог") {
                        picked = nil
                        index += 1
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
    }

    private func background(for i: Int, in q: QuizQuestion) -> Color {
        guard let picked else { return Color(.secondarySystemBackground) }
        if i == q.correct { return .green.opacity(0.15) }
        if i == picked { return .red.opacity(0.15) }
        return Color(.secondarySystemBackground)
    }

    private var resultView: some View {
        VStack(spacing: 16) {
            Image(systemName: missed.isEmpty ? "checkmark.seal.fill" : "list.bullet.clipboard")
                .font(.system(size: 48)).foregroundStyle(missed.isEmpty ? .green : .orange)
            Text(SubjectQuiz.scoreLine(right: questions.count - missed.count, total: questions.count))
                .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            if !missed.isEmpty {
                Button(cardsAdded ? "Добавлено в карточки" : "Ошибки в карточки (\(missed.count))",
                       systemImage: cardsAdded ? "checkmark" : "rectangle.stack.badge.plus") {
                    FlashcardStore.shared.add(SubjectQuiz.flashcards(missed: missed), subjectID: subjectID)
                    FlashcardStore.shared.refreshReminders()
                    cardsAdded = true
                }
                .buttonStyle(.bordered)
                .disabled(cardsAdded)
            }
            Button("Новый тест", systemImage: "arrow.clockwise") { Task { await load() } }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func load() async {
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            error = "Добавь ключ Groq в настройках, чтобы ИИ составил тест."
            return
        }
        loading = true
        error = nil
        defer { loading = false }
        // A fresh shuffle of the material each time, so repeated tests ask about different things.
        let context = SubjectAsk.context(sources.shuffled(), limit: 16_000)
        let user = context.isEmpty ? "Материалов нет: составь тест по основам предмета." : "Материалы студента:\n\n\(context)"
        do {
            let reply = try await GroqClient(apiKey: key)
                .chat(system: SubjectQuiz.system(subject: subjectName, count: Self.questionCount), user: user)
            let parsed = SubjectQuiz.parse(reply)
            guard !parsed.isEmpty else {
                error = "ИИ ответил не в том формате. Попробуй ещё раз."
                return
            }
            questions = parsed
            index = 0
            picked = nil
            missed = []
            cardsAdded = false
        } catch {
            self.error = "ИИ не ответил: \(error.localizedDescription)"
        }
    }
}
