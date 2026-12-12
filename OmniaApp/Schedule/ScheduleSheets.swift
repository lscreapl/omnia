import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import OmniaDomain
import OmniaData
import OmniaServices

/// Import a timetable: from a photo (on-device OCR, then Groq), from any chatbot's JSON, or from a .json file.
struct ImportSheet: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var message: String?
    @State private var showFile = false
    @State private var copied = false
    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var reading = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        if UIImagePickerController.isSourceTypeAvailable(.camera) {
                            Button("Снять", systemImage: "camera") { showCamera = true }
                                .buttonStyle(.borderless)
                            Spacer()
                        }
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label("Фото или скриншот", systemImage: "photo")
                        }
                        .buttonStyle(.borderless)
                    }
                    .disabled(reading)
                    if reading {
                        HStack { ProgressView(); Text("Читаю расписание…").foregroundStyle(.secondary) }
                    }
                } header: {
                    Text("С фото")
                } footer: {
                    Text(Keychain.get(Keychain.Keys.groq)?.isEmpty == false
                         ? "Текст распознаётся на телефоне, а разбирает его ИИ (ключ Groq из настроек). Проверь результат и нажми «Импорт»."
                         : "Текст распознаётся на телефоне. Чтобы разобрать его сразу здесь, добавь ключ Groq в настройках; без ключа текст и инструкция скопируются для любого чат-бота.")
                }
                Section {
                    Text("1. Скопируй инструкцию и отправь её чат-боту вместе с фото или текстом расписания.\n2. Вставь сюда его ответ целиком, можно с лишним текстом.")
                        .font(.callout)
                    Button(copied ? "Скопировано" : "Скопировать инструкцию для ИИ", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = AIInstructions.timetable
                        copied = true
                    }
                    ShareLink(item: AIInstructions.timetable) {
                        Label("Отправить инструкцию", systemImage: "square.and.arrow.up")
                    }
                }
                Section("Ответ ИИ или JSON") {
                    TextEditor(text: $text)
                        .font(.system(.footnote, design: .monospaced))
                        .frame(minHeight: 180)
                    Button("Вставить из буфера", systemImage: "doc.on.clipboard") {
                        text = UIPasteboard.general.string ?? ""
                    }
                    Button("Открыть файл…", systemImage: "folder") { showFile = true }
                }
                if let message {
                    Section { Text(message).font(.callout).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Импорт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Импорт") { runImport() }.disabled(text.isEmpty)
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        await read(image)
                    }
                    photo = nil
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in Task { await read(image) } }
                    .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showFile, allowedContentTypes: [.json, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            }
        }
    }

    /// Photo → on-device text → (with a Groq key) timetable JSON in the editor.
    private func read(_ image: UIImage) async {
        reading = true
        defer { reading = false }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("timetable-\(UUID().uuidString).jpg")
        guard let data = image.jpegData(compressionQuality: 0.9), (try? data.write(to: url)) != nil else { return }
        defer { try? FileManager.default.removeItem(at: url) }
        let ocr = await BoardText.recognize([url])
        guard !ocr.isEmpty else {
            message = "На фото не нашёлся текст. Попробуй снять ровнее и ближе."
            return
        }
        let request = "Вот расписание, распознанное с фото (строки могут идти не по порядку столбцов):\n\n" + ocr
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            UIPasteboard.general.string = AIInstructions.timetable + "\n\n" + request
            message = "Инструкция и распознанный текст скопированы: вставь их в любой чат-бот, а его ответ — сюда."
            return
        }
        do {
            text = try await GroqClient(apiKey: key).chat(system: AIInstructions.timetable, user: request)
            message = "Готово. Проверь и нажми «Импорт»."
        } catch {
            UIPasteboard.general.string = AIInstructions.timetable + "\n\n" + request
            message = "ИИ не ответил (\(error.localizedDescription)). Инструкция и текст скопированы для другого чат-бота."
        }
    }

    private func runImport() {
        do {
            let warnings = try schedule.importJSON(text)
            if warnings.isEmpty {
                dismiss()
            } else {
                message = "Импортировано. Пропущено:\n" + warnings.joined(separator: "\n")
            }
        } catch {
            message = "Не получилось: \(error)"
        }
    }
}

