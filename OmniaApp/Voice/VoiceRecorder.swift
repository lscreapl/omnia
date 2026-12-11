import Foundation
import AVFoundation
import Observation
import UIKit
import SwiftData
import OmniaData
import OmniaDomain
import OmniaServices

/// Records AAC mono to a local file first; transcription is a separate, retryable job.
@Observable
final class VoiceRecorder: NSObject {
    private(set) var isRecording = false
    private(set) var elapsed: TimeInterval = 0
    private(set) var level: Float = 0
    var error: String?

    private var recorder: AVAudioRecorder?
    private var currentID: UUID?
    private var timer: Timer?

    /// 24 kHz / 48 kbit/s mono: ~22 MB per hour, good enough for lectures in a hall.
    static let settings: [String: Any] = [
        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
        AVSampleRateKey: 24_000,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 48_000,
        AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
    ]

    func start() async {
        guard !isRecording else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            error = "Нет доступа к микрофону. Разреши его в Настройках."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let id = UUID()
            let url = RecordingFiles.url(for: RecordingFiles.newFileName(id: id))
            let r = try AVAudioRecorder(url: url, settings: Self.settings)
            r.isMeteringEnabled = true
            guard r.record() else { throw NSError(domain: "Omnia", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось начать запись"]) }
            recorder = r
            currentID = id
            isRecording = true
            elapsed = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func tick() {
        guard let r = recorder else { return }
        r.updateMeters()
        elapsed = r.currentTime
        level = max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 50))
    }

    /// Stops and stores the recording + a transcription job. Returns the new record id.
    @discardableResult
    func stop(context: ModelContext, folder: String, lessons: [ResolvedLesson] = []) -> UUID? {
        guard let r = recorder, let id = currentID else { return nil }
        let duration = r.currentTime
        r.stop()
        timer?.invalidate()
        timer = nil
        recorder = nil
        currentID = nil
        isRecording = false
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        // A recording made during a lesson is named after it and goes to "Лекции".
        let end = Date()
        var title = end.formatted(.dateTime.day().month().hour().minute())
        var folder = folder
        if let lesson = LectureMatcher.lesson(start: end.addingTimeInterval(-duration), end: end, in: lessons) {
            let existing = Set(((try? context.fetch(FetchDescriptor<RecordingRecord>())) ?? []).map(\.title))
            title = LectureMatcher.title(for: lesson, existing: existing)
            if folder == "Общее" { folder = "Лекции" }
        }
        let record = RecordingRecord(id: id, title: title, fileName: RecordingFiles.newFileName(id: id), folder: folder, duration: duration)
        context.insert(record)
        context.insert(JobRecord(kind: .transcribe, targetID: id))
        try? context.save()
        return id
    }
}

/// Runs pending jobs (transcribe → summarize) with backoff. Survives app restarts because jobs are stored.
@Observable
final class VoiceJobRunner {
    private(set) var isRunning = false
    var autoSummarize = UserDefaults.standard.object(forKey: "voice.autoSummarize") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoSummarize, forKey: "voice.autoSummarize") }
    }

    func runPending(context: ModelContext) async {
        guard !isRunning else { return }
        guard let key = Keychain.get(Keychain.Keys.groq), !key.isEmpty else { return }
        isRunning = true
        defer { isRunning = false }

        // Keep going for a while if the user locks the screen mid-upload.
        let bg = UIApplication.shared.beginBackgroundTask(withName: "omnia.voice.jobs")
        defer { UIApplication.shared.endBackgroundTask(bg) }

        let client = GroqClient(apiKey: key)
        while true {
            let now = Date()
            let d = FetchDescriptor<JobRecord>(predicate: #Predicate { $0.notBefore <= now }, sortBy: [SortDescriptor(\.createdAt)])
            guard let job = try? context.fetch(d).first else { break }
            let target = job.targetID
            guard let rec = try? context.fetch(FetchDescriptor<RecordingRecord>(predicate: #Predicate { $0.id == target })).first else {
                context.delete(job)
                try? context.save()
                continue
            }
            do {
                switch job.kind {
                case .transcribe:
                    rec.state = .transcribing
                    try? context.save()
                    let text = try await client.transcribe(fileURL: RecordingFiles.url(for: rec.fileName), language: "ru")
                    rec.transcript = text
                    rec.state = .transcribed
                    if autoSummarize, text.count > 200 {
                        context.insert(JobRecord(kind: .summarize, targetID: rec.id))
                    } else {
                        rec.state = .done
                    }
                case .summarize:
                    rec.state = .summarizing
                    try? context.save()
                    rec.summary = try await client.summarize(rec.transcript ?? "", instructions: SummaryPrompts.lecture)
                    rec.state = .done
                }
                rec.errorMessage = nil
                context.delete(job)
            } catch {
                job.attempts += 1
                job.lastError = error.localizedDescription
                rec.errorMessage = error.localizedDescription
                let transient = (error as? ServiceError)?.isTransient ?? true
                if transient && job.attempts < 8 {
                    job.notBefore = Date().addingTimeInterval(Backoff.delay(afterAttempt: job.attempts))
                    rec.state = job.kind == .transcribe ? .recorded : .transcribed
                } else {
                    rec.state = .failed
                    context.delete(job)
                }
                try? context.save()
                break
            }
            try? context.save()
        }
    }
}
