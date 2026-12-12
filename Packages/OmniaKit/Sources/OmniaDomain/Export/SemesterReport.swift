import Foundation

/// "Итоги семестра": attendance, marks, done tasks and focus time per subject, plus a few highlights.
public struct SemesterReport: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public var subjectID: UUID
        public var name: String
        /// Attended share of marked lessons, 0…100 (nil when nothing is marked).
        public var attendancePercent: Int?
        public var absent: Int
        public var grades: GradeSummary
        public var tasksDone: Int
        public var focusMinutes: Int

        public var id: UUID { subjectID }

        /// "посещаемость 92% · средний 4,5 → 5 · задач 6 · фокус 3 ч 20 мин"
        public var caption: String {
            var parts: [String] = []
            if let p = attendancePercent { parts.append("посещаемость \(p)%") }
            if let avg = grades.averageText, let r = grades.rounded { parts.append("средний \(avg) → \(r)") }
            if tasksDone > 0 { parts.append("задач \(tasksDone)") }
            if focusMinutes > 0 { parts.append("фокус \(SemesterReport.duration(focusMinutes))") }
            return parts.isEmpty ? "пока пусто" : parts.joined(separator: " · ")
        }

        var isEmpty: Bool { attendancePercent == nil && grades.count == 0 && tasksDone == 0 && focusMinutes == 0 }
    }

    public var title: String
    public var from: LocalDay
    public var through: LocalDay
    public var rows: [Row]
    public var lessonsAttended: Int
    public var lessonsMarked: Int
    public var tasksDone: Int
    public var focusMinutes: Int
    public var grades: GradeSummary

    public init(title: String, from: LocalDay, through: LocalDay, rows: [Row], lessonsAttended: Int, lessonsMarked: Int,
                tasksDone: Int, focusMinutes: Int, grades: GradeSummary) {
        self.title = title
        self.from = from
        self.through = through
        self.rows = rows
        self.lessonsAttended = lessonsAttended
        self.lessonsMarked = lessonsMarked
        self.tasksDone = tasksDone
        self.focusMinutes = focusMinutes
        self.grades = grades
    }

    public var attendancePercent: Int? {
        lessonsMarked == 0 ? nil : Int((Double(lessonsAttended) / Double(lessonsMarked) * 100).rounded())
    }

    /// Short facts worth bragging about (or fixing), at most four.
    public var highlights: [String] {
        var out: [String] = []
        let graded = rows.filter { $0.grades.average != nil }
        if graded.count >= 2, let best = graded.max(by: { ($0.grades.average!, $1.name) < ($1.grades.average!, $0.name) }),
           let avg = best.grades.averageText {
            out.append("Лучше всего: \(best.name) (средний \(avg))")
        }
        if let most = rows.filter({ $0.focusMinutes > 0 }).max(by: { ($0.focusMinutes, $1.name) < ($1.focusMinutes, $0.name) }) {
            out.append("Больше всего фокуса: \(most.name), \(SemesterReport.duration(most.focusMinutes))")
        }
        let perfect = rows.filter { $0.attendancePercent == 100 }.map(\.name).sorted()
        if !perfect.isEmpty { out.append("Без пропусков: \(perfect.prefix(3).joined(separator: ", "))") }
        let weak = rows.filter { ($0.grades.rounded ?? 5) <= 3 || ($0.attendancePercent ?? 100) < 70 }.map(\.name).sorted()
        if !weak.isEmpty { out.append("Подтянуть: \(weak.prefix(3).joined(separator: ", "))") }
        return Array(out.prefix(4))
    }

    /// Totals as one line: "Пары: 84 из 92 (91%) · Задач: 37 · Фокус: 18 ч · Средний: 4,3".
    public var summaryLine: String {
        var parts: [String] = []
        if let p = attendancePercent { parts.append("Пары: \(lessonsAttended) из \(lessonsMarked) (\(p)%)") }
        parts.append("Задач: \(tasksDone)")
        if focusMinutes > 0 { parts.append("Фокус: \(SemesterReport.duration(focusMinutes))") }
        if let avg = grades.averageText { parts.append("Средний: \(avg)") }
        return parts.joined(separator: " · ")
    }

    /// Plain text to share.
    public var text: String {
        var lines = ["\(title)", "\(SemesterReport.dateText(from)) – \(SemesterReport.dateText(through))", "", summaryLine]
        if !highlights.isEmpty { lines.append(""); lines += highlights.map { "• \($0)" } }
        if !rows.isEmpty {
            lines.append("")
            lines += rows.map { "\($0.name): \($0.caption)" }
        }
        return lines.joined(separator: "\n")
    }

    /// "01.09.2026"
    public static func dateText(_ d: LocalDay) -> String {
        let c = d.components
        return String(format: "%02d.%02d.%04d", c.day, c.month, c.year)
    }

    /// "45 мин", "3 ч", "3 ч 20 мин".
    public static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) мин" }
        return m == 0 ? "\(h) ч" : "\(h) ч \(m) мин"
    }

    /// Builds the report from raw pieces.
    public static func make(
        title: String,
        subjects: [Subject],
        lessons: [ResolvedLesson],
        attendance: [UUID: AttendanceStatus],
        grades: [Grade],
        tasks: [(subjectID: UUID?, completedOn: LocalDay?)],
        focus: [FocusSession],
        from: LocalDay,
        through: LocalDay,
        calendar: Calendar = .current
    ) -> SemesterReport {
        let stats = Dictionary(AttendanceStats.compute(lessons: lessons.filter { $0.day >= from }, marks: attendance, today: through)
            .map { ($0.subjectID, $0) }, uniquingKeysWith: { a, _ in a })
        let inRange = Grade.between(grades, from: from, through: through)
        var done: [UUID: Int] = [:]
        var doneTotal = 0
        for t in tasks {
            guard let d = t.completedOn, d >= from, d <= through else { continue }
            doneTotal += 1
            if let sid = t.subjectID { done[sid, default: 0] += 1 }
        }
        var focused: [UUID: Int] = [:]
        var focusTotal = 0
        for f in focus {
            guard let m = f.minutes, m > 0 else { continue }
            let d = LocalDay(date: f.start, calendar: calendar)
            guard d >= from, d <= through else { continue }
            focusTotal += m
            if let sid = f.subjectID { focused[sid, default: 0] += m }
        }
        var attended = 0, marked = 0
        let rows = subjects.map { s -> Row in
            let st = stats[s.id]
            if let st { attended += st.present + st.late; marked += st.present + st.late + st.absent }
            return Row(subjectID: s.id, name: s.displayShort,
                       attendancePercent: st?.rate.map { Int(($0 * 100).rounded()) },
                       absent: st?.absent ?? 0,
                       grades: GradeSummary(inRange.filter { $0.subjectID == s.id }),
                       tasksDone: done[s.id] ?? 0, focusMinutes: focused[s.id] ?? 0)
        }
        .filter { !$0.isEmpty }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        return SemesterReport(title: title, from: from, through: through, rows: rows,
                              lessonsAttended: attended, lessonsMarked: marked, tasksDone: doneTotal,
                              focusMinutes: focusTotal, grades: GradeSummary(inRange))
    }
}

extension OmniaArchive {
    /// The active timetable's report from its semester start (or the last 120 days) through `today`.
    public func semesterReport(today: LocalDay, calendar: Calendar = .current) -> SemesterReport? {
        guard let tt = activeTimetable else { return nil }
        let start = tt.mode.semester?.start ?? today.adding(days: -120)
        let end = min(today, tt.mode.semester?.end ?? today)
        let marks = Dictionary(attendance.map { ($0.occurrenceID, $0.status) }, uniquingKeysWith: { a, _ in a })
        return SemesterReport.make(
            title: "Итоги: \(tt.name)", subjects: tt.subjects,
            lessons: lessons(of: tt, from: start, through: end), attendance: marks, grades: grades,
            tasks: tasks.map { ($0.subjectID, $0.completedAt.map { LocalDay(date: $0, calendar: calendar) }) },
            focus: focus, from: start, through: end, calendar: calendar)
    }
}