/// All named timetables ("1 семестр", "Расписание Никиты"): switch, archive, export, delete.
struct TimetablesSheet: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var newCycle = 1
    @State private var newIsSemester = false
    @State private var semesterStart = Date()
    @State private var semesterWeeks = 18

    var body: some View {
        NavigationStack {
            List {
                Section("Расписания") {
                    ForEach(schedule.timetables) { tt in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(tt.name)
                                Text(describe(tt)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if tt.id == schedule.active?.id {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { schedule.activate(tt.id) }
                        .swipeActions {
                            Button("Удалить", role: .destructive) { schedule.delete(tt.id) }
                            if let json = try? TimetableImporter.exportJSON(tt) {
                                ShareLink(item: json) { Label("Экспорт", systemImage: "square.and.arrow.up") }
                            }
                        }
                    }
                }
                if let tt = schedule.active, tt.cycleLength > 1, case .simple = tt.mode {
                    Section {
                        Picker("Сейчас идёт", selection: Binding(
                            get: { tt.cycleIndex(of: .today()) },
                            set: { idx in schedule.updateActive { $0.setCycleIndex(idx, for: .today()) } }
                        )) {
                            Text("Неделя А").tag(0)
                            Text("Неделя Б").tag(1)
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("Чередование недель")
                    } footer: {
                        Text("Достаточно один раз указать, какая неделя сейчас.")
                    }
                }
                Section("Новое") {
                    TextField("Название, например «2 семестр»", text: $newName)
                    Picker("Недели", selection: $newCycle) {
                        Text("Одинаковые").tag(1)
                        Text("А / Б").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Toggle("Семестр с датами", isOn: $newIsSemester)
                    if newIsSemester {
                        DatePicker("Начало", selection: $semesterStart, displayedComponents: .date)
                        Stepper("Недель: \(semesterWeeks)", value: $semesterWeeks, in: 1...30)
                    }
                    Button("Создать") { create() }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Расписания")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }

    private func describe(_ tt: Timetable) -> String {
        var parts = ["\(tt.rules.count) пар"]
        if tt.cycleLength > 1 { parts.append("А/Б") }
        if let s = tt.mode.semester { parts.append("\(s.start.iso) – \(s.end.iso)") }
        return parts.joined(separator: " · ")
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        var tt: Timetable
        if newIsSemester {
            let start = LocalDay(date: semesterStart)
            tt = Timetable(name: name, mode: .semester(Semester(start: start, end: start.mondayOfWeek.adding(days: 7 * semesterWeeks - 1))), cycleLength: newCycle)
        } else {
            tt = Timetable(name: name, mode: .simple(anchorDay: .today()), cycleLength: newCycle)
        }
        // Reuse the current bell grid: most people keep it between terms.
        if let grid = schedule.active?.grid { tt.grid = grid }
        schedule.save(tt, makeActive: true)
        newName = ""
    }
}

struct AttendanceStatsView: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            let stats = schedule.attendanceStats(through: .today())
            List {
                if stats.isEmpty {
                    Text("Пока нет прошедших пар.").foregroundStyle(.secondary)
                }
                ForEach(stats, id: \.subjectID) { s in
                    let subject = schedule.active?.subject(id: s.subjectID)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Circle().fill(Color(hex: subject?.colorHex ?? "#888888")).frame(width: 8, height: 8)
                            Text(subject?.name ?? "—").font(.headline)
                            Spacer()
                            if let rate = s.rate {
                                Text("\(Int((rate * 100).rounded()))%").font(.headline.monospacedDigit())
                            }
                        }
                        if let rate = s.rate {
                            ProgressView(value: rate).tint(Color(hex: subject?.colorHex ?? "#888888"))
                        }
                        Text("Был \(s.present + s.late) · не был \(s.absent) · уваж. \(s.excused) · без отметки \(s.unmarked)")
                            .font(.caption).foregroundStyle(.secondary)
                        if let hint = s.marginHint() {
                            Text(hint).font(.caption)
                                .foregroundStyle(s.absencesLeft() == nil ? Color.red : Color.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Посещаемость")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}

/// Edit pair times, including explicit half boundaries.
struct BellGridEditor: View {
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var slots: [BellSlot] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach($slots) { $slot in
                    Section("\(slot.number) пара") {
                        TimeField(title: "Начало", time: $slot.start)
                        TimeField(title: "Конец", time: $slot.end)
                        TimeField(title: "Конец 1-й половины", time: Binding(
                            get: { slot.firstHalfEnd ?? slot.range(for: .firstHalf).end },
                            set: { slot.firstHalfEnd = $0 }))
                        TimeField(title: "Начало 2-й половины", time: Binding(
                            get: { slot.secondHalfStart ?? slot.range(for: .secondHalf).start },
                            set: { slot.secondHalfStart = $0 }))
                    }
                }
                .onDelete { slots.remove(atOffsets: $0) }
                Button("Добавить пару", systemImage: "plus") {
                    let last = slots.last
                    let start = last?.end.adding(minutes: 10) ?? TimeOfDay(hour: 9)
                    slots.append(BellSlot(number: (last?.number ?? 0) + 1, start: start, end: start.adding(minutes: 90)))
                }
            }
            .navigationTitle("Звонки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        schedule.updateActive { $0.grid = BellGrid(slots: slots) }
                        dismiss()
                    }
                }
            }
            .onAppear { slots = schedule.active?.grid.slots ?? [] }
        }
    }
}

struct TimeField: View {
    let title: String
    @Binding var time: TimeOfDay

    var body: some View {
        DatePicker(title, selection: Binding(
            get: { LocalDay.today().date(at: time) ?? Date() },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                time = TimeOfDay(hour: c.hour ?? 0, minute: c.minute ?? 0)
            }
        ), displayedComponents: .hourAndMinute)
    }
}
