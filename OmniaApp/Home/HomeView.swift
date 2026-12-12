import SwiftUI
import SwiftData
import OmniaData
import OmniaDomain

/// Two-column grid of enabled mini-apps, with a cross-module "today" summary on top.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(ScheduleModel.self) private var schedule
    @Query(filter: #Predicate<TaskRecord> { !$0.isDone }) private var openTasks: [TaskRecord]
    @Query(filter: #Predicate<InboxRecord> { !$0.isArchived }) private var inbox: [InboxRecord]
    @Query(filter: #Predicate<TaskRecord> { $0.isDone }) private var doneTasks: [TaskRecord]
    @State private var showModules = false
    @State private var query = ""
    @State private var showQuickAdd = false
    @State private var showFocus = false
    private let focus = FocusModel.shared
    private let weather = WeatherModel.shared

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        Group {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                dashboard
            } else {
                SearchResultsView(query: query)
            }
        }
        .searchable(text: $query, prompt: "Задачи, заметки, записи, предметы")
        .navigationTitle("Omnia")
        .toolbar {
            if app.modules.isEnabled(.tasks) || app.modules.isEnabled(.inbox) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Добавить", systemImage: "plus") { showQuickAdd = true }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Фокус 25 мин", systemImage: "timer") {
                        focus.start(title: "Учёба", minutes: 25)
                        showFocus = true
                    }
                    NavigationLink {
                        StudyProgressView()
                    } label: {
                        Label("Прогресс", systemImage: "chart.bar")
                    }
                    if app.modules.isEnabled(.schedule) {
                        NavigationLink {
                            GradesOverviewView()
                        } label: {
                            Label("Оценки", systemImage: "graduationcap")
                        }
                        NavigationLink {
                            SemesterReportView()
                        } label: {
                            Label("Итоги семестра", systemImage: "doc.text.magnifyingglass")
                        }
                    }
                    Button("Модули", systemImage: "square.grid.2x2") { showModules = true }
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Настройки", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showModules) {
            ModulesSettingsView()
        }
        .sheet(isPresented: $showFocus) {
            FocusSheet()
        }
        .sheet(isPresented: $showQuickAdd) {
            QuickAddSheet(kind: app.modules.isEnabled(.tasks) ? .task : .note)
        }
    }

    /// Evening look at tomorrow, once today's lessons are over.
    private func tomorrowBrief(now: Date, digest: TodayDigest) -> TomorrowBrief? {
        let today = LocalDay(date: now)
        guard TomorrowBrief.isTime(now: TimeOfDay(date: now), todayLessons: schedule.lessons(from: today, through: today)) else {
            return nil
        }
        let tomorrow = today.adding(days: 1)
        let brief = TomorrowBrief.make(tomorrow: tomorrow, lessons: schedule.lessons(from: tomorrow, through: tomorrow),
                                       homework: digest.tomorrow.map(\.task.title))
        return brief.isEmpty ? nil : brief
    }

    private var dashboard: some View {
        TimelineView(.everyMinute) { context in
            let digest = makeDigest(now: context.date)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let session = focus.active {
                        FocusCard(session: session, now: context.date) { showFocus = true }
                    }
                    if app.modules.isEnabled(.schedule) {
                        NextLessonCard(digest: digest, weather: departureWarning(for: digest, now: context.date))
                    }
                    if app.modules.isEnabled(.schedule), focus.active == nil,
                       let window = FreeWindow.current(today: LocalDay(date: context.date), now: TimeOfDay(date: context.date),
                                                       lessons: schedule.lessons(from: LocalDay(date: context.date), through: LocalDay(date: context.date))) {
                        FreeWindowCard(window: window, homework: digest.nextLesson?.id == window.next.id ? digest.homeworkForNext.first?.task : nil,
                                       drill: ticketDrill(today: LocalDay(date: context.date))) {
                            showFocus = true
                        }
                    }
                    if app.modules.isEnabled(.schedule), let lesson = unmarkedLesson(now: context.date) {
                        AttendancePromptCard(lesson: lesson)
                    }
                    if app.modules.isEnabled(.schedule), let brief = tomorrowBrief(now: context.date, digest: digest) {
                        TomorrowCard(brief: brief)
                    }
                    if app.modules.isEnabled(.tasks),
                       digest.urgent.contains(where: { e in !digest.homeworkForNext.contains { $0.id == e.id } }) {
                        UrgentTasksCard(digest: digest, today: LocalDay(date: context.date), tasks: openTasks)
                    }
                    if app.modules.isEnabled(.tasks) {
                        let exams = UpcomingExams.find(openTasks.map { (id: $0.id, title: $0.title, due: $0.due) },
                                                       today: LocalDay(date: context.date))
                        if !exams.isEmpty {
                            let all = (openTasks + doneTasks).map { (title: $0.title, isDone: $0.isDone) }
                            ExamsCard(exams: exams, progress: { ExamPrepPlanner.progress(examTitle: $0.title, tasks: all) })
                        }
                    }
                    if app.modules.isEnabled(.schedule) {
                        let due = dueFlashcards(today: LocalDay(date: context.date))
                        if !due.isEmpty { FlashcardsDueCard(items: due) }
                    }
                    if app.modules.isEnabled(.schedule) {
                        let weak = subjectsNeedingAttention(today: LocalDay(date: context.date))
                        if !weak.isEmpty { SubjectHealthCard(items: weak) }
                    }
                    if let review = weekReview(now: context.date) {
                        WeekReviewCard(review: review)
                    }
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(app.modules.enabled) { module in
                            NavigationLink(value: module) {
                                ModuleTile(module: module, caption: caption(for: module, digest: digest, now: context.date))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if app.modules.enabled.isEmpty {
                        ContentUnavailableView("Все модули выключены", systemImage: "square.grid.2x2",
                                               description: Text("Включи нужные в разделе «Модули»."))
                    }
                }
                .padding()
                .animation(.default, value: digest)
            }
        }
    }

    private func makeDigest(now: Date) -> TodayDigest {
        let today = LocalDay(date: now)
        let lessons = app.modules.isEnabled(.schedule) ? schedule.lessons(from: today, through: today.adding(days: 14)) : []
        let items = openTasks.map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) }
        var subjects: [UUID: UUID] = [:]
        for t in openTasks { if let s = t.subjectID { subjects[t.id] = s } }
        return TodayDigest.make(today: today, now: TimeOfDay(date: now), lessonsAhead: lessons, openTasks: items,
                                subjectOf: subjects, lookup: { schedule.lesson(id: $0, around: $1) })
    }

    /// The soonest exam (within 3 weeks) with tickets left to learn.
    private func ticketDrill(today: LocalDay) -> (exam: UpcomingExams.Entry, left: Int)? {
        let exams = UpcomingExams.find(openTasks.map { (id: $0.id, title: $0.title, due: $0.due) },
                                       today: today, horizon: 21, limit: 5)
        return ExamTickets.drillCandidate(exams) { ExamTicketStore.shared.tickets(for: $0) }
    }

    /// Subjects with flashcards due today, most first.
    private func dueFlashcards(today: LocalDay) -> [(subject: Subject, count: Int)] {
        let store = FlashcardStore.shared
        guard !store.cards.isEmpty else { return [] }
        return (schedule.active?.subjects ?? [])
            .map { (subject: $0, count: Flashcards.session(store.cards(subjectID: $0.id), today: today, limit: 999).count) }
            .filter { $0.count > 0 }
            .sorted { ($0.count, $1.subject.name) > ($1.count, $0.subject.name) }
    }

    /// Subjects with low attendance, weak marks or overdue homework.
    private func subjectsNeedingAttention(today: LocalDay) -> [SubjectHealth] {
        guard let subjects = schedule.active?.subjects, !subjects.isEmpty else { return [] }
        let stats = Dictionary(schedule.attendanceStats(through: today).map { ($0.subjectID, $0) }, uniquingKeysWith: { a, _ in a })
        var overdue: [UUID: Int] = [:]
        for t in openTasks {
            if let sid = t.subjectID, let due = t.due, due < today { overdue[sid, default: 0] += 1 }
        }
        let all = subjects.map {
            SubjectHealth.assess(subjectID: $0.id, name: $0.displayShort, attendance: stats[$0.id],
                                 grades: GradeStore.shared.summary(subjectID: $0.id), overdue: overdue[$0.id] ?? 0)
        }
        return SubjectHealth.needingAttention(all)
    }

    /// Weekend look back at the past week and ahead at the next one.
    private func weekReview(now: Date) -> WeekReview? {
        let today = LocalDay(date: now)
        guard WeekReview.isShown(on: today),
              app.modules.isEnabled(.schedule) || app.modules.isEnabled(.tasks) else { return nil }
        let useSchedule = app.modules.isEnabled(.schedule)
        let past = useSchedule ? schedule.lessons(from: today.adding(days: -6), through: today) : []
        let ahead = useSchedule ? schedule.lessons(from: today, through: today.adding(days: 9)) : []
        let useTasks = app.modules.isEnabled(.tasks)
        let review = WeekReview.make(
            today: today, pastLessons: past, marks: schedule.marks, upcomingLessons: ahead,
            completedAt: useTasks ? doneTasks.compactMap { $0.completedAt.map { LocalDay(date: $0) } } : [],
            openDue: useTasks ? openTasks.compactMap(\.due) : [],
            atRisk: useSchedule ? schedule.attendanceStats(through: today)
                .filter { $0.absencesLeft() == nil && $0.rate != nil }
                .compactMap { schedule.active?.subject(id: $0.subjectID)?.displayShort } : [],
            focusMinutes: focus.totalThisWeek(now: now))
        var r = review
        if useSchedule { r.grades = GradeStore.shared.thisWeek(today: today) }
        return r.tasksDone + r.attended + r.missed + r.nextWeekLessons + r.nextWeekDue + r.atRisk.count + r.focusMinutes + r.grades.count > 0 ? r : nil
    }

    /// The latest lesson that ended today and has no attendance mark yet.
    /// Only for people who track attendance at all (at least one mark exists).
    private func unmarkedLesson(now: Date) -> ResolvedLesson? {
        guard !schedule.marks.isEmpty else { return nil }
        let today = LocalDay(date: now)
        let t = TimeOfDay(date: now)
        return schedule.lessons(from: today, through: today)
            .filter { $0.occurrence.status == .scheduled && $0.time.end <= t && schedule.marks[$0.id] == nil }
            .max { $0.time.end < $1.time.end }
    }

    /// Rain/snow/cold warning when the user leaves for the next lesson's day.
    private func departureWarning(for digest: TodayDigest, now: Date) -> DepartureWeather? {
        guard app.modules.isEnabled(.weather), let next = digest.nextLesson,
              let w = weather.departureWeather(now: now), w.isWarning, w.departure.day == next.day else { return nil }
        return w
    }

    private func caption(for module: AppModule, digest: TodayDigest, now: Date) -> String? {
        switch module {
        case .schedule:
            let today = LocalDay(date: now)
            let left = schedule.lessons(from: today, through: today)
                .filter { $0.occurrence.status == .scheduled && $0.time.end > TimeOfDay(date: now) }.count
            return left == 0 ? "Сегодня пар больше нет" : "Сегодня ещё \(RussianPlural.count(left, "пара", "пары", "пар"))"
        case .tasks:
            return digest.tasksCaption
        case .inbox:
            return inbox.isEmpty ? nil : RussianPlural.count(inbox.count, "заметка", "заметки", "заметок") + " разобрать"
        case .weather:
            guard let c = weather.forecast?.current else { return nil }
            return "\(WeatherFormat.temperature(c.temperature)) · \(c.code.titleRu)"
        case .voice:
            return nil
        }
    }
}

