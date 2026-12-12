import SwiftUI
import UIKit
import OmniaData
import OmniaDomain
import OmniaServices

/// "Спросить по предмету": questions answered by AI from the student's own notes,
/// lecture summaries, flashcards and ticket outlines for this subject.
struct SubjectAskSheet: View {
    let subjectName: String
    let sources: [SubjectAsk.Source]
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var thread: [(q: String, a: String)] = []
    @State private var asking = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            List {
                if thread.isEmpty && !asking {
                    Section {
                        Text(sources.isEmpty
                             ? "Материалов по предмету пока нет: ИИ ответит из общих знаний. Заметки с пар, записи лекций, карточки и билеты сделают ответы точнее."
                             : "ИИ отвечает по твоим материалам: \(sourcesCaption).")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                ForEach(Array(thread.enumerated()), id: \.offset) { _, item in
                    Section {
                        Text(item.q).font(.headline)
                        Text(LocalizedStringKey(item.a)).textSelection(.enabled)
                    }
                    .contextMenu {
                        Button("Скопировать ответ", systemImage: "doc.on.doc") { UIPasteboard.general.string = item.a }
                    }
                }
                if asking {
                    Section { ProgressView("Ищу в конспектах…") }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red).font(.footnote) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    TextField("Вопрос по предмету", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($focused)
                        .onSubmit(send)
                    Button("Спросить", systemImage: "arrow.up.circle.fill", action: send)
                        .labelStyle(.iconOnly).font(.title2)
                        .disabled(asking || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal).padding(.vertical, 10)
                .background(.bar)
            }
            .navigationTitle("Спросить: \(subjectName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .onAppear { focused = true }
        }
    }

    private var sourcesCaption: String {
        var kinds: [String] = []
        let titles = sources.map(\.title)
        let lessons = titles.filter { $0.hasPrefix("Пара") }.count
        let records = titles.filter { $0.hasPrefix("Запись") }.count
        if lessons > 0 { kinds.append(RussianPlural.count(lessons, "заметка с пары", "заметки с пар", "заметок с пар")) }
        if records > 0 { kinds.append(RussianPlural.count(records, "запись", "записи", "записей")) }
        if titles.contains("Карточки") { kinds.append("карточки") }
        if titles.contains(where: { $0.hasPrefix("Билеты") }) { kinds.append("билеты") }
        return kinds.joined(separator: ", ")
    }

    private func send() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !asking else { return }
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            error = "Добавь ключ Groq в настройках, чтобы задавать вопросы."
            return
        }
        question = ""
        error = nil
        asking = true
        // Earlier questions go along so follow-ups like «а подробнее?» make sense.
        var history = thread.suffix(2).map { "Предыдущий вопрос: \($0.q)\nОтвет: \($0.a)" }.joined(separator: "\n\n")
        if !history.isEmpty { history += "\n\n" }
        let user = SubjectAsk.request(question: history + q, context: SubjectAsk.context(sources))
        let system = SubjectAsk.system(subject: subjectName)
        Task {
            defer { asking = false }
            do {
                let answer = try await GroqClient(apiKey: key).chat(system: system, user: user)
                thread.append((q, answer))
            } catch {
                self.error = "ИИ не ответил: \(error.localizedDescription)"
                question = q
            }
        }
    }
}
