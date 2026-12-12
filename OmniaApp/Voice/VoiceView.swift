import SwiftUI
import SwiftData
import OmniaData
import OmniaDomain
import OmniaServices

struct VoiceView: View {
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Query(sort: \RecordingRecord.createdAt, order: .reverse) private var recordings: [RecordingRecord]
    @State private var recorder = VoiceRecorder()
    @State private var runner = VoiceJobRunner()
    @State private var folder = "Общее"
    @State private var hasKey = Keychain.get(Keychain.Keys.groq)?.isEmpty == false

    var body: some View {
        List {
            if !hasKey {
                Section {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Добавь ключ Groq, чтобы получать текст записей", systemImage: "key")
                    }
                }
            }
            Section {
                VStack(spacing: 14) {
                    Text(format(recorder.elapsed))
                        .font(.system(size: 44, weight: .light).monospacedDigit())
                    LevelBar(level: recorder.level)
                        .frame(height: 6)
                        .opacity(recorder.isRecording ? 1 : 0.25)
                    Button {
                        if recorder.isRecording {
                            let today = LocalDay.today()
                            recorder.stop(context: context, folder: folder,
                                          lessons: schedule.lessons(from: today.adding(days: -1), through: today))
                            Task { await runner.runPending(context: context) }
                        } else {
                            Task { await recorder.start() }
                        }
                    } label: {
                        Image(systemName: recorder.isRecording ? "stop.circle.fill" : "record.circle")
                            .font(.system(size: 64))
                            .foregroundStyle(.red)
                            .symbolEffect(.pulse, isActive: recorder.isRecording)
                    }
                    .buttonStyle(.plain)
                    if let lesson = currentLesson {
                        Label("Идёт «\(lesson.subject.displayShort)» — запись подпишется и попадёт в «Лекции»", systemImage: "graduationcap")
                            .font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    if let err = recorder.error {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                Picker("Папка", selection: $folder) {
                    ForEach(["Общее", "Лекции", "Сны", "Идеи"], id: \.self) { Text($0) }
                }
            }
            Section("Записи") {
                if recordings.isEmpty { Text("Пока нет записей").foregroundStyle(.secondary) }
                ForEach(recordings) { rec in
                    NavigationLink {
                        RecordingDetail(recording: rec, runner: runner)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rec.title)
                            HStack(spacing: 6) {
                                Text(rec.folder)
                                Text(format(rec.duration))
                                Text(rec.state.titleRu)
                            }
                            .font(.caption).foregroundStyle(.secondary)
                            if let t = rec.summary ?? rec.transcript {
                                Text(t).font(.caption).lineLimit(2)
                            }
                        }
                    }
                }
                .onDelete { idx in
                    for i in idx {
                        try? FileManager.default.removeItem(at: RecordingFiles.url(for: recordings[i].fileName))
                        context.delete(recordings[i])
                    }
                    try? context.save()
                }
            }
        }
        .navigationTitle("Диктофон")
        .task {
            hasKey = Keychain.get(Keychain.Keys.groq)?.isEmpty == false
            await runner.runPending(context: context)
        }
        .refreshable { await runner.runPending(context: context) }
    }

    /// The lesson going on right now, if any.
    private var currentLesson: ResolvedLesson? {
        let now = Date()
        let today = LocalDay(date: now)
        let t = TimeOfDay(date: now)
        return schedule.lessons(from: today, through: today)
            .first { $0.occurrence.status == .scheduled && $0.time.contains(t) }
    }

    private func format(_ t: TimeInterval) -> String {
        let s = Int(t)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%02d:%02d", s / 60, s % 60)
    }
}

struct LevelBar: View {
    let level: Float
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(.fill.tertiary)
                .overlay(alignment: .leading) {
                    Capsule().fill(.red).frame(width: geo.size.width * CGFloat(level))
                }
        }
        .animation(.linear(duration: 0.1), value: level)
    }
}

struct RecordingDetail: View {
    @Bindable var recording: RecordingRecord
    let runner: VoiceJobRunner
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @State private var added: Set<String> = []
    @State private var aiCards: [Flashcard] = []
    @State private var aiSelected: Set<UUID> = []
    @State private var aiBusy = false
    @State private var aiMessage: String?
    @State private var pickedSubjectID: UUID?

