import Foundation

/// Exam questions ("билеты") and how well each is known.
public struct ExamTicket: Codable, Hashable, Sendable, Identifiable {
    public enum State: String, Codable, Sendable, CaseIterable {
        case new, review, known

        public var titleRu: String {
            switch self {
            case .new: "Не учил"
            case .review: "Повторить"
            case .known: "Знаю"
            }
        }
    }

    public var id: UUID
    public var number: Int
    public var title: String
    public var state: State
    /// A short answer outline (from AI or typed in); nil until there is one.
    public var answer: String?

    public init(id: UUID = UUID(), number: Int, title: String, state: State = .new, answer: String? = nil) {
        self.id = id
        self.number = number
        self.title = title
        self.state = state
        self.answer = answer
    }
}

public enum ExamTickets {
    /// Numbered tickets from a pasted list (one per line, numbering and bullets removed).
    public static func make(from text: String, startingAt first: Int = 1) -> [ExamTicket] {
        Subtasks.split(text).enumerated().map { ExamTicket(number: first + $0.offset, title: $0.element) }
    }

    /// (known, total), or nil without tickets.
    public static func progress(_ tickets: [ExamTicket]) -> (known: Int, total: Int)? {
        tickets.isEmpty ? nil : (tickets.filter { $0.state == .known }.count, tickets.count)
    }

    /// "выучено 12 из 40 · повторить 5"
    public static func caption(_ tickets: [ExamTicket]) -> String? {
        guard let p = progress(tickets) else { return nil }
        let review = tickets.filter { $0.state == .review }.count
        return "выучено \(p.known) из \(p.total)" + (review > 0 ? " · повторить \(review)" : "")
    }

    /// The next ticket to drill: unlearned first, then "повторить", never the one just shown
    /// (unless it is the only one left). `seed` picks among equals so the order feels random.
    public static func next(_ tickets: [ExamTicket], after current: UUID?, seed: Int) -> ExamTicket? {
        for state in [ExamTicket.State.new, .review] {
            var pool = tickets.filter { $0.state == state }
            if pool.count > 1, let current { pool.removeAll { $0.id == current } }
            if !pool.isEmpty { return pool[abs(seed) % pool.count] }
        }
        return nil
    }

    /// Tickets a day needs to cover to know everything by the exam (at least 1 while any remain).
    public static func perDay(_ tickets: [ExamTicket], today: LocalDay, examDay: LocalDay) -> Int? {
        let left = tickets.filter { $0.state != .known }.count
        guard left > 0 else { return nil }
        let days = max(1, LocalDay.days(from: today, to: examDay))
        return Int((Double(left) / Double(days)).rounded(.up))
    }
}

extension ExamTickets {
    /// Morning-reminder lines for the days before an exam: "Билеты «Зачёт»: 5 на сегодня".
    /// The pace is recomputed for each day as if nothing more were learned, so it never under-promises.
    public static func morningLines(examTitle: String, tickets: [ExamTicket], examDay: LocalDay,
                                    today: LocalDay, days: Int = 7) -> [LocalDay: String] {
        var out: [LocalDay: String] = [:]
        let name = examTitle.count > 28 ? String(examTitle.prefix(27)) + "…" : examTitle
        for offset in 0..<days {
            let day = today.adding(days: offset)
            guard day < examDay, let pace = perDay(tickets, today: day, examDay: examDay) else { continue }
            out[day] = "Билеты «\(name)»: \(pace) на сегодня"
        }
        return out
    }
}

extension ExamTickets {
    /// The soonest exam that still has tickets to learn, for a "free window" suggestion.
    public static func drillCandidate(_ exams: [UpcomingExams.Entry],
                                      tickets: (UUID) -> [ExamTicket]) -> (exam: UpcomingExams.Entry, left: Int)? {
        for e in exams.sorted(by: { $0.day < $1.day }) {
            let left = tickets(e.id).filter { $0.state != .known }.count
            if left > 0 { return (e, left) }
        }
        return nil
    }
}

/// Short answer outlines for tickets, written by an AI and parsed back.
public enum TicketAnswers {
    /// Tickets per request, so each answer stays complete.
    public static let batchSize = 8

    public static func system(examTitle: String, subject: String?) -> String {
        let topic = [examTitle, subject].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return """
        Ты помогаешь студенту готовиться к экзамену (\(topic)). Для каждого вопроса напиши краткий план ответа \
        на русском: 3–6 строк, только главное — определения, формулы, ключевые факты, даты. Без вступлений и выводов.
        Формат строго такой, для каждого вопроса по порядку:
        ### <номер вопроса>
        <ответ>
        """
    }

