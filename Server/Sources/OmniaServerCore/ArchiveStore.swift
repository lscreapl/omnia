import Foundation
import OmniaDomain

/// Keeps the latest archive on disk plus a few older copies.
///
/// Layout of `directory`:
/// - `latest.json` — the archive exactly as uploaded
/// - `latest.info.json` — `ArchiveInfo`
/// - `history/<receivedAt>.json` — previous uploads, newest `historyLimit` kept
public actor ArchiveStore {
    public let directory: URL
    public let historyLimit: Int
    private var cached: (info: ArchiveInfo, data: Data)?
    private let fm = FileManager.default

    public init(directory: URL, historyLimit: Int = 20) throws {
        self.directory = directory
        self.historyLimit = max(0, historyLimit)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("history"), withIntermediateDirectories: true)
    }

    private var latestURL: URL { directory.appendingPathComponent("latest.json") }
    private var infoURL: URL { directory.appendingPathComponent("latest.info.json") }
    private var historyURL: URL { directory.appendingPathComponent("history") }

    /// Validates and stores an upload. Throws `ArchiveError` for anything that isn't an Omnia archive.
    public func put(_ data: Data, now: Date = Date()) throws -> ArchiveInfo {
        let header = try OmniaArchive.header(of: data)
        _ = try OmniaArchive.decode(data)
        let info = ArchiveInfo(receivedAt: now, exportedAt: header.exportedAt, device: header.device ?? "",
                               bytes: data.count, etag: Self.etag(of: data))
        if let current = try latest(), current.info.etag == info.etag {
            return current.info
        }
        if fm.fileExists(atPath: latestURL.path), historyLimit > 0, let old = try? load() {
            let name = Self.stamp(old.info.receivedAt) + ".json"
            try? old.data.write(to: historyURL.appendingPathComponent(name), options: .atomic)
            pruneHistory()
        }
        try data.write(to: latestURL, options: .atomic)
        try OmniaArchive.makeEncoder().encode(info).write(to: infoURL, options: .atomic)
        cached = (info, data)
        return info
    }

    public func latest() throws -> (info: ArchiveInfo, data: Data)? {
        if let cached { return cached }
        guard fm.fileExists(atPath: latestURL.path) else { return nil }
        let loaded = try load()
        cached = loaded
        return loaded
    }

    public func historyNames() -> [String] {
        ((try? fm.contentsOfDirectory(atPath: historyURL.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
    }

    private func load() throws -> (info: ArchiveInfo, data: Data) {
        let data = try Data(contentsOf: latestURL)
        if let infoData = try? Data(contentsOf: infoURL),
           let info = try? OmniaArchive.makeDecoder().decode(ArchiveInfo.self, from: infoData) {
            return (info, data)
        }
        // Info file lost: rebuild it from the archive itself.
        let header = try OmniaArchive.header(of: data)
        let info = ArchiveInfo(receivedAt: header.exportedAt, exportedAt: header.exportedAt, device: header.device ?? "",
                               bytes: data.count, etag: Self.etag(of: data))
        return (info, data)
    }

    private func pruneHistory() {
        let names = historyNames()
        guard names.count > historyLimit else { return }
        for name in names.prefix(names.count - historyLimit) {
            try? fm.removeItem(at: historyURL.appendingPathComponent(name))
        }
    }

    static func stamp(_ date: Date) -> String {
        let ms = Int64((date.timeIntervalSince1970 * 1000).rounded())
        return String(format: "%013lld", ms)
    }

    /// FNV-1a 64-bit, hex. Enough for change detection; not a security boundary.
    public static func etag(of data: Data) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash) + "-" + String(data.count, radix: 16)
    }
}
