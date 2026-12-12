import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Speech → text. Swappable: Groq today, a self-hosted server later.
public protocol TranscriptionProvider: Sendable {
    func transcribe(fileURL: URL, language: String?) async throws -> String
}

/// Text → short summary. Independent of transcription (different provider allowed).
public protocol SummaryProvider: Sendable {
    func summarize(_ text: String, instructions: String) async throws -> String
}

public enum ServiceError: Error, LocalizedError, Sendable, Equatable {
    case missingAPIKey
    case http(status: Int, body: String)
    case invalidResponse
    case fileTooLarge(bytes: Int)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey: "Не указан API-ключ"
        case .http(let s, let body): "Ошибка сервера \(s): \(body.prefix(200))"
        case .invalidResponse: "Непонятный ответ сервера"
        case .fileTooLarge(let b): "Файл слишком большой (\(b / 1_000_000) МБ)"
        }
    }

    /// Worth retrying later (network, rate limit, server errors).
    public var isTransient: Bool {
        switch self {
        case .http(let s, _): s == 429 || s >= 500
        case .invalidResponse: true
        default: false
        }
    }
}

public enum SummaryPrompts {
    public static let lecture = """
    Ты делаешь краткую сводку расшифровки аудиозаписи на русском языке.
    Формат: 1) Одна строка — о чём запись. 2) Главные мысли списком (до 7 пунктов).
    3) Строка «Задачи:», под ней каждое задание, срок или домашнее задание отдельной строкой,
    начиная с «- », со сроком словами, если он назван (например «- Конспект главы 4 к пятнице»).
    Если заданий не было, этот раздел не пиши.
    4) Строка «Термины:», под ней определения, которые прозвучали на лекции, каждое отдельной строкой
    в виде «- термин — определение» (коротко, до 15 слов). Если определений не было, этот раздел не пиши.
    Ничего не выдумывай.
    """
}
