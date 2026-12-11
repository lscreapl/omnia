import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData
import OmniaServices

/// "Свой сервер" in Settings: address, token, manual and automatic sending.
struct ServerSyncSection: View {
    @Environment(\.modelContext) private var context
    @AppStorage(ServerSync.urlKey) private var serverURL = ""
    @AppStorage(ServerSync.autoKey) private var autoSend = false
    @AppStorage(ServerSync.lastSentKey) private var lastSent: Double = 0
    @State private var token = Keychain.get(ServerSync.tokenKey) ?? ""
    @State private var status: Status = .idle

    enum Status: Equatable {
        case idle, sending, sent(String), failed(String)
    }

    var body: some View {
        Section {
            TextField("http://192.168.1.10:8080", text: $serverURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Токен (если задан на сервере)", text: $token)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: token) { _, v in Keychain.set(v.trimmingCharacters(in: .whitespaces), for: ServerSync.tokenKey) }
            Button(action: send) {
                HStack {
                    Label("Отправить на сервер", systemImage: "arrow.up.circle")
                    Spacer()
                    if status == .sending { ProgressView() }
                }
            }
            .disabled(SyncClient.normalize(serverURL) == nil || status == .sending)
            Toggle("Отправлять автоматически", isOn: $autoSend)
        } header: {
            Text("Свой сервер (необязательно)")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        switch status {
        case .failed(let m): return m
        case .sent(let m): return m
        default:
            let base = "Расписания, задачи, входящие и тексты записей уходят на твой сервер, Omnia для Mac читает их оттуда."
            guard lastSent > 0 else { return base }
            let date = Date(timeIntervalSinceReferenceDate: lastSent)
            return base + " Последняя отправка: " + date.formatted(.relative(presentation: .named)) + "."
        }
    }

    private func send() {
        status = .sending
        Task {
            do {
                let info = try await ServerSync.send(context: context)
                status = .sent("Отправлено: \(ByteCountFormatter.string(fromByteCount: Int64(info.bytes), countStyle: .file)).")
            } catch let e as SyncClient.SyncError {
                status = .failed(e.description)
            } catch {
                status = .failed("Не удалось: \(error.localizedDescription)")
            }
        }
    }
}
