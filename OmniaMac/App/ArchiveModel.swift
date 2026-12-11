import Foundation
import Observation
import OmniaDomain
import OmniaServices

/// The archive shown by the Mac: cached on disk, refreshed from the user's server.
@Observable
final class ArchiveModel {
    static let urlKey = "server.url"
    static let tokenKey = "server.token"
    static let refreshInterval: Duration = .seconds(120)

    private(set) var archive: OmniaArchive?
    private(set) var isLoading = false
    private(set) var lastError: String?
    private var etag: String?
    private var started = false

    var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: Self.urlKey); etag = nil }
    }
    var token: String {
        didSet { MacKeychain.set(token, for: Self.tokenKey); etag = nil }
    }

    var hasServer: Bool { SyncClient.normalize(serverURL) != nil }

    init() {
        serverURL = UserDefaults.standard.string(forKey: Self.urlKey) ?? ""
        token = MacKeychain.get(Self.tokenKey) ?? ""
        if let data = try? Data(contentsOf: Self.cacheURL), let a = try? OmniaArchive.decode(data) {
            archive = a
        }
    }

    /// Loads once at launch, then polls while the app runs.
    func start() async {
        guard !started else { return }
        started = true
        while !Task.isCancelled {
            await refresh(force: false)
            try? await Task.sleep(for: Self.refreshInterval)
        }
    }

    func refresh(force: Bool) async {
        guard let client = SyncClient(address: serverURL, token: token), !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            if let result = try await client.download(ifNoneMatch: force ? nil : etag) {
                apply(result.archive, data: result.data)
                etag = result.etag
            }
            lastError = nil
        } catch let e as SyncClient.SyncError {
            lastError = e == .noArchive ? nil : e.description
        } catch let e as ArchiveError {
            lastError = e.description
        } catch {
            lastError = "Сервер недоступен"
        }
    }

    func importFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            apply(try OmniaArchive.decode(data), data: data)
            lastError = nil
        } catch let e as ArchiveError {
            lastError = e.description
        } catch {
            lastError = error.localizedDescription
        }
    }

    func testConnection() async -> String {
        guard let client = SyncClient(address: serverURL, token: token) else { return "Неверный адрес" }
        do {
            guard try await client.health() else { return "Сервер ответил ошибкой" }
            let info = try await client.info()
            return "Работает. Архив от \(info.exportedAt.formatted(date: .abbreviated, time: .shortened))"
        } catch SyncClient.SyncError.noArchive {
            return "Работает, архива пока нет"
        } catch let e as SyncClient.SyncError {
            return e.description
        } catch {
            return "Сервер недоступен: \(error.localizedDescription)"
        }
    }

    private func apply(_ a: OmniaArchive, data: Data) {
        archive = a
        try? FileManager.default.createDirectory(at: Self.cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.cacheURL, options: .atomic)
    }

    static var cacheURL: URL {
        URL.applicationSupportDirectory.appending(path: "Omnia", directoryHint: .isDirectory).appending(path: "archive.json")
    }
}
