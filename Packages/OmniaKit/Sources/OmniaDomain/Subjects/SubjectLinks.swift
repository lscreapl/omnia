import Foundation

/// A useful link for a subject: course page, chat, drive folder, video call.
public struct SubjectLink: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var url: URL

    public init(id: UUID = UUID(), title: String, url: URL) {
        self.id = id
        self.title = title
        self.url = url
    }

    /// SF Symbol by kind of service.
    public var symbol: String {
        switch SubjectLinks.kind(of: url) {
        case .chat: "bubble.left.and.bubble.right"
        case .call: "video"
        case .drive: "folder"
        case .course: "graduationcap"
        case .other: "link"
        }
    }
}

public enum SubjectLinks {
    public enum Kind: Sendable { case chat, call, drive, course, other }

    /// Accepts "t.me/group", "https://…", text with a link inside; nil if there is no link.
    public static func url(from text: String) -> URL? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let candidate = raw.split(whereSeparator: \.isWhitespace).map(String.init)
            .first { $0.contains("://") || ($0.contains(".") && !$0.hasPrefix(".") && !$0.hasSuffix(".")) } ?? raw
        let withScheme = candidate.contains("://") ? candidate : "https://" + candidate
        guard let url = URL(string: withScheme), let host = url.host, host.contains("."),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    public static func kind(of url: URL) -> Kind {
        let h = (url.host ?? "").lowercased()
        if ["t.me", "telegram.me", "chat.whatsapp.com", "vk.me", "discord.gg", "discord.com"].contains(where: { h == $0 || h.hasSuffix("." + $0) }) { return .chat }
        if ["zoom.us", "meet.google.com", "teams.microsoft.com", "telemost.yandex.ru", "webinar.ru", "mts-link.ru"].contains(where: { h == $0 || h.hasSuffix("." + $0) }) { return .call }
        if ["drive.google.com", "docs.google.com", "disk.yandex.ru", "cloud.mail.ru", "onedrive.live.com", "dropbox.com"].contains(where: { h == $0 || h.hasSuffix("." + $0) }) { return .drive }
        if h.contains("moodle") || h.contains("lms") || h.contains("classroom.google") || h.contains("stepik") || h.contains("edu") { return .course }
        return .other
    }

    /// A short default title from the service: "Чат", "Созвон", "Материалы", "Курс", or the host.
    public static func defaultTitle(for url: URL) -> String {
        switch kind(of: url) {
        case .chat: "Чат"
        case .call: "Созвон"
        case .drive: "Материалы"
        case .course: "Курс"
        case .other:
            (url.host ?? url.absoluteString).replacingOccurrences(of: "www.", with: "")
        }
    }
}
