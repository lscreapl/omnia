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

    public init(id: UUID = UUID(), number: Int, title: String, state: State = .new) {
        self.id = id
        self.number = number
        self.title = title
        self.state = state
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