    var body: some View {
        List {
            Section {
                LabeledContent("Состояние", value: recording.state.titleRu)
                if let e = recording.errorMessage, recording.state == .failed || recording.state == .recorded {
                    Text(e).font(.caption).foregroundStyle(.red)
                }
                if recording.state == .failed || recording.state == .recorded {
                    Button("Расшифровать снова") {
                        recording.state = .recorded
                        context.insert(JobRecord(kind: .transcribe, targetID: recording.id))
                        try? context.save()
                        Task { await runner.runPending(context: context) }
                    }
                }
                if recording.transcript != nil, recording.summary == nil, recording.state != .summarizing {
                    Button("Сделать сводку") {
                        context.insert(JobRecord(kind: .summarize, targetID: recording.id))
                        try? context.save()
                        Task { await runner.runPending(context: context) }
                    }
                }
                ShareLink(item: RecordingFiles.url(for: recording.fileName)) {
                    Label("Поделиться аудио", systemImage: "square.and.arrow.up")
                }
            }
            if let summary = recording.summary {
                Section("Сводка") { Text(summary).textSelection(.enabled) }
            }
            if let summary = recording.summary {
                let items = SummaryTasks.extract(summary)
                if !items.isEmpty {
                    Section {
                        ForEach(items, id: \.self) { item in
                            Button {
                                addTask(item)
                            } label: {
                                Label(item, systemImage: added.contains(item) ? "checkmark.circle.fill" : "plus.circle")
                            }
                            .disabled(added.contains(item))
                        }
                    } header: {
                        Text("Задачи из записи")
                    } footer: {
                        if let lesson = lesson {
                            Text("Привяжутся к следующей паре «\(lesson.subject.displayShort)», если срок не назван.")
                        }
                    }
                }
            }
            if let summary = recording.summary, let lesson {
                let terms = newTerms(summary, subjectID: lesson.subject.id)
                if !terms.isEmpty {
                    Section {
                        ForEach(terms) { card in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.front)
                                Text(card.back).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Button("В карточки «\(lesson.subject.displayShort)»: \(terms.count)", systemImage: "rectangle.stack.badge.plus") {
                            FlashcardStore.shared.add(terms, subjectID: lesson.subject.id)
                            FlashcardStore.shared.refreshReminders()
                        }
                    } header: {
                        Text("Термины")
                    }
                }
            }
            if let t = recording.transcript {
                lectureCardsSection(transcript: t)
                Section("Текст") {
                    Text(t).textSelection(.enabled)
                    Button("Во «Входящие»", systemImage: "tray.and.arrow.down") {
                        context.insert(InboxRecord(text: recording.summary ?? t, source: "voice"))
                        try? context.save()
                    }
                }
            }
        }
        .navigationTitle(recording.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// "Карточки по лекции": AI question → answer cards for the lesson's subject (or a picked one).
    @ViewBuilder
    private func lectureCardsSection(transcript: String) -> some View {
        let subjects = schedule.active?.subjects ?? []
        let subjectID = lesson?.subject.id ?? pickedSubjectID
        Section {
            if lesson == nil, !subjects.isEmpty {
                Picker("Предмет", selection: $pickedSubjectID) {
                    Text("Выбрать").tag(UUID?.none)
                    ForEach(subjects) { Text($0.name).tag(UUID?.some($0.id)) }
                }
            }
            if aiBusy {
                ProgressView("Составляю карточки…")
            } else if aiCards.isEmpty {
                Button("Сделать карточки по лекции", systemImage: "sparkles") {
                    Task { await makeCards(transcript: transcript, subjectID: subjectID) }
                }
                .disabled(subjectID == nil)
            } else {
                ForEach(aiCards) { card in
                    Button {
                        if aiSelected.contains(card.id) { aiSelected.remove(card.id) } else { aiSelected.insert(card.id) }
                    } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: aiSelected.contains(card.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(aiSelected.contains(card.id) ? Color.accentColor : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.front).foregroundStyle(.primary)
                                Text(card.back).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                if let subjectID {
                    Button("Добавить выбранные: \(aiSelected.count)", systemImage: "rectangle.stack.badge.plus") {
                        let chosen = aiCards.filter { aiSelected.contains($0.id) }
                        FlashcardStore.shared.add(chosen, subjectID: subjectID)
                        FlashcardStore.shared.refreshReminders()
                        aiMessage = "Добавлено \(RussianPlural.count(chosen.count, "карточка", "карточки", "карточек")). Первое повторение — сегодня."
                        aiCards = []
                        aiSelected = []
                    }
                    .disabled(aiSelected.isEmpty)
                }
            }
        } header: {
            Text("Карточки по лекции")
        } footer: {
            Text(aiMessage ?? "ИИ составит вопросы и ответы по тексту записи; лишние можно снять перед добавлением.")
        }
    }

    private func makeCards(transcript: String, subjectID: UUID?) async {
        guard let subjectID else { return }
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            aiMessage = "Добавь ключ Groq в настройках."
            return
        }
        aiBusy = true
        aiMessage = nil
        defer { aiBusy = false }
        do {
            let reply = try await GroqClient(apiKey: key).chat(
                system: LectureCards.system,
                user: LectureCards.request(transcript: transcript, summary: recording.summary))
            let cards = LectureCards.parse(reply, existing: FlashcardStore.shared.cards(subjectID: subjectID))
            if cards.isEmpty { aiMessage = "Новых карточек не нашлось. Попробуй ещё раз." }
            aiCards = cards
            aiSelected = Set(cards.map(\.id))
        } catch {
            aiMessage = "ИИ не ответил: \(error.localizedDescription)"
        }
    }

    /// The lesson this recording was made in (matched by time).
    private var lesson: ResolvedLesson? {
        let end = recording.createdAt
        let start = end.addingTimeInterval(-recording.duration)
        let day = LocalDay(date: start)
        return LectureMatcher.lesson(start: start, end: end, in: schedule.lessons(from: day, through: LocalDay(date: end)))
    }

    /// Terms from the summary that aren't cards of the subject yet.
    private func newTerms(_ summary: String, subjectID: UUID) -> [Flashcard] {
        let existing = Set(FlashcardStore.shared.cards(subjectID: subjectID).map { $0.front.lowercased() })
        return SummaryTerms.extract(summary).filter { !existing.contains($0.front.lowercased()) }
    }

    private func addTask(_ text: String) {
        let plan = TaskCreation.plan(text, schedule: schedule, forcedSubjectID: lesson?.subject.id)
        TaskCreation.create(plan, schedule: schedule, context: context)
        added.insert(text)
    }
}
