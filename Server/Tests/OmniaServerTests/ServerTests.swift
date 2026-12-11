import Foundation
import Hummingbird
import HummingbirdTesting
import Testing
import OmniaDomain
@testable import OmniaServerCore

private func tempDir() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("omnia-test-\(UUID().uuidString)")
    return url
}

private func archive(device: String = "iPhone", note: String = "a") throws -> Data {
    let a = OmniaArchive(exportedAt: Date(timeIntervalSince1970: 1_800_000_000), device: device, activeTimetableID: nil,
                         timetables: [], inbox: [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, text: note, createdAt: Date(timeIntervalSince1970: 1_800_000_000))])
    return try a.encoded()
}

private func makeApp(token: String? = nil, dir: URL = tempDir(), history: Int = 2) throws -> some ApplicationProtocol {
    let config = ServerConfig(dataDirectory: dir, token: token, historyLimit: history, maxUploadBytes: 1024 * 1024)
    let store = try ArchiveStore(directory: dir, historyLimit: history)
    return Application(router: buildRouter(store: store, config: config))
}

@Suite struct ServerTests {
    @Test func healthAndEmptyState() async throws {
        try await makeApp().test(.router) { client in
            try await client.execute(uri: "/health", method: .get) { #expect($0.status == .ok) }
            try await client.execute(uri: "/v1/archive", method: .get) { #expect($0.status == .notFound) }
            try await client.execute(uri: "/", method: .get) { r in
                #expect(String(buffer: r.body).contains("Архива пока нет"))
            }
        }
    }

    @Test func uploadThenDownloadWithETag() async throws {
        let body = try archive()
        try await makeApp().test(.router) { client in
            let info = try await client.execute(uri: "/v1/archive", method: .put, body: ByteBuffer(bytes: body)) { r in
                #expect(r.status == .ok)
                return try OmniaArchive.makeDecoder().decode(ArchiveInfo.self, from: Data(r.body.readableBytesView))
            }
            #expect(info.device == "iPhone")
            #expect(info.bytes == body.count)

            let etag = try await client.execute(uri: "/v1/archive", method: .get) { r in
                #expect(r.status == .ok)
                #expect(Data(r.body.readableBytesView) == body)
                return r.headers[.eTag]
            }
            #expect(etag == "\"\(info.etag)\"")

            try await client.execute(uri: "/v1/archive", method: .get, headers: [.ifNoneMatch: etag!]) { r in
                #expect(r.status == .notModified)
            }
            try await client.execute(uri: "/v1/archive/info", method: .get) { r in
                #expect(r.status == .ok)
            }
        }
    }

    @Test func rejectsGarbage() async throws {
        try await makeApp().test(.router) { client in
            try await client.execute(uri: "/v1/archive", method: .put, body: ByteBuffer(string: "{\"hello\":1}")) { r in
                #expect(r.status == .unprocessableContent)
            }
            try await client.execute(uri: "/v1/archive", method: .put, body: ByteBuffer(repeating: 0x20, count: 2 * 1024 * 1024)) { r in
                #expect(r.status == .contentTooLarge)
            }
        }
    }

    @Test func tokenIsRequired() async throws {
        let body = try archive()
        try await makeApp(token: "s3cret").test(.router) { client in
            try await client.execute(uri: "/v1/archive", method: .put, body: ByteBuffer(bytes: body)) { #expect($0.status == .unauthorized) }
            try await client.execute(uri: "/v1/archive", method: .put, headers: [.authorization: "Bearer nope"], body: ByteBuffer(bytes: body)) {
                #expect($0.status == .unauthorized)
            }
            try await client.execute(uri: "/v1/archive", method: .put, headers: [.authorization: "Bearer s3cret"], body: ByteBuffer(bytes: body)) {
                #expect($0.status == .ok)
            }
            try await client.execute(uri: "/health", method: .get) { #expect($0.status == .ok) }
        }
    }

    @Test func keepsLimitedHistoryAndSurvivesRestart() async throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try ArchiveStore(directory: dir, historyLimit: 2)
        var t = Date(timeIntervalSince1970: 1_800_000_000)
        for i in 0..<5 {
            _ = try await store.put(try archive(note: "\(i)"), now: t)
            t += 60
        }
        // Same content again is a no-op.
        _ = try await store.put(try archive(note: "4"), now: t)
        #expect(await store.historyNames().count == 2)

        let reopened = try ArchiveStore(directory: dir, historyLimit: 2)
        let latest = try #require(try await reopened.latest())
        #expect(try OmniaArchive.decode(latest.data).inbox.first?.text == "4")
        #expect(latest.info.receivedAt == Date(timeIntervalSince1970: 1_800_000_240))
    }

    @Test func config() {
        let c = ServerConfig.fromEnvironment(["OMNIA_PORT": "9000", "OMNIA_TOKEN": "", "OMNIA_DATA": "/var/lib/omnia"])
        #expect(c.port == 9000)
        #expect(c.token == nil)
        #expect(c.dataDirectory.path == "/var/lib/omnia")
        #expect(TokenMiddleware<BasicRequestContext>.matches("Bearer abc", "abc"))
        #expect(!TokenMiddleware<BasicRequestContext>.matches("Bearer abcd", "abc"))
        #expect(!TokenMiddleware<BasicRequestContext>.matches("abc", "abc"))
    }
}
