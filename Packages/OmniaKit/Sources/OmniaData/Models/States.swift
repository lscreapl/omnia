import Foundation

public enum RecordingState: String, Codable, Sendable, CaseIterable {
    /// Saved locally, waiting for transcription.
    case recorded
    case transcribing
    case transcribed
    case summarizing
    case done
    case failed

    public var titleRu: String {
        switch self {
        case .recorded: "Ждёт расшифровки"
        case .transcribing: "Расшифровка…"
        case .transcribed: "Расшифровано"
        case .summarizing: "Сводка…"
        case .done: "Готово"
        case .failed: "Ошибка"
        }
    }
}

public enum JobKind: String, Codable, Sendable {
    case transcribe
    case summarize
}

/// Retry delays for the job queue: 10s, 1m, 5m, 30m, then hourly.
public enum Backoff {
    public static func delay(afterAttempt attempt: Int) -> TimeInterval {
        switch attempt {
        case ..<1: 0
        case 1: 10
        case 2: 60
        case 3: 300
        case 4: 1800
        default: 3600
        }
    }
}
