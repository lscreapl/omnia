import SwiftUI
import OmniaServices

struct MacSettingsView: View {
    @Environment(ArchiveModel.self) private var model
    @State private var test: String?
    @State private var testing = false
    @State private var groq = MacKeychain.get(MacSettingsView.groqKey) ?? ""
    static let groqKey = "groq.apiKey"

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                TextField("Адрес", text: $model.serverURL, prompt: Text("http://192.168.1.10:8080"))
                SecureField("Токен", text: $model.token, prompt: Text("если задан на сервере"))
                HStack {
                    Button("Проверить") {
                        testing = true
                        Task {
                            test = await model.testConnection()
                            testing = false
                            await model.refresh(force: true)
                        }
                    }
                    .disabled(!model.hasServer || testing)
                    if testing { ProgressView().controlSize(.small) }
                    if let test { Text(test).foregroundStyle(.secondary) }
                }
            } header: {
                Text("Свой сервер")
            } footer: {
                Text("Тот же адрес и токен, что в настройках Omnia на телефоне. Mac проверяет сервер каждые две минуты.")
                    .foregroundStyle(.secondary)
            }
            Section {
                SecureField("Ключ Groq", text: $groq, prompt: Text("gsk_…"))
                    .onChange(of: groq) { MacKeychain.set(groq, for: Self.groqKey) }
            } header: {
                Text("ИИ")
            } footer: {
                Text("Для «Спросить ИИ»: ответы и тесты по твоим конспектам. Ключ хранится в связке ключей этого Mac.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .padding(.vertical, 8)
    }
}
