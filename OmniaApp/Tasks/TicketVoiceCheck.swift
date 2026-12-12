import SwiftUI
import AVFoundation
import Observation
import OmniaData
import OmniaDomain
import OmniaServices

/// A short throwaway recording of the student answering a ticket aloud.
@Observable
final class AnswerRecorder {
    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    private var recorder: AVAudioRecorder?
    private var timer: Timer?

    func start() async -> String? {
        guard !isRecording else { return nil }
        guard await AVAudioApplication.requestRecordPermission() else {
            return "Нет доступа к микрофону. Разреши его в Настройках."
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ticket-\(UUID().uuidString).m4a")
            let r = try AVAudioRecorder(url: url, settings: VoiceRecorder.settings)
            guard r.record() else { return "Не удалось начать запись" }
            recorder = r
            isRecording = true
            elapsed = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.elapsed = self?.recorder?.currentTime ?? 0 }
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func stop() -> URL? {
        timer?.invalidate()
        timer = nil
        guard let r = recorder else { return nil }
        r.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return r.url
    }

    func cancel() {
        if let url = stop() { try? FileManager.default.removeItem(at: url) }
    }
}

/// "Ответить вслух" inside the ticket drill: record → transcribe → AI examiner's mark and comments.
struct TicketVoiceCheck: View {
    let ticket: ExamTicket
    /// Called with the examiner's suggestion so the drill can highlight it.
    var onVerdict: (TicketCheck.Verdict) -> Void = { _ in }
    @State private var recorder = AnswerRecorder()
    @State private var checking = false
    @State private var verdict: TicketCheck.Verdict?
    @State private var transcript: String?
    @State private var message: String?

    var body: some View {
        VStack(spacing: 10) {
            if let v = verdict {
                VStack(alignment: .leading, spacing: 6) {
                    if let m = v.mark {
                        Text("Оценка \(m)").font(.headline).foregroundStyle(m >= 4 ? .green : m == 3 ? .orange : .red)
                    }
                    if !v.feedback.isEmpty { Text(v.feedback).font(.callout) }
                    if let t = transcript {
                        DisclosureGroup("Что распознано") { Text(t).font(.footnote).foregroundStyle(.secondary) }
                            .font(.footnote)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            } else if checking {
                ProgressView("Проверяю ответ…")
            } else if recorder.isRecording {
                Button {
                    Task { await finish() }
                } label: {
                    Label("Закончить · \(Duration.seconds(recorder.elapsed).formatted(.time(pattern: .minuteSecond)))",
                          systemImage: "stop.circle.fill")
                }
                .buttonStyle(.borderedProminent).tint(.red)
            } else {
                Button("Ответить вслух", systemImage: "mic") {
                    Task { message = await recorder.start() }
                }
                .buttonStyle(.bordered)
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
        }
        .padding(.horizontal)
        .onDisappear { recorder.cancel() }
    }

    private func finish() async {
        guard let url = recorder.stop() else { return }
        defer { try? FileManager.default.removeItem(at: url) }
        guard recorder.elapsed >= 2 else {
            message = "Слишком коротко — расскажи ответ подробнее."
            return
        }
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else {
            message = "Для проверки нужен ключ Groq в настройках."
            return
        }
        checking = true
        defer { checking = false }
        do {
            let client = GroqClient(apiKey: key)
            let text = try await client.transcribe(fileURL: url)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                message = "Не удалось разобрать речь. Попробуй ещё раз."
                return
            }
            transcript = text
            let reply = try await client.chat(system: TicketCheck.system, user: TicketCheck.request(ticket: ticket, transcript: text))
            let v = TicketCheck.parse(reply)
            verdict = v
            message = nil
            onVerdict(v)
        } catch {
            message = "Проверка не удалась: \(error.localizedDescription)"
        }
    }
}
