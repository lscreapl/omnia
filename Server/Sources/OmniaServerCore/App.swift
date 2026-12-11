import Foundation
import Hummingbird
import Logging
import OmniaDomain

public struct ServerConfig: Sendable {
    public var host: String
    public var port: Int
    public var dataDirectory: URL
    /// When set, every `/v1` call needs `Authorization: Bearer <token>`.
    public var token: String?
    public var historyLimit: Int
    public var maxUploadBytes: Int

    public init(host: String = "0.0.0.0", port: Int = 8080, dataDirectory: URL, token: String? = nil,
                historyLimit: Int = 20, maxUploadBytes: Int = 64 * 1024 * 1024) {
        self.host = host
        self.port = port
        self.dataDirectory = dataDirectory
        self.token = token.flatMap { $0.isEmpty ? nil : $0 }
        self.historyLimit = historyLimit
        self.maxUploadBytes = maxUploadBytes
    }

    /// OMNIA_HOST, OMNIA_PORT, OMNIA_DATA, OMNIA_TOKEN, OMNIA_HISTORY, OMNIA_MAX_MB.
    public static func fromEnvironment(_ env: [String: String] = ProcessInfo.processInfo.environment) -> ServerConfig {
        ServerConfig(
            host: env["OMNIA_HOST"] ?? "0.0.0.0",
            port: env["OMNIA_PORT"].flatMap(Int.init) ?? 8080,
            dataDirectory: URL(fileURLWithPath: env["OMNIA_DATA"] ?? "./omnia-data", isDirectory: true),
            token: env["OMNIA_TOKEN"],
            historyLimit: env["OMNIA_HISTORY"].flatMap(Int.init) ?? 20,
            maxUploadBytes: (env["OMNIA_MAX_MB"].flatMap(Int.init) ?? 64) * 1024 * 1024
        )
    }
}

/// Rejects `/v1` calls without the configured bearer token.
struct TokenMiddleware<Context: RequestContext>: RouterMiddleware {
    let token: String?

    func handle(_ request: Request, context: Context, next: (Request, Context) async throws -> Response) async throws -> Response {
        guard let token else { return try await next(request, context) }
        guard let header = request.headers[.authorization], Self.matches(header, token) else {
            throw HTTPError(.unauthorized, message: "Нужен токен: Authorization: Bearer …")
        }
        return try await next(request, context)
    }

    /// Constant-time comparison of the bearer value.
    static func matches(_ header: String, _ token: String) -> Bool {
        let prefix = "Bearer "
        guard header.hasPrefix(prefix) else { return false }
        let given = Array(header.dropFirst(prefix.count).utf8)
        let expected = Array(token.utf8)
        guard given.count == expected.count else { return false }
        var diff: UInt8 = 0
        for (a, b) in zip(given, expected) { diff |= a ^ b }
        return diff == 0
    }
}

public func buildRouter(store: ArchiveStore, config: ServerConfig) -> Router<BasicRequestContext> {
    let router = Router()
    router.add(middleware: LogRequestsMiddleware(.info))

    router.get("health") { _, _ in "ok" }

    router.get("/") { _, _ -> Response in
        var lines = ["Omnia server"]
        if let latest = try await store.latest() {
            lines.append("Архив от \(latest.info.device.isEmpty ? "устройства" : latest.info.device), получен \(ISO8601DateFormatter().string(from: latest.info.receivedAt)), \(latest.info.bytes) байт")
        } else {
            lines.append("Архива пока нет: отправь его с телефона (Настройки → Свой сервер).")
        }
        return text(lines.joined(separator: "\n") + "\n")
    }

    let v1 = router.group("v1").add(middleware: TokenMiddleware(token: config.token))

    v1.put("archive") { request, _ -> Response in
        let buffer = try await request.body.collect(upTo: config.maxUploadBytes)
        let data = Data(buffer.readableBytesView)
        do {
            let info = try await store.put(data)
            return try json(info, status: .ok)
        } catch let error as ArchiveError {
            throw HTTPError(.unprocessableContent, message: error.description)
        }
    }

    v1.get("archive") { request, _ -> Response in
        guard let latest = try await store.latest() else { throw HTTPError(.notFound, message: "Архива пока нет") }
        let etag = "\"\(latest.info.etag)\""
        if let match = request.headers[.ifNoneMatch], match.split(separator: ",").contains(where: { $0.trimmingCharacters(in: .whitespaces) == etag }) {
            return Response(status: .notModified, headers: [.eTag: etag])
        }
        return Response(
            status: .ok,
            headers: [.contentType: "application/json", .eTag: etag, .cacheControl: "no-cache"],
            body: ResponseBody(byteBuffer: ByteBuffer(bytes: latest.data))
        )
    }

    v1.get("archive/info") { _, _ -> Response in
        guard let latest = try await store.latest() else { throw HTTPError(.notFound, message: "Архива пока нет") }
        return try json(latest.info, status: .ok)
    }

    return router
}

public func buildApplication(config: ServerConfig) throws -> some ApplicationProtocol {
    let store = try ArchiveStore(directory: config.dataDirectory, historyLimit: config.historyLimit)
    var logger = Logger(label: "omnia-server")
    logger.logLevel = .info
    return Application(
        router: buildRouter(store: store, config: config),
        configuration: .init(address: .hostname(config.host, port: config.port), serverName: "omnia-server"),
        logger: logger
    )
}

private func json(_ value: some Encodable, status: HTTPResponse.Status) throws -> Response {
    let data = try OmniaArchive.makeEncoder().encode(value)
    return Response(status: status, headers: [.contentType: "application/json"],
                    body: ResponseBody(byteBuffer: ByteBuffer(bytes: data)))
}

private func text(_ s: String) -> Response {
    Response(status: .ok, headers: [.contentType: "text/plain; charset=utf-8"],
             body: ResponseBody(byteBuffer: ByteBuffer(string: s)))
}
