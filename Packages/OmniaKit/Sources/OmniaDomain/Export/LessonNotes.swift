import Foundation

/// A shareable "конспект" of one lesson: what it was, notes, homework, mark, lecture summaries.
public struct LessonNotes: Hashable, Sendable {
    public var subject: String
    public var day: LocalDay
    public var time: String
    public var room: String?
    public var teacher: String?
    public var note: String?
    public var homework: [(title: String, isDone: Bool)]
    public var grade: Int?
    /// Title and summary (or transcript) of each matched recording.
    public var recordings: [(title: String, text: String)]
    public var photoCount: Int

    public init(subject: String, day: LocalDay, time: String, room: String? = nil, teacher: String? = nil,
                note: String? = nil, homework: [(title: String, isDone: Bool)] = [], grade: Int? = nil,
                recordings: [(title: String, text: String)] = [], photoCount: Int = 0) {
        self.subject = subject
        self.day = day
        self.time = time
        self.room = room
        self.teacher = teacher
        self.note = note
        self.homework = homework
        self.grade = grade
        self.recordings = recordings
        self.photoCount = photoCount
    }

    public static func == (a: LessonNotes, b: LessonNotes) -> Bool { a.text == b.text }
    public func hash(into h: inout Hasher) { h.combine(text) }

    /// "Матанализ — пн, 07.12"
    public var title: String {
        "\(subject) — \(day.weekday.shortRu.lowercased()), \(String(format: "%02d.%02d", day.day, day.month))"
    }

    /// "Матанализ_2026-12-07" — safe for a file name.
    public var fileName: String {
        let safe = subject.map { "/\\:?*\"<>|".contains($0) ? "_" : $0 }
        return String(safe) + String(format: "_%04d-%02d-%02d", day.year, day.month, day.day)
    }

    /// Header details under the title: "09:00–10:30 · ауд. 204 · Иванова И. И."
    public var subtitle: String {
        [time, room.flatMap { $0.isEmpty ? nil : "ауд. \($0)" }, teacher.flatMap { $0.isEmpty ? nil : $0 }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// Body sections in order; empty ones are left out.
    public var sections: [(heading: String, body: String)] {
        var out: [(String, String)] = []
        if let note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.append(("Заметка", note)) }
        if !homework.isEmpty {
            out.append(("Домашка", homework.map { "\($0.isDone ? "☑" : "☐") \($0.title)" }.joined(separator: "\n")))
        }
        if let grade { out.append(("Оценка", "\(grade)")) }
        for r in recordings where !r.text.isEmpty { out.append(("Запись: \(r.title)", r.text)) }
        if photoCount > 0 { out.append(("Фото", RussianPlural.count(photoCount, "снимок", "снимка", "снимков"))) }
        return out
    }

    /// Plain text version, for messengers and notes apps.
    public var text: String {
        var parts = [title]
        if !subtitle.isEmpty { parts.append(subtitle) }
        for s in sections { parts.append("\n\(s.heading)\n\(s.body)") }
        return parts.joined(separator: "\n")
    }

    public var isEmpty: Bool { sections.isEmpty }
}
