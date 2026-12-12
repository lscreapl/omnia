import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

struct LessonDetailSheet: View {
    let lessonID: UUID
    let day: LocalDay

    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var moveDate = Date()
    @State private var moveSlotID: UUID?
    @State private var movePart: LessonPart = .full
    @State private var room = ""
    @State private var note = ""
    @State private var homework = ""
    @State private var showMove = false
    @State private var movedHomework: String?
    @State private var sharedPDF: SharedFile?
    @State private var caughtUp = false

    var body: some View {
        NavigationStack {
            if let lesson = schedule.lesson(id: lessonID, around: day) {
                content(lesson)
                    .onAppear {
                        moveDate = lesson.day.date() ?? Date()
                        moveSlotID = lesson.slot.id
                        movePart = lesson.occurrence.part
                        room = lesson.occurrence.room ?? ""
                        note = lesson.occurrence.note ?? ""
                    }
            } else {
                ContentUnavailableView("Пара удалена", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func content(_ lesson: ResolvedLesson) -> some View {
        let tasks = linkedTasks(lesson.id)
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lesson.subject.name).font(.title3.weight(.semibold))
                    Text("\(lesson.day.weekday.fullRu), \(lesson.day.day).\(String(format: "%02d", lesson.day.month)) · \(lesson.slot.number) пара · \(lesson.time.description)")
                        .foregroundStyle(.secondary)
                    if lesson.occurrence.part != .full {
                        Text(lesson.occurrence.part.titleRu).font(.caption).foregroundStyle(.secondary)
                    }
                    if lesson.occurrence.isMoved {
                        Label("Перенесено с \(lesson.occurrence.originalDay.weekday.shortRu) \(lesson.occurrence.originalDay.day).\(String(format: "%02d", lesson.occurrence.originalDay.month))",
                              systemImage: "arrow.turn.down.right")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                TextField("Аудитория", text: $room)
                    .onSubmit { save(lesson) }
                TextField("Заметка: контрольная, принести…", text: $note, axis: .vertical)
                    .lineLimit(1...4)
                let newCards = cardsFromNote(subjectID: lesson.subject.id)
                if !newCards.isEmpty {
                    Button("Сделать карточки из заметки: \(newCards.count)", systemImage: "rectangle.stack.badge.plus") {
                        FlashcardStore.shared.add(newCards, subjectID: lesson.subject.id)
                        FlashcardStore.shared.refreshReminders()
                    }
                }
                NavigationLink {
                    SubjectDetailView(subjectID: lesson.subject.id)
                } label: {
                    Label("Всё по предмету", systemImage: "square.stack")
                }
                SubjectLinksRow(subjectID: lesson.subject.id)
                Menu {
                    ShareLink(item: lessonNotes(lesson).text) { Label("Текстом", systemImage: "text.alignleft") }
                    Button("PDF с фото", systemImage: "doc.richtext") {
                        save(lesson)
                        if let url = LessonNotesPDF.make(lessonNotes(lesson), photos: LessonPhotoStore.photos(lesson.id)) {
                            sharedPDF = SharedFile(url: url)
                        }
                    }
                } label: {
                    Label("Поделиться конспектом", systemImage: "square.and.arrow.up")
                }
            }

            PreviousLessonSection(lesson: lesson)

            Section("Посещаемость") {
                HStack {
                    ForEach(AttendanceStatus.allCases, id: \.self) { status in
                        let isOn = schedule.marks[lesson.id] == status
                        Button {
                            schedule.mark(lesson, isOn ? nil : status)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: status.symbol).font(.title3)
                                Text(status.shortTitleRu).font(.caption2)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(isOn ? Color.accentColor.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if CatchUp.applies(to: schedule.marks[lesson.id]) {
                    let title = CatchUp.title(subject: lesson.subject.displayShort, day: lesson.day)
                    if caughtUp || hasTask(titled: title) {
                        Label("Задача «наверстать» уже в списке", systemImage: "checkmark")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        Button("Наверстать к следующей паре", systemImage: "arrow.uturn.forward") {
                            addCatchUp(lesson, title: title)
                        }
                    }
                }
            }

            LessonPhotosSection(lessonID: lesson.id, subjectID: lesson.subject.id) { text in
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return }
                note = note.isEmpty ? t : note + "\n" + t
                save(lesson)
            }

            Section("Оценка") {
                LessonGradeRow(lesson: lesson)
            }

            Section("Домашка") {
                ForEach(tasks) { task in
                    Button {
                        TaskCompletion.toggle(task, schedule: schedule, context: context)
                    } label: {
                        Label(task.title, systemImage: task.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(task.isDone ? .secondary : .primary)
                    }
                }
                HStack {
                    TextField("Добавить задание", text: $homework)
                        .onSubmit { addHomework(lesson) }
                    Button("Добавить") { addHomework(lesson) }
                        .disabled(homework.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            let recordings = linkedRecordings(lesson)
            if !recordings.isEmpty {
                Section("Записи") {
                    ForEach(recordings) { rec in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rec.title)
                            Text(Duration.seconds(rec.duration).formatted(.time(pattern: .minuteSecond)) + " · " + rec.state.titleRu)
                                .font(.caption).foregroundStyle(.secondary)
                            if let t = rec.summary ?? rec.transcript {
                                Text(t).font(.caption).lineLimit(4)
                            }
                        }
                    }
                }
            }

            Section {
                DisclosureGroup("Перенести", isExpanded: $showMove) {
                    DatePicker("День", selection: $moveDate, displayedComponents: .date)
                    Picker("Пара", selection: $moveSlotID) {
                        ForEach(schedule.active?.grid.slots ?? []) { slot in
                            Text("\(slot.number) · \(slot.range.description)").tag(Optional(slot.id))
                        }
                    }
                    Picker("Часть", selection: $movePart) {
                        ForEach(LessonPart.allCases, id: \.self) { Text($0.titleRu).tag($0) }
                    }
                    Button("Перенести") {
                        guard let slot = moveSlotID else { return }
                        schedule.move(lesson, to: LocalDay(date: moveDate), slotID: slot, part: movePart)
                        dismiss()
                    }
                }
                Button(lesson.occurrence.status == .cancelled ? "Вернуть пару" : "Отменить пару") {
                    let cancelling = lesson.occurrence.status != .cancelled
                    schedule.setCancelled(lesson, cancelling)
                    if cancelling { moveHomeworkToNextLesson(from: lesson) }
                }
                if let movedHomework {
                    Label(movedHomework, systemImage: "arrow.turn.down.right")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if lesson.occurrence.ruleID != nil, !lesson.isVirtual {
                    Button("Как в расписании") { schedule.resetToRule(lesson) }
                }
                Button("Удалить только эту пару", role: .destructive) {
                    schedule.remove(lesson)
                    dismiss()
                }
            }
        }
        .sheet(item: $sharedPDF) { file in
            ActivityView(items: [file.url]).presentationDetents([.medium, .large])
        }
        .navigationTitle(lesson.occurrence.kind?.titleRu ?? "Пара")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") {
                    save(lesson)
                    dismiss()
                }
            }
        }
    }

    /// Everything about this lesson, ready to share.
    private func lessonNotes(_ lesson: ResolvedLesson) -> LessonNotes {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = room.trimmingCharacters(in: .whitespaces)
        return LessonNotes(
            subject: lesson.subject.name, day: lesson.day, time: lesson.time.description,
            room: r.isEmpty ? nil : r, teacher: lesson.subject.teacher,
            note: n.isEmpty ? nil : n,
            homework: linkedTasks(lesson.id).map { (title: $0.title, isDone: $0.isDone) },
            grade: GradeStore.shared.grade(lessonID: lesson.id)?.value,
            recordings: linkedRecordings(lesson).map { (title: $0.title, text: $0.summary ?? $0.transcript ?? "") },
            photoCount: LessonPhotoStore.photos(lesson.id).count)
    }

    private func save(_ lesson: ResolvedLesson) {
        let r = room.trimmingCharacters(in: .whitespaces), n = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard r != (lesson.occurrence.room ?? "") || n != (lesson.occurrence.note ?? "") else { return }
        schedule.update(lesson, room: r.isEmpty ? nil : r, note: n.isEmpty ? nil : n)
    }

    /// Open homework of a cancelled lesson goes to the subject's next lesson.
    private func moveHomeworkToNextLesson(from lesson: ResolvedLesson) {
        let open = linkedTasks(lesson.id).filter { !$0.isDone }
        guard !open.isEmpty,
              let end = lesson.day.date(at: lesson.time.end),
              let next = schedule.nextLesson(subjectID: lesson.subject.id, after: end) else { return }
        schedule.pin(next)
        for t in open {
            t.occurrenceID = next.id
            t.due = next.day
        }
        try? context.save()
        schedule.refreshWidgets()
        movedHomework = "Домашка (\(open.count)) перенесена к паре \(next.day.weekday.shortRu) \(next.day.day).\(String(format: "%02d", next.day.month))"
    }

    private func linkedTasks(_ id: UUID) -> [TaskRecord] {
        let d = FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.occurrenceID == id }, sortBy: [SortDescriptor(\.createdAt)])
        return (try? context.fetch(d)) ?? []
    }

    /// Voice recordings made during this lesson (matched by time).
    private func linkedRecordings(_ lesson: ResolvedLesson) -> [RecordingRecord] {
        guard let start = lesson.day.date(at: lesson.time.start), let end = lesson.day.date(at: lesson.time.end) else { return [] }
        let from = start.addingTimeInterval(-3 * 3600), to = end.addingTimeInterval(4 * 3600)
        let d = FetchDescriptor<RecordingRecord>(predicate: #Predicate { $0.createdAt >= from && $0.createdAt <= to },
                                                 sortBy: [SortDescriptor(\.createdAt)])
        return ((try? context.fetch(d)) ?? []).filter {
            LectureMatcher.matches(start: $0.createdAt.addingTimeInterval(-$0.duration), end: $0.createdAt, lesson: lesson)
        }
    }

    /// "термин — определение" lines of the note that aren't cards of this subject yet.
    private func cardsFromNote(subjectID: UUID) -> [Flashcard] {
        let existing = Set(FlashcardStore.shared.cards(subjectID: subjectID).map { $0.front.lowercased() })
        return Flashcards.parse(note, dashesOnly: true).filter { !existing.contains($0.front.lowercased()) }
    }

    private func hasTask(titled title: String) -> Bool {
        let d = FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.title == title })
        return ((try? context.fetchCount(d)) ?? 0) > 0
    }

