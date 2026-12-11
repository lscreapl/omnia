import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Groq (OpenAI-compatible) client: Whisper transcription and chat completions.
/// Docs: https://console.groq.com/docs/speech-to-text
public struct GroqClient: TranscriptionProvider, SummaryProvider {
    public static let defaultTranscriptionModel = "whisper-large-v3-turbo"
    public static let defaultSummaryModel = "openai/gpt-oss-120b"
    /// Groq's free-tier upload limit for audio.
    public static let maxUploadBytes = 25 * 1_000_000

    public var apiKey: String
    public var baseURL: URL
    public var transcriptionModel: String
    public var summaryModel: String
    private let session: URLSession

    public init(
        apiKey: String,
        baseURL: URL = URL(string: "https://api.groq.com/openai/v1")!,
        transcriptionModel: String = GroqClient.defaultTranscriptionModel,
        summaryModel: String = GroqClient.defaultSummaryModel,
        session: URLSession = .shared
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.transcriptionModel = transcriptionModel
        self.summaryModel = summaryModel
        self.session = session
    }

    // MARK: Transcription

    public func transcribe(fileURL: URL, language: String? = "ru") async throws -> String {
        guard !apiKey.isEmpty else { throw ServiceError.missingAPIKey }
        let audio = try Data(contentsOf: fileURL)
        guard audio.count <= Self.maxUploadBytes else { throw ServiceError.fileTooLarge(bytes: audio.count) }

        var form = MultipartForm()
        form.addField("model", transcriptionModel)
        form.addField("response_format", "json")
        form.addField("temperature", "0")
        if let language { form.addField("language", language) }
        form.addFile("file", fileName: fileURL.lastPathComponent, mimeType: Self.mimeType(for: fileURL), data: audio)

        var req = URLRequest(url: baseURL.appendingPathComponent("audio/transcriptions"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        req.httpBody = form.finalize()
        req.timeoutInterval = 300

        struct Response: Decodable { let text: String }
        let data = try await send(req)
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { throw ServiceError.invalidResponse }
        return r.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "m4a", "mp4": "audio/mp4"
        case "mp3": "audio/mpeg"
        case "wav": "audio/wav"
        case "ogg", "opus": "audio/ogg"
        case "webm": "audio/webm"
        case "flac": "audio/flac"
        default: "application/octet-stream"
        }
    }

    // MARK: Chat

    public func summarize(_ text: String, instructions: String = SummaryPrompts.lecture) async throws -> String {
        try await chat(system: instructions, user: text)
    }

    public func chat(system: String, user: String) async throws -> String {
        guard !apiKey.isEmpty else { throw ServiceError.missingAPIKey }
        struct Message: Codable { let role: String; let content: String }
        struct Body: Encodable { let model: String; let messages: [Message]; let temperature: Double }
        struct Response: Decodable {
            struct Choice: Decodable { let message: Message }
            let choices: [Choice]
        }
        var req = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(Body(
            model: summaryModel,
            messages: [Message(role: "system", content: system), Message(role: "user", content: user)],
            temperature: 0.2
        ))
        req.timeoutInterval = 120
        let data = try await send(req)
        guard let r = try? JSONDecoder().decode(Response.self, from: data), let first = r.choices.first else {
            throw ServiceError.invalidResponse
        }
        return first.message.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Transport

    private func send(_ req: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw ServiceError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        return data
    }
}

/// multipart/form-data builder.
public struct MultipartForm: Sendable {
    public let boundary: String
    private var body = Data()

    public init(boundary: String = "omnia-\(UUID().uuidString)") {
        self.boundary = boundary
    }

    public var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    public mutating func addField(_ name: String, _ value: String) {
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
    }

    public mutating func addFile(_ name: String, fileName: String, mimeType: String, data: Data) {
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"; filename=\"\(fileName)\"\r\nContent-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n".utf8))
    }

    public func finalize() -> Data {
        var out = body
        out.append(Data("--\(boundary)--\r\n".utf8))
        return out
    }
}
