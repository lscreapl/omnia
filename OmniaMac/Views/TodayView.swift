import SwiftUI
import OmniaDomain

/// The phone's home summary on the Mac: next lesson with its homework, today's lessons,
/// overdue / today / tomorrow tasks.
struct TodayView: View {
    let archive: OmniaArchive

    var body: some View {
        TimelineView(.everyMinute) { context in
            let today = LocalDay(date: context.date)
            let now = TimeOfDay(date: context.date)
            let lessons = archive.activeTimetable.map { archive.lessons(of: $0, from: today, through: today.adding(days: 14)) } ?? []
            let open = archive.tasks.filter { !$0.isDone }
            let digest = TodayDigest.make(
                today: today, now: now, lessonsAhead: lessons,
                openTasks: open.map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) })
            let todays = lessons.filter { $0.day == today && $0.occurrence.status == .scheduled }

            Form {
                if let next = digest.nextLesson {
                    Section("Дальше") {
                        LabeledContent {
                            Text("\(dayLabel(next.day, today: today)), \(next.time.description)")
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: next.subject.colorHex)).frame(width: 8, height: 8)
                                Text(next.subject.name).font(.headline)
                            }
                        }
                        if let room = next.occurrence.room ?? next.subject.defaultRoom { LabeledContent("Аудитория", value: room) }
                        ForEach(digest.homeworkForNext) { Label($0.task.title, systemImage: "book") }
                        let links = archive.links[next.subject.id] ?? []
                        if !links.isEmpty {
                            HStack {
                                ForEach(links) { link in
                                    Link(destination: link.url) { Label(link.title, systemImage: link.symbol) }
                                }
                            }
                        }
                    }
                }
                Section("Пары сегодня") {
                    if todays.isEmpty { Text("Сегодня пар нет").foregroundStyle(.secondary) }
                    ForEach(todays) { l in
                        LabeledContent(l.subject.name, value: l.time.description)
                            .foregroundStyle(l.time.end <= now ? .secondary : .primary)
                    }
                }
                if TomorrowBrief.isTime(now: now, todayLessons: todays) {
                    let brief = TomorrowBrief.make(tomorrow: today.adding(days: 1), lessons: lessons, homework: [])
                    if let line = brief.lessonsLine {
                        Section("Пары завтра") {
                            Text(line).font(.headline)
                            if let first = brief.firstLine { Text(first) }
                            ForEach(brief.changes, id: \.self) { Text($0).foregroundStyle(.orange) }
                            ForEach(brief.bring, id: \.self) { Label($0, systemImage: "bag") }
                        }
                    }
                }
                taskSection("Просрочено", digest.overdue, red: true)
                taskSection("Сегодня", digest.today)
                taskSection("Завтра", digest.tomorrow)
                let weak = archive.subjectsNeedingAttention(today: today)
                if !weak.isEmpty {
                    Section("Требует внимания") {
                        ForEach(weak) { item in
                            LabeledContent {
                                Text(item.reasons.joined(separator: " · ")).foregroundStyle(.secondary)
                            } label: {
                                HStack {
                                    Circle().fill(item.level == .risk ? Color.red : Color.orange).frame(width: 7, height: 7)
                                    Text(item.name)
                                }
                            }
                        }
                    }
                }
                let exams = UpcomingExams.find(open.map { (id: $0.id, title: $0.title, due: $0.due) }, today: today)
                if !exams.isEmpty {
                    Section("Скоро") {
                        ForEach(exams) { e in
                            let tickets = archive.tickets[e.id] ?? []
                            LabeledContent {
                                Text("\(e.countdown) · \(e.dateLabel)")
                            } label: {
                                Text(e.title)
                                if let c = ExamTickets.caption(tickets) { Text("билеты: " + c) }
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .navigationTitle("Сегодня")
    }

    @ViewBuilder
    private func taskSection(_ title: String, _ entries: [TodayDigest.Entry], red: Bool = false) -> some View {
        if !entries.isEmpty {
            Section {
                ForEach(entries) { e in
                    HStack {
                        Image(systemName: "circle").foregroundStyle(red ? Color.red : Color.accentColor)
                        Text(e.task.title)
                        Spacer()
                        if let l = e.lesson { Text(l.subject.displayShort).foregroundStyle(.secondary) }
                    }
                }
            } header: {
                Text(title).foregroundStyle(red ? Color.red : Color.secondary)
            }
        }
    }

    private func dayLabel(_ d: LocalDay, today: LocalDay) -> String {
        switch LocalDay.days(from: today, to: d) {
        case 0: "Сегодня"
        case 1: "Завтра"
        default: "\(d.weekday.fullRu), \(d.day).\(String(format: "%02d", d.month))"
        }
    }
}
