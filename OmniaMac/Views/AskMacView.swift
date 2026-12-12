import SwiftUI
import OmniaDomain
import OmniaServices

/// "Спросить ИИ" on the Mac: questions and a quick test per subject, answered from the
/// student's own notes, recordings, flashcards and ticket outlines (Groq key in Settings).
struct AskMacView: View {
    let archive: OmniaArchive
    @State private var subjectID: UUID?

    var body: some View {
        let subjects = archive.activeTimetable?.subjects ?? []
        if subjects.isEmpty {
            ContentUnavailableView("Нет предметов", systemImage: "sparkles",
                                   description: Text("Добавь расписание в Omnia на телефоне."))
        } else {
            HSplitView {
                List(subjects, selection: $subjectID) { s in
                    HStack {
                        Circle().fill(Color(hex: s.colorHex)).frame(width: 8, height: 8)
                        Text(s.name)
                    }
                    .tag(s.id)
                }
                .frame(minWidth: 200, idealWidth: 230, maxWidth: 300)

                if let id = subjectID ?? subjects.first?.id, let subject = subjects.first(where: { $0.id == id }) {
                    AskSubjectPane(subject: subject, sources: archive.askSources(subjectID: id, today: LocalDay(date: Date())))
                        .id(id)
                }
            }
            .navigationTitle("Спросить ИИ")
        }
    }
}

private struct AskSubjectPane: View {
    let subject: Subject
    let sources: [SubjectAsk.Source]
    @State private var question = ""
    @State private var thread: [(q: String, a: String)] = []
    @State private var busy = false
    @State private var error: String?
    @State private var quiz: [QuizQuestion] = []
    @State private var picks: [Int: Int] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(sources.isEmpty ? "Материалов по предмету пока нет — ИИ ответит из общих знаний."
                                         : "Материалы: \(sources.map(\.title).prefix(6).joined(separator: ", "))\(sources.count > 6 ? " и ещё \(sources.count - 6)" : "").")
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(Array(thread.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.q).font(.headline)
                            Text(LocalizedStringKey(item.a)).textSelection(.enabled)
                        }
                    }
                    if !quiz.isEmpty { quizView }
                    if busy { ProgressView().controlSize(.small) }
                    if let error { Text(error).foregroundStyle(.red) }
                }
                .padding(20)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                TextField("Вопрос по предмету «\(subject.name)»", text: $question, axis: .vertical)
                    .lineLimit(1...4)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await ask() } }
                Button("Спросить") { Task { await ask() } }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(busy || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Тест", systemImage: "checklist") { Task { await makeQuiz() } }
                    .disabled(busy)
            }
            .padding(12)
        }
    }

    private var quizView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Тест").font(.title3.weight(.semibold))
            ForEach(quiz) { q in
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(q.number). \(q.question)").font(.headline)
                    ForEach(Array(q.options.enumerated()), id: \.offset) { i, option in
                        Button {
                            if picks[q.number] == nil { picks[q.number] = i }
                        } label: {
                            HStack {
                                Text("\(String(SubjectQuiz.letters[i]))) \(option)")
                                if let p = picks[q.number] {
                                    if i == q.correct { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                                    else if i == p { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if picks[q.number] != nil, let e = q.explanation {
                        Text(e).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            if picks.count == quiz.count {
                let right = quiz.filter { picks[$0.number] == $0.correct }.count
                Text(SubjectQuiz.scoreLine(right: right, total: quiz.count)).font(.headline)
            }
        }
    }

    private var key: String? {
        let k = MacKeychain.get(MacSettingsView.groqKey)
        return (k?.isEmpty ?? true) ? nil : k
    }

    private func ask() async {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        guard let key else { error = "Добавь ключ Groq в настройках (⌘,)."; return }
        busy = true
        error = nil
        defer { busy = false }
        var history = thread.suffix(2).map { "Предыдущий вопрос: \($0.q)\nОтвет: \($0.a)" }.joined(separator: "\n\n")
        if !history.isEmpty { history += "\n\n" }
        do {
            let answer = try await GroqClient(apiKey: key).chat(
                system: SubjectAsk.system(subject: subject.name),
                user: SubjectAsk.request(question: history + q, context: SubjectAsk.context(sources)))
            thread.append((q, answer))
            question = ""
        } catch {
            self.error = "ИИ не ответил: \(error.localizedDescription)"
        }
    }

    private func makeQuiz() async {
        guard let key else { error = "Добавь ключ Groq в настройках (⌘,)."; return }
        busy = true
        error = nil
        defer { busy = false }
        let context = SubjectAsk.context(sources.shuffled(), limit: 16_000)
        do {
            let reply = try await GroqClient(apiKey: key).chat(
                system: SubjectQuiz.system(subject: subject.name, count: 5),
                user: context.isEmpty ? "Материалов нет: составь тест по основам предмета." : "Материалы студента:\n\n\(context)")
            let parsed = SubjectQuiz.parse(reply)
            if parsed.isEmpty { error = "ИИ ответил не в том формате. Попробуй ещё раз." }
            quiz = parsed
            picks = [:]
        } catch {
            self.error = "ИИ не ответил: \(error.localizedDescription)"
        }
    }
}
