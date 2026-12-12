import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// Everything about one subject in one place: next lessons, open homework,
/// lecture recordings and attendance.
struct SubjectDetailView: View {
    let subjectID: UUID
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<TaskRecord> { !$0.isDone }, sort: \TaskRecord.createdAt) private var openTasks: [TaskRecord]
    @Query(sort: \RecordingRecord.createdAt, order: .reverse) private var recordings: [RecordingRecord]
    @State private var runner = VoiceJobRunner()
    @State private var newHomework = ""
    @State private var openLesson: ResolvedLesson?
    @State private var showFocus = false
    @State private var photoRevision = 0
    @State private var termPDF: SharedFile?
    @State private var askSources: [SubjectAsk.Source]?
    @State private var quizSources: [SubjectAsk.Source]?

    var body: some View {
        if let subject = schedule.active?.subject(id: subjectID) {
            content(subject)
        } else {
            ContentUnavailableView("Предмет удалён", systemImage: "trash")
        }
    }

    @ViewBuilder
    private func content(_ subject: Subject) -> some View {
        let today = LocalDay.today()
        let now = TimeOfDay(date: Date())
        let past = schedule.lessons(from: today.adding(days: -180), through: today).filter { $0.subject.id == subjectID }
        let upcoming = schedule.lessons(from: today, through: today.adding(days: 45))
            .filter { $0.subject.id == subjectID && $0.occurrence.status == .scheduled && ($0.day > today || $0.time.end > now) }
        let lessonIDs = Set(past.map(\.id)).union(upcoming.map(\.id))
        let tasks = openTasks.filter { t in
            t.subjectID == subjectID || (t.occurrenceID.map { lessonIDs.contains($0) } ?? false)
        }
        let lectures = recordings.filter { r in
            let end = r.createdAt, start = end.addingTimeInterval(-r.duration)
            return past.contains { LectureMatcher.matches(start: start, end: end, lesson: $0) }
        }
        let stats = AttendanceStats.compute(lessons: past, marks: schedule.marks, today: today).first

        List {
            Section {
                HStack(spacing: 10) {
                    Circle().fill(Color(hex: subject.colorHex)).frame(width: 12, height: 12)
                    Text(subject.name).font(.title3.weight(.semibold))
                }
                if let teacher = subject.teacher, !teacher.isEmpty { LabeledContent("Преподаватель", value: teacher) }
                if let room = subject.defaultRoom, !room.isEmpty { LabeledContent("Аудитория", value: room) }
                if let stats, let rate = stats.rate {
                    LabeledContent("Посещаемость") {
                        Text("\(Int((rate * 100).rounded()))% · пропусков \(stats.absent)")
                            .foregroundStyle(rate < 0.7 ? Color.red : Color.secondary)
                    }
                    if let hint = stats.marginHint() {
                        Text(hint).font(.caption)
                            .foregroundStyle(stats.absencesLeft() == nil ? Color.red : Color.secondary)
                    }
                }
                let focused = FocusModel.shared.minutesThisWeek(subjectID: subject.id)
                if focused > 0 {
                    LabeledContent("Фокус за неделю", value: FocusStats.format(minutes: focused))
                }
                FocusStartMenu(title: subject.name, subjectID: subject.id) { showFocus = true }
                Button("Спросить по конспектам", systemImage: "sparkles") {
                    askSources = askMaterial(past: past, lectures: lectures)
                }
                Button("Тест по конспектам", systemImage: "checklist") {
                    quizSources = askMaterial(past: past, lectures: lectures)
                }
            }

            SubjectGradesSection(subjectID: subjectID)

            SubjectLinksSection(subjectID: subjectID)

            SubjectFlashcardsSection(subjectID: subjectID, subjectName: subject.displayShort)

            Section("Ближайшие пары") {
                if upcoming.isEmpty { Text("В ближайшие недели пар нет").foregroundStyle(.secondary) }
                ForEach(upcoming.prefix(5)) { l in
                    Button { openLesson = l } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(l.day.weekday.fullRu), \(l.day.day).\(String(format: "%02d", l.day.month))")
                                Text("\(l.time.description) · \(l.slot.number) пара\(l.occurrence.room.map { " · \($0)" } ?? "")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if l.occurrence.isMoved { Image(systemName: "arrow.turn.down.right").foregroundStyle(.orange) }
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }

            Section("Домашка и задачи") {
                ForEach(tasks) { TaskRow(task: $0) }
                HStack {
                    TextField("К следующей паре…", text: $newHomework).onSubmit(addHomework)
                    Button("Добавить", systemImage: "plus.circle.fill", action: addHomework)
                        .labelStyle(.iconOnly)
                        .disabled(newHomework.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            let photos = LessonPhotoStore.photos(lessons: past.map(\.id).reversed()).map(\.url)
            if !photos.isEmpty {
                Section("Фото с пар") {
                    PhotoStrip(urls: photos) { url in
                        LessonPhotoStore.delete(url)
                        photoRevision += 1
                    }
                    .id(photoRevision)
                }
            }

            Section {
                Button("Конспект за семестр (PDF)", systemImage: "doc.richtext") {
                    termPDF = makeTermNotes(subject, past: past)
                }
            } footer: {
                Text("Все пары с заметками, домашкой, оценками, сводками записей и фото доски — одним файлом для подготовки.")
            }

            if !lectures.isEmpty {
                Section("Записи пар") {
                    ForEach(lectures) { rec in
                        NavigationLink {
                            RecordingDetail(recording: rec, runner: runner)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rec.title)
                                if let s = rec.summary ?? rec.transcript {
                                    Text(s).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(subject.displayShort)
        .sheet(isPresented: $showFocus) { FocusSheet() }
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $openLesson) { l in
            LessonDetailSheet(lessonID: l.id, day: l.day)
        }
        .sheet(item: $termPDF) { file in
            ActivityView(items: [file.url])
        }
        .sheet(isPresented: Binding { askSources != nil } set: { if !$0 { askSources = nil } }) {
            SubjectAskSheet(subjectName: subject.name, sources: askSources ?? [])
        }
        .sheet(isPresented: Binding { quizSources != nil } set: { if !$0 { quizSources = nil } }) {
            SubjectQuizSheet(subjectID: subjectID, subjectName: subject.name, sources: quizSources ?? [])
        }
    }

    /// The subject's own material for AI questions, newest first.
    private func askMaterial(past: [ResolvedLesson], lectures: [RecordingRecord]) -> [SubjectAsk.Source] {
        var sources: [SubjectAsk.Source] = []
        for l in past.sorted(by: { ($0.day, $0.time.start) > ($1.day, $1.time.start) }) {
            if let note = l.occurrence.note, !note.isEmpty {
                sources.append(.init(title: "Пара \(l.day.day).\(String(format: "%02d", l.day.month))", text: note))
            }
        }
        for rec in lectures {
            if let text = rec.summary ?? rec.transcript {
                sources.append(.init(title: "Запись «\(rec.title)»", text: text))
            }
        }
        let cards = FlashcardStore.shared.cards(subjectID: subjectID)
        if !cards.isEmpty { sources.append(.init(title: "Карточки", text: SubjectAsk.cardsText(cards))) }
        let all = (try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []
        for exam in all where exam.subjectID == subjectID {
            let tickets = ExamTicketStore.shared.tickets(for: exam.id)
            if !tickets.isEmpty { sources.append(.init(title: "Билеты: \(exam.title)", text: SubjectAsk.ticketsText(tickets))) }
        }
        return sources
    }

    /// Every held lesson that has anything in it, oldest first, in one PDF.
    private func makeTermNotes(_ subject: Subject, past: [ResolvedLesson]) -> SharedFile? {
        let allTasks = (try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []
        let lessons = past.filter { $0.occurrence.status == .scheduled }.sorted { ($0.day, $0.time.start) < ($1.day, $1.time.start) }
        let items: [(LessonNotes, [URL])] = lessons.compactMap { l in
            let recs = recordings.filter { r in
                let end = r.createdAt, start = end.addingTimeInterval(-r.duration)
                return LectureMatcher.matches(start: start, end: end, lesson: l)
            }
            let photos = LessonPhotoStore.photos(l.id)
            let notes = LessonNotes(
                subject: subject.name, day: l.day, time: l.time.description, room: l.occurrence.room,
                note: l.occurrence.note,
                homework: allTasks.filter { $0.occurrenceID == l.id }.map { (title: $0.title, isDone: $0.isDone) },
                grade: GradeStore.shared.grade(lessonID: l.id)?.value,
                recordings: recs.map { (title: $0.title, text: $0.summary ?? $0.transcript ?? "") },
                photoCount: photos.count)
            return notes.isEmpty ? nil : (notes, photos)
        }
        let cover = (title: subject.name,
                     subtitle: [subject.teacher, RussianPlural.count(items.count, "занятие", "занятия", "занятий") + " с записями"]
                        .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
        let safe = String(subject.name.map { "/\\:?*\"<>|".contains($0) ? "_" : $0 })
        return LessonNotesPDF.make(fileName: "Конспект_" + safe, cover: cover, lessons: items).map(SharedFile.init(url:))
    }

    private func addHomework() {
        let text = newHomework.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        TaskCreation.create(TaskCreation.plan(text, schedule: schedule, forcedSubjectID: subjectID), schedule: schedule, context: context)
        newHomework = ""
    }
}
