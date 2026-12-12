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
    }

    private func addHomework() {
        let text = newHomework.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        TaskCreation.create(TaskCreation.plan(text, schedule: schedule, forcedSubjectID: subjectID), schedule: schedule, context: context)
        newHomework = ""
    }
}
