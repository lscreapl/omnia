import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

struct SettingsView: View {
    @Environment(ScheduleModel.self) private var schedule
    @State private var groqKey = Keychain.get(Keychain.Keys.groq) ?? ""
    @State private var showModules = false

    var body: some View {
        Form {
            Section {
                Button("Модули на главном экране", systemImage: "square.grid.2x2") { showModules = true }
                NavigationLink { ReminderSettingsView() } label: { Label("Напоминания", systemImage: "bell") }
            }
            Section {
                SecureField("gsk_…", text: $groqKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: groqKey) { _, v in Keychain.set(v.trimmingCharacters(in: .whitespaces), for: Keychain.Keys.groq) }
                Link("Получить бесплатный ключ", destination: URL(string: "https://console.groq.com/keys")!)
            } header: {
                Text("Groq: расшифровка и сводки")
            } footer: {
                Text("Ключ хранится только в связке ключей этого телефона.")
            }
            ServerSyncSection()
            Section("Данные") {
                if let archive = try? makeArchive() {
                    ShareLink(item: archive, preview: SharePreview("Архив расписаний Omnia")) {
                        Label("Экспорт расписаний", systemImage: "square.and.arrow.up")
                    }
                }
                if let ics = makeICS() {
                    ShareLink(item: ics, preview: SharePreview("Пары в календарь")) {
                        Label("Пары в Календарь (.ics)", systemImage: "calendar.badge.plus")
                    }
                }
                LabeledContent("Виджеты", value: AppGroup.isShared ? "Подключены" : "Нет App Group")
            }
            Section {
                LabeledContent("Версия", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")
            }
        }
        .navigationTitle("Настройки")
        .sheet(isPresented: $showModules) { ModulesSettingsView() }
    }

    /// The active timetable's lessons from today to the end of the semester (or 4 months) as an .ics file.
    private func makeICS() -> URL? {
        guard let tt = schedule.active else { return nil }
        let today = LocalDay.today()
        let end = tt.mode.semester.map { max($0.end, today) } ?? today.adding(days: 120)
        let lessons = schedule.lessons(from: today, through: min(end, today.adding(days: 200)))
        guard !lessons.isEmpty else { return nil }
        let text = ICSExporter.make(lessons: lessons, calendarName: "Omnia · \(tt.name)")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Omnia.ics")
        do { try text.write(to: url, atomically: true, encoding: .utf8) } catch { return nil }
        return url
    }

    /// All timetables in the import format, one JSON array. Re-importable one by one.
    private func makeArchive() throws -> String {
        let all = schedule.timetables.map(TimetableImporter.export)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try enc.encode(all), as: UTF8.self)
    }
}
