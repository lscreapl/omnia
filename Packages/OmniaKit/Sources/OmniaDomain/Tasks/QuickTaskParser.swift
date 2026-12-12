import Foundation

/// Understands a typed or dictated task: "Решить №5 по физике к пятнице", "Китайский: иероглифы",
/// "Купить тетрадь завтра". Finds the due day and the subject; the date phrase is cut from the title.
public struct QuickTask: Hashable, Sendable {
    public var title: String
    public var due: LocalDay?
    public var subjectID: UUID?

    /// A subject without an explicit date means "for the next lesson of that subject".
    public var wantsNextLesson: Bool { subjectID != nil && due == nil }
}

public enum QuickTaskParser {
    public static func parse(_ text: String, today: LocalDay, subjects: [Subject] = []) -> QuickTask {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var due: LocalDay?

        // Find one date phrase; remove it (with a leading preposition) from the title.
        var i = 0
        while i < words.count, due == nil {
            let w = norm(words[i])
            var used = 0
            if let d = relative[w] {
                due = today.adding(days: d); used = 1
            } else if w == "через", i + 1 < words.count {
                let n2 = norm(words[i + 1])
                if n2 == "неделю" { due = today.adding(days: 7); used = 2 }
                else if let n = Int(n2) ?? numberWords[n2], i + 2 < words.count, norm(words[i + 2]).hasPrefix("д") {
                    due = today.adding(days: n); used = 3
                }
            } else if let wd = weekdayForms[w] {
                due = next(wd, after: today); used = 1
            } else if let d = numericDate(w, today: today) {
                due = d; used = 1
            } else if let day = Int(w), (1...31).contains(day), i + 1 < words.count, let m = months[norm(words[i + 1])] {
                due = upcoming(day: day, month: m, today: today); used = 2
            }
            if used > 0 {
                var start = i
                if start > 0, prepositions.contains(norm(words[start - 1])) { start -= 1 }
                words.removeSubrange(start..<(i + used))
                break
            }
            i += 1
        }

        var title = words.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;—-"))
        let subject = match(subject: title, in: subjects)
        // "Физика: решить №5" → "Решить №5" (the subject is shown separately).
        if let s = subject, let colon = title.firstIndex(of: ":") {
            let head = norm(String(title[..<colon]))
            if [s.name, s.shortName ?? ""].map(norm).contains(head) {
                title = String(title[title.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        if let f = title.first, f.isLowercase { title = f.uppercased() + title.dropFirst() }
        return QuickTask(title: title.isEmpty ? text.trimmingCharacters(in: .whitespaces) : title,
                         due: due, subjectID: subject?.id)
    }

    /// Subject mentioned in the text: full name, short name, or a declined form ("по физике").
    public static func match(subject text: String, in subjects: [Subject]) -> Subject? {
        let t = norm(text)
        let tokens = Set(t.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        for s in subjects where t.contains(norm(s.name)) { return s }
        for s in subjects {
            if let short = s.shortName.map(norm), !short.isEmpty, tokens.contains(short) { return s }
        }
        let hits = subjects.filter { s in
            guard let first = norm(s.name).split(separator: " ").first else { return false }
            let st = stem(String(first))
            return st.count >= 4 && tokens.contains { $0.hasPrefix(st) && $0.count <= first.count + 3 }
        }
        return hits.count == 1 ? hits[0] : nil
    }

    static func stem(_ w: String) -> String {
        var s = w
        while let last = s.last, "аяоеёиыуюйь".contains(last), s.count > 3 { s.removeLast() }
        return s
    }

    static func norm(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "ё", with: "е").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:!?"))
    }

    static func next(_ wd: Weekday, after today: LocalDay) -> LocalDay {
        var d = today.adding(days: 1)
        while d.weekday != wd { d = d.adding(days: 1) }
        return d
    }

    static func numericDate(_ w: String, today: LocalDay) -> LocalDay? {
        let parts = w.split(separator: ".").map(String.init)
        guard parts.count == 2 || parts.count == 3, let d = Int(parts[0]), let m = Int(parts[1]),
              (1...31).contains(d), (1...12).contains(m) else { return nil }
        if parts.count == 3, var y = Int(parts[2]) {
            if y < 100 { y += 2000 }
            return LocalDay(year: y, month: m, day: d)
        }
        return upcoming(day: d, month: m, today: today)
    }

    /// This year's date, or next year's if it already passed more than a month ago.
    static func upcoming(day: Int, month: Int, today: LocalDay) -> LocalDay {
        let thisYear = LocalDay(year: today.year, month: month, day: day)
        return LocalDay.days(from: today, to: thisYear) < -31 ? LocalDay(year: today.year + 1, month: month, day: day) : thisYear
    }

    static let prepositions: Set<String> = ["к", "ко", "до", "в", "во", "на", "с", "со"]
    static let relative: [String: Int] = ["сегодня": 0, "завтра": 1, "послезавтра": 2]
    static let numberWords: [String: Int] = ["день": 1, "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5, "шесть": 6, "неделю": 7]
    static let weekdayForms: [String: Weekday] = [
        "понедельник": .monday, "понедельника": .monday, "понедельнику": .monday, "пн": .monday,
        "вторник": .tuesday, "вторника": .tuesday, "вторнику": .tuesday, "вт": .tuesday,
        "среду": .wednesday, "среды": .wednesday, "среде": .wednesday, "среда": .wednesday, "ср": .wednesday,
        "четверг": .thursday, "четверга": .thursday, "четвергу": .thursday, "чт": .thursday,
        "пятницу": .friday, "пятницы": .friday, "пятнице": .friday, "пятница": .friday, "пт": .friday,
        "субботу": .saturday, "субботы": .saturday, "субботе": .saturday, "суббота": .saturday, "сб": .saturday,
        "воскресенье": .sunday, "воскресенья": .sunday, "воскресенью": .sunday, "вс": .sunday,
    ]
    static let months: [String: Int] = [
        "января": 1, "февраля": 2, "марта": 3, "апреля": 4, "мая": 5, "июня": 6,
        "июля": 7, "августа": 8, "сентября": 9, "октября": 10, "ноября": 11, "декабря": 12,
    ]
}