    /// A task to get the missed notes, linked to the subject's next lesson so it shows up there.
    private func addCatchUp(_ lesson: ResolvedLesson, title: String) {
        let ahead = schedule.lessons(from: lesson.day, through: lesson.day.adding(days: 35))
        let target = CatchUp.target(after: lesson, in: ahead)
        if let target { schedule.pin(target) }
        context.insert(TaskRecord(title: title, notes: CatchUp.notes, dueDay: target?.day ?? lesson.day.adding(days: 7),
                                  occurrenceID: target?.id, subjectID: lesson.subject.id))
        try? context.save()
        schedule.refreshWidgets()
        caughtUp = true
    }

    private func addHomework(_ lesson: ResolvedLesson) {
        let title = homework.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        schedule.pin(lesson) // fixes the id so the link survives
        context.insert(TaskRecord(title: title, dueDay: lesson.day, occurrenceID: lesson.id, subjectID: lesson.subject.id))
        try? context.save()
        schedule.refreshWidgets()
        homework = ""
    }
}

/// "С прошлой пары": the note, photos and homework of the subject's previous lesson,
/// so getting ready for this one takes a glance.
struct PreviousLessonSection: View {
    let lesson: ResolvedLesson
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.modelContext) private var context

    var body: some View {
        let around = schedule.lessons(from: lesson.day.adding(days: -21), through: lesson.day)
        if let prev = LessonNeighbors.previous(before: lesson, in: around) {
            let note = prev.occurrence.note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let photos = LessonPhotoStore.photos(prev.id)
            let pid = prev.id
            let tasks = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { $0.occurrenceID == pid },
                                                                        sortBy: [SortDescriptor(\.createdAt)]))) ?? []
            if !note.isEmpty || !photos.isEmpty || !tasks.isEmpty {
                Section {
                    if !note.isEmpty { Text(note) }
                    if !photos.isEmpty { PhotoStrip(urls: photos) }
                    ForEach(tasks) { task in
                        Label(task.title, systemImage: task.isDone ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(task.isDone ? .secondary : .primary)
                    }
                } header: {
                    Text("С прошлой пары · " + String(format: "%02d.%02d", prev.day.day, prev.day.month))
                }
            }
        }
    }
}