/// "Физика закончилась — был?" with one-tap attendance marks.
struct AttendancePromptCard: View {
    let lesson: ResolvedLesson
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Пара «\(lesson.subject.displayShort)» (\(lesson.time.description)) закончилась. Отметить?")
                .font(.subheadline)
            HStack(spacing: 8) {
                ForEach([AttendanceStatus.present, .late, .absent, .excused], id: \.self) { status in
                    Button {
                        schedule.mark(lesson, status)
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: status.symbol)
                            Text(status.shortTitleRu).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(status.titleRu)
                }
            }
        }
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Overdue and due-today tasks, checkable right from the home screen.
struct UrgentTasksCard: View {
    let digest: TodayDigest
    let today: LocalDay
    let tasks: [TaskRecord]
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        // Homework for the next lesson is already listed on the lesson card above.
        let skip = Set(digest.homeworkForNext.map(\.id))
        let all = digest.urgent.filter { !skip.contains($0.id) }
        let shown = all.prefix(4)
        NavigationLink(value: AppModule.tasks) {
            VStack(alignment: .leading, spacing: 8) {
                Text("На сегодня").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(shown) { entry in
                    HStack(spacing: 10) {
                        Button {
                            complete(entry.id)
                        } label: {
                            Image(systemName: "circle").font(.title3).foregroundStyle(.tint)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.task.title).lineLimit(2)
                            if let detail = detail(entry) {
                                Text(detail).font(.caption)
                                    .foregroundStyle(entry.due.map { $0 < today } == true ? Color.red : Color.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                if all.count > shown.count {
                    Text("и ещё \(all.count - shown.count)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func detail(_ e: TodayDigest.Entry) -> String? {
        var parts: [String] = []
        if let l = e.lesson { parts.append(l.subject.displayShort) }
        if let due = e.due, due < today {
            let n = LocalDay.days(from: due, to: today)
            parts.append(n == 1 ? "просрочено со вчера" : "просрочено на \(RussianPlural.count(n, "день", "дня", "дней"))")
        } else if let l = e.lesson {
            parts.append("к \(l.slot.number) паре")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func complete(_ id: UUID) {
        guard let t = tasks.first(where: { $0.id == id }) else { return }
        TaskCompletion.setDone(true, t, schedule: schedule, context: context)
    }
}

struct ModuleTile: View {
    let module: AppModule
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: module.symbol)
                .font(.title2)
                .foregroundStyle(.tint)
            Spacer(minLength: 0)
            Text(module.titleRu)
                .font(.headline)
            Text(caption ?? module.subtitleRu)
                .font(.caption)
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "Сейчас / Дальше" strip on top of the home screen, with homework for that lesson
/// and a weather warning for the way there.
struct NextLessonCard: View {
    let digest: TodayDigest
    var weather: DepartureWeather?

    var body: some View {
        let now = Date()
        let today = LocalDay(date: now)
        if let first = digest.nextLesson {
            NavigationLink(value: AppModule.schedule) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(hex: first.subject.colorHex))
                            .frame(width: 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(headline(first, now: now, today: today))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(first.subject.name).font(.headline)
                            Text("\(first.time.description) · \(first.slot.number) пара\(first.occurrence.room.map { " · \($0)" } ?? "")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if let note = first.occurrence.note, !note.isEmpty {
                        Label(note, systemImage: "note.text")
                            .font(.subheadline)
                            .lineLimit(2)
                            .padding(.leading, 17)
                    }
                    if !digest.homeworkForNext.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(digest.homeworkForNext.prefix(3)) { e in
                                Label(e.task.title, systemImage: "book.closed")
                                    .font(.subheadline)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.leading, 17)
                    }
                    if let weather {
                        Label("Выход в \(weather.departure.leaveTime.description). \(weather.adviceRu)",
                              systemImage: weather.hazards.first?.symbol ?? "cloud")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                            .padding(.leading, 17)
                    }
                }
                .padding(14)
                .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    /// "Сейчас · ещё 40 мин", "Через 25 мин", or the day.
    private func headline(_ l: ResolvedLesson, now: Date, today: LocalDay) -> String {
        let t = TimeOfDay(date: now)
        guard l.day == today else { return label(for: l.day, today: today) }
        if l.time.contains(t) { return "Сейчас · ещё \(l.time.end.minutes - t.minutes) мин" }
        let wait = l.time.start.minutes - t.minutes
        if wait > 0 && wait <= 180 {
            let s = RelativeTimeRu.until(wait)
            return s.prefix(1).uppercased() + s.dropFirst()
        }
        return label(for: l.day, today: today)
    }

    private func label(for day: LocalDay, today: LocalDay) -> String {
        switch LocalDay.days(from: today, to: day) {
        case 0: "Сегодня"
        case 1: "Завтра"
        default: "\(day.weekday.fullRu), \(day.day).\(String(format: "%02d", day.month))"
        }
    }
}

/// Calm weekend summary: what got done and what the coming week holds.
struct WeekReviewCard: View {
    let review: WeekReview

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Итоги недели", systemImage: "calendar.badge.checkmark")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(review.lines, id: \.self) { line in
                Text(line).font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "Завтра": lessons, first room, homework due and things to bring.
struct TomorrowCard: View {
    let brief: TomorrowBrief

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Завтра, " + brief.day.weekday.fullRu.lowercased(), systemImage: "moon.stars")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if let lessons = brief.lessonsLine {
                Text(lessons).font(.headline)
            } else {
                Text("Пар нет").font(.headline)
            }
            if let first = brief.firstLine { Text(first).font(.subheadline) }
            ForEach(brief.changes, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.orange) }
            if !brief.homework.isEmpty {
                Text("Сдать: " + brief.homework.prefix(3).joined(separator: "; ") + (brief.homework.count > 3 ? "…" : ""))
                    .font(.subheadline)
            }
            ForEach(brief.bring, id: \.self) { Label($0, systemImage: "bag").font(.subheadline) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "Карточки на сегодня": one tap per subject starts its review.
struct FlashcardsDueCard: View {
    let items: [(subject: Subject, count: Int)]
    @State private var reviewing: Subject?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Карточки на сегодня", systemImage: "rectangle.stack")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(items.prefix(4), id: \.subject.id) { item in
                Button {
                    reviewing = item.subject
                } label: {
                    HStack {
                        Circle().fill(Color(hex: item.subject.colorHex)).frame(width: 8, height: 8)
                        Text(item.subject.displayShort).foregroundStyle(.primary)
                        Spacer()
                        Text("\(item.count)").monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "play.fill").font(.caption).foregroundStyle(.tint)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .fullScreenCover(item: $reviewing, onDismiss: { FlashcardStore.shared.refreshReminders() }) { subject in
            FlashcardReviewView(subjectID: subject.id, title: subject.displayShort)
        }
    }
}

/// "Требует внимания": subjects slipping on attendance, marks or homework.
struct SubjectHealthCard: View {
    let items: [SubjectHealth]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Требует внимания", systemImage: "exclamationmark.circle")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(items) { item in
                NavigationLink {
                    SubjectDetailView(subjectID: item.subjectID)
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Circle().fill(item.level == .risk ? Color.red : Color.orange).frame(width: 7, height: 7)
                        Text(item.name).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(item.reasons.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// Countdown to exam-like tasks (экзамены, зачёты, контрольные) in the next month.
struct ExamsCard: View {
    let exams: [UpcomingExams.Entry]
    var progress: (UpcomingExams.Entry) -> (done: Int, total: Int)? = { _ in nil }

    var body: some View {
        NavigationLink(value: AppModule.tasks) {
            VStack(alignment: .leading, spacing: 8) {
                Label("Скоро", systemImage: "graduationcap")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(exams) { e in
                    HStack(alignment: .firstTextBaseline) {
                        Text(e.title).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(e.countdown).font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(e.daysLeft <= 2 ? Color.orange : Color.primary)
                    }
                    HStack(spacing: 6) {
                        Text(e.dateLabel)
                        if let p = progress(e) {
                            Text("· подготовка \(p.done)/\(p.total)")
                                .foregroundStyle(p.done == p.total ? Color.green : Color.secondary)
                        }
                        let tickets = ExamTicketStore.shared.tickets(for: e.id)
                        if let t = ExamTickets.progress(tickets) {
                            let pace = ExamTickets.perDay(tickets, today: .today(), examDay: e.day)
                            Text("· билеты \(t.known)/\(t.total)\(pace.map { ", по \($0) в день" } ?? "")")
                                .foregroundStyle(t.known == t.total ? Color.green : Color.secondary)
                        }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// "Окно" between lessons, with a one-tap focus block for the next lesson's homework.
struct FreeWindowCard: View {
    let window: FreeWindow
    let homework: HomeworkItem?
    var drill: (exam: UpcomingExams.Entry, left: Int)? = nil
    let onStart: () -> Void
    @State private var showDrill = false
    @State private var showCards = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Окно \(FocusStats.format(minutes: window.minutesLeft))", systemImage: "cup.and.saucer")
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text("До «\(window.next.subject.displayShort)» в \(window.next.time.start)")
                .font(.subheadline)
            if let minutes = window.suggestedFocus(lengths: FocusModel.lengths) {
                Button {
                    FocusModel.shared.start(title: homework?.title ?? window.next.subject.name, minutes: minutes,
                                            subjectID: window.next.subject.id, taskID: homework?.id)
                    onStart()
                } label: {
                    Label(homework.map { "Фокус \(FocusStats.format(minutes: minutes)): \($0.title)" }
                          ?? "Фокус \(FocusStats.format(minutes: minutes))", systemImage: "timer")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
            }
            if let drill {
                Button {
                    showDrill = true
                } label: {
                    Label("Билеты «\(drill.exam.title)»: осталось \(drill.left)", systemImage: "rectangle.on.rectangle.angled")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .fullScreenCover(isPresented: $showDrill) {
                    TicketDrillView(examID: drill.exam.id, examTitle: drill.exam.title)
                }
            }
            let subject = window.next.subject
            let dueCards = Flashcards.session(FlashcardStore.shared.cards(subjectID: subject.id), today: .today()).count
            if dueCards > 0 {
                Button {
                    showCards = true
                } label: {
                    Label("Карточки «\(subject.displayShort)»: \(dueCards) к повторению", systemImage: "rectangle.stack")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .fullScreenCover(isPresented: $showCards, onDismiss: { FlashcardStore.shared.refreshReminders() }) {
                    FlashcardReviewView(subjectID: subject.id, title: subject.displayShort)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
