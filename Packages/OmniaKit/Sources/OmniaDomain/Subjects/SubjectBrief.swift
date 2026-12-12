import Foundation

/// A short spoken answer to "что по физике?": next lesson, open homework, marks and attendance.
public enum SubjectBrief {
    public static func spoken(
        subject: Subject,
        today: LocalDay,
        now: TimeOfDay,
        nextLesson: ResolvedLesson?,
        openTasks: [(title: String, due: LocalDay?)],
        grades: GradeSummary,
        attendance: AttendanceStats?
    ) -> String {
        var parts = [subject.name + "."]
        if let l = nextLesson {
            var s: String
            switch LocalDay.days(from: today, to: l.day) {
            case 0: s = l.time.contains(now) ? "Пара идёт сейчас" : "Следующая пара сегодня в \(l.time.start)"
            case 1: s = "Следующая пара завтра в \(l.time.start)"
            default: s = "Следующая пара: \(l.day.weekday.fullRu.lowercased()), \(l.day.day).\(String(format: "%02d", l.day.month)), в \(l.time.start)"
            }
            if let room = l.occurrence.room, !room.isEmpty { s += ", аудитория \(room)" }
            parts.append(s + ".")
        } else {
            parts.append("Пар в ближайшие две недели нет.")
        }
        let tasks = openTasks.sorted { ($0.due?.dayNumber ?? .max) < ($1.due?.dayNumber ?? .max) }
        if tasks.isEmpty {
            parts.append("Ничего не задано.")
        } else {
            let list = tasks.prefix(3).map { t -> String in
                guard let d = t.due else { return t.title }
                switch LocalDay.days(from: today, to: d) {
                case ..<0: return "\(t.title) (просрочено)"
                case 0: return "\(t.title) (на сегодня)"
                case 1: return "\(t.title) (на завтра)"
                default: return "\(t.title) (к \(d.day).\(String(format: "%02d", d.month)))"
                }
            }
            parts.append("Задано: " + list.joined(separator: "; ") + (tasks.count > 3 ? " и ещё \(tasks.count - 3)." : "."))
        }
        if let avg = grades.averageText, let r = grades.rounded {
            parts.append("Средний \(avg), выходит «\(r)».")
        }
        if let a = attendance, let rate = a.rate {
            var s = "Посещаемость \(Int((rate * 100).rounded()))%"
            if a.absencesLeft() == nil { s += ", ниже нормы" } else if a.absencesLeft() == 0 { s += ", пропускать больше нельзя" }
            parts.append(s + ".")
        }
        return parts.joined(separator: " ")
    }
}
