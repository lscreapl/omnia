import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import OmniaDomain

/// Talks to the user's own Omnia server (see `Server/`).
/// API: `PUT /v1/archive`, `GET /v1/archive`, `GET /v1/archive/info`, `GET /health`.
public struct SyncClient: Sendable {
    public var baseURL: URL
    public var token: String?
    private let session: URLSession

    public init(baseURL: URL, token: String? = nil, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.token = token.flatMap { $0.isEmpty ? nil : $0 }
        self.session = session
    }

    /// Accepts "192.168.1.10:8080", "http://host:8080/", "https://omnia.example.com".
    public init?(address: String, token: String? = nil, session: URLSession = .shared) {
        guard let url = Self.normalize(address) else { return nil }
        self.init(baseURL: url, token: token, session: session)
    }

    public static func normalize(_ address: String) -> URL? {
        var s = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else { return nil }
        return url
    }

    public enum SyncError: Error, Equatable, Sendable, CustomStringConvertible {
        case unauthorized
        case noArchive
        case rejected(status: Int, message: String)
        case invalidResponse

        public var description: String {
            switch self {
            case .unauthorized: "Сервер не принял токен"
            case .noArchive: "На сервере ещё нет архива"
            case .rejected(let status, let message): "Сервер ответил \(status): \(message)"
            case .invalidResponse: "Непонятный ответ сервера"
            }
        }
    }

    // MARK: Requests (built separately so they can be tested without a network)

    public func request(_ method: String, _ path: String) -> URLRequest {
        var req = URLRequest(url: baseURL.appendingPathComponent(path))
        req.httpMethod = method
        req.timeoutInterval = 60
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        return req
    }

    public func uploadRequest(_ body: Data) -> URLRequest {
        var req = request("PUT", "v1/archive")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return req
    }

    // MARK: Calls

    public func health() async throws -> Bool {
        let (_, status) = try await send(request("GET", "health"))
        return status == 200
    }

    @discardableResult
    public func upload(_ archive: OmniaArchive) async throws -> ArchiveInfo {
        let (data, status) = try await send(uploadRequest(try archive.encoded()))
        try Self.check(status, data)
        guard let info = try? OmniaArchive.makeDecoder().decode(ArchiveInfo.self, from: data) else { throw SyncError.invalidResponse }
        return info
    }

    public func info() async throws -> ArchiveInfo {
        let (data, status) = try await send(request("GET", "v1/archive/info"))
        try Self.check(status, data)
        guard let info = try? OmniaArchive.makeDecoder().decode(ArchiveInfo.self, from: data) else { throw SyncError.invalidResponse }
        return info
    }

    /// Downloads the latest archive. Returns nil when it hasn't changed since `etag`.
    public func download(ifNoneMatch etag: String? = nil) async throws -> (archive: OmniaArchive, data: Data, etag: String?)? {
        var req = request("GET", "v1/archive")
        if let etag { req.setValue("\"\(etag)\"", forHTTPHeaderField: "If-None-Match") }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw SyncError.invalidResponse }
        if http.statusCode == 304 { return nil }
        try Self.check(http.statusCode, data)
        let tag = http.value(forHTTPHeaderField: "ETag")?.trimmingCharacters(in: CharacterSet(charactersIn: "\"W/"))
        return (try OmniaArchive.decode(data), data, tag)
    }

    private func send(_ req: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw SyncError.invalidResponse }
        return (data, http.statusCode)
    }

    static func check(_ status: Int, _ data: Data) throws {
        switch status {
        case 200..<300: return
        case 401, 403: throw SyncError.unauthorized
        case 404: throw SyncError.noArchive
        default:
            let text = String(decoding: data.prefix(300), as: UTF8.self)
            throw SyncError.rejected(status: status, message: text)
        }
    }
}
