import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

struct SettingsView: View {
    @Environment(ScheduleModel.self) private var schedule
    @State private var groqKey = Keychain.get(Keychain.Keys.groq) ?? ""
    @AppStorage("server.url") private var serverURL = ""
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
            Section {
                TextField("http://192.168.1.10:8080", text: $serverURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Свой сервер (необязательно)")
            } footer: {
                Text("Позже: синхронизация с Mac и автообновление через твой сервер.")
            }
            Section("Данные") {
                if let archive = try? makeArchive() {
                    ShareLink(item: archive, preview: SharePreview("Архив расписаний Omnia")) {
                        Label("Экспорт расписаний", systemImage: "square.and.arrow.up")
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

    /// All timetables in the import format, one JSON array. Re-importable one by one.
    private func makeArchive() throws -> String {
        let all = schedule.timetables.map(TimetableImporter.export)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try enc.encode(all), as: UTF8.self)
    }
}