    public static func request(_ tickets: [ExamTicket]) -> String {
        tickets.map { "\($0.number). \($0.title)" }.joined(separator: "\n")
    }

    /// Answers by ticket number from "### N" blocks (also tolerates "**N.**" or "Билет N" headings).
    public static func parse(_ text: String) -> [Int: String] {
        var result: [Int: String] = [:]
        var current: Int?
        var lines: [String] = []
        func flush() {
            guard let n = current else { return }
            let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty { result[n] = body }
        }
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let n = heading(String(raw)) {
                flush()
                current = n
                lines = []
            } else if current != nil {
                lines.append(String(raw))
            }
        }
        flush()
        return result
    }

    static func heading(_ line: String) -> Int? {
        var s = line.trimmingCharacters(in: .whitespaces)
        guard s.hasPrefix("#") || s.hasPrefix("**") || s.lowercased().hasPrefix("билет") || s.lowercased().hasPrefix("вопрос") else { return nil }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "#* "))
        for word in ["Билет", "билет", "Вопрос", "вопрос", "№"] where s.hasPrefix(word) {
            s = String(s.dropFirst(word.count)).trimmingCharacters(in: .whitespaces)
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "№ "))
        let digits = s.prefix { $0.isNumber }
        guard !digits.isEmpty, let n = Int(digits) else { return nil }
        let rest = s.dropFirst(digits.count).trimmingCharacters(in: CharacterSet(charactersIn: ".):*# "))
        // "### 3" or "**3.**" — a heading; "3. Something long" inside an answer is a list item.
        return rest.isEmpty || line.trimmingCharacters(in: .whitespaces).hasPrefix("#") ? n : nil
    }

    /// Fills answers into the tickets they belong to; existing answers are kept.
    public static func apply(_ answers: [Int: String], to tickets: [ExamTicket]) -> [ExamTicket] {
        tickets.map { t in
            var t = t
            if t.answer?.isEmpty ?? true, let a = answers[t.number] { t.answer = a }
            return t
        }
    }

    /// Flashcards (question → answer) for answered tickets whose question is not already a card.
    public static func flashcards(_ tickets: [ExamTicket], existing: [Flashcard]) -> [Flashcard] {
        let fronts = Set(existing.map { $0.front.lowercased() })
        return tickets.compactMap { t in
            guard let a = t.answer, !a.isEmpty, !fronts.contains(t.title.lowercased()) else { return nil }
            return Flashcard(front: t.title, back: a)
        }
    }
}

/// "Ответить вслух": an AI examiner compares a spoken answer with the ticket.
public enum TicketCheck {
    public struct Verdict: Hashable, Sendable {
        /// 2…5, or nil when the reply had no mark.
        public var mark: Int?
        /// Short feedback without the mark line.
        public var feedback: String

        /// How the drill should mark the ticket: 5 and 4 → known, otherwise review.
        public var suggestedState: ExamTicket.State? {
            mark.map { $0 >= 4 ? .known : .review }
        }
    }

    public static let system = """
    Ты экзаменатор в университете. Студент ответил на билет устно (текст распознан из речи, \
    возможны ошибки распознавания — не придирайся к ним). Сравни ответ с вопросом и планом ответа, если он есть.
    Ответь строго в формате:
    Оценка: <2, 3, 4 или 5>
    <2–4 коротких строки: что сказано верно, что упущено или неверно>
    """

    public static func request(ticket: ExamTicket, transcript: String) -> String {
        var s = "Билет \(ticket.number): \(ticket.title)\n"
        if let a = ticket.answer, !a.isEmpty { s += "\nПлан ответа:\n\(a)\n" }
        s += "\nОтвет студента:\n\(transcript)"
        return s
    }

    public static func parse(_ reply: String) -> Verdict {
        var mark: Int?
        var rest: [String] = []
        for raw in reply.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let plain = line.trimmingCharacters(in: CharacterSet(charactersIn: "*#_ "))
            if mark == nil, plain.lowercased().hasPrefix("оценка") {
                mark = plain.first { ("2"..."5").contains($0) }.flatMap { Int(String($0)) }
                continue
            }
            rest.append(line)
        }
        let feedback = rest.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return Verdict(mark: mark, feedback: feedback)
    }
}
