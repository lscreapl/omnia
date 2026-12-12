import Foundation

/// "Спросить по предмету": a question answered by AI from the student's own material
/// (lesson notes, lecture summaries, flashcards, exam ticket outlines).
public enum SubjectAsk {
    public struct Source: Hashable, Sendable {
        /// "Пара 12.11", "Запись: Лекция 5", "Карточки", "Билеты: Экзамен"
        public var title: String
        public var text: String

        public init(title: String, text: String) {
            self.title = title
            self.text = text
        }
    }

    /// Material budget per request (characters), so the prompt stays within the model's context.
    public static let defaultLimit = 24_000
    /// One source never takes more than this, so a long transcript can't crowd out the rest.
    public static let perSourceLimit = 6_000

    public static func system(subject: String) -> String {
        """
        Ты помощник студента по предмету «\(subject)». Отвечай на русском, кратко и по делу, \
        опираясь прежде всего на материалы студента ниже (заметки с пар, записи лекций, карточки, билеты). \
        Если в материалах ответа нет, так и скажи одной фразой и ответь из общих знаний, пометив это «(не из конспектов)». \
        Когда опираешься на материал, укажи в скобках, откуда: например (пара 12.11) или (запись «Лекция 5»).
        """
    }

    /// Sources in the given order (put the most relevant/newest first), trimmed to fit `limit`.
    public static func context(_ sources: [Source], limit: Int = defaultLimit) -> String {
        var parts: [String] = []
        var used = 0
        for s in sources {
            let text = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let room = min(perSourceLimit, limit - used - s.title.count - 8)
            guard room > 200 else { break }
            let body = text.count > room ? String(text.prefix(room)) + "…" : text
            parts.append("## \(s.title)\n\(body)")
            used += body.count + s.title.count + 8
        }
        return parts.joined(separator: "\n\n")
    }

    public static func request(question: String, context: String) -> String {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !context.isEmpty else { return "Материалов пока нет.\n\nВопрос: \(q)" }
        return "Материалы студента:\n\n\(context)\n\nВопрос: \(q)"
    }

    /// Cards as "вопрос — ответ" lines.
    public static func cardsText(_ cards: [Flashcard]) -> String {
        cards.map { "\($0.front) — \($0.back)" }.joined(separator: "\n")
    }

    /// Tickets with outlines as "N. вопрос: ответ".
    public static func ticketsText(_ tickets: [ExamTicket]) -> String {
        tickets.map { t in
            "\(t.number). \(t.title)" + ((t.answer?.isEmpty ?? true) ? "" : ":\n\(t.answer!)")
        }.joined(separator: "\n")
    }
}

public extension OmniaArchive {
    /// A subject's material for AI questions (as on the phone): lesson notes newest first,
    /// matching lecture recordings, flashcards and ticket outlines of exams for this subject.
    func askSources(subjectID: UUID, today: LocalDay, daysBack: Int = 180) -> [SubjectAsk.Source] {
        guard let tt = activeTimetable else { return [] }
        let past = lessons(of: tt, from: today.adding(days: -daysBack), through: today)
            .filter { $0.subject.id == subjectID }
            .sorted { ($0.day, $0.time.start) > ($1.day, $1.time.start) }
        var sources: [SubjectAsk.Source] = []
        for l in past {
            if let note = l.occurrence.note, !note.isEmpty {
                sources.append(.init(title: "Пара \(l.day.day).\(String(format: "%02d", l.day.month))", text: note))
            }
        }
        for rec in recordings.sorted(by: { $0.createdAt > $1.createdAt }) {
            let start = rec.createdAt.addingTimeInterval(-rec.duration)
            guard past.contains(where: { LectureMatcher.matches(start: start, end: rec.createdAt, lesson: $0) }),
                  let text = rec.summary ?? rec.transcript else { continue }
            sources.append(.init(title: "Запись «\(rec.title)»", text: text))
        }
        let subjectCards = cards[subjectID] ?? []
        if !subjectCards.isEmpty { sources.append(.init(title: "Карточки", text: SubjectAsk.cardsText(subjectCards))) }
        for exam in tasks where exam.subjectID == subjectID {
            let list = tickets[exam.id] ?? []
            if !list.isEmpty { sources.append(.init(title: "Билеты: \(exam.title)", text: SubjectAsk.ticketsText(list))) }
        }
        return sources
    }
}
