import Foundation
import OmniaDomain

/// Shared container between the app and the widget extension.
///
/// SideStore/AltStore re-sign the app with your own Apple ID and rename the
/// App Group (adding a team suffix). They write the real identifiers into the
/// `ALTAppGroups` Info.plist key, so we read that first and fall back to the
/// identifier from the entitlements.
public enum AppGroup {
    public static let defaultIdentifier = "group.com.lscreapl.omnia"

    public static var identifiers: [String] {
        var ids = (Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
        if !ids.contains(defaultIdentifier) { ids.append(defaultIdentifier) }
        return ids
    }

    /// First App Group container that actually exists, or the app's own Application Support as a last resort.
    public static var containerURL: URL {
        #if os(iOS) || os(macOS) || os(watchOS) || os(tvOS) || os(visionOS)
        for id in identifiers {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                return url
            }
        }
        #endif
        let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    public static var isShared: Bool {
        #if os(iOS) || os(macOS)
        return identifiers.contains { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
        #else
        return false
        #endif
    }
}

/// Reads and writes `WidgetSnapshot` in the App Group.
public enum SnapshotStore {
    public static var url: URL { AppGroup.containerURL.appendingPathComponent(WidgetSnapshot.fileName) }

    public static func write(_ snapshot: WidgetSnapshot, to url: URL = SnapshotStore.url) throws {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(snapshot).write(to: url, options: [.atomic])
    }

    public static func read(from url: URL = SnapshotStore.url) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(WidgetSnapshot.self, from: data)
    }
}

/// Where audio files live. Not in the App Group: the widget never needs them.
public enum RecordingFiles {
    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func url(for fileName: String) -> URL {
        directory.appendingPathComponent(fileName)
    }

    public static func newFileName(id: UUID) -> String { "\(id.uuidString).m4a" }
}
