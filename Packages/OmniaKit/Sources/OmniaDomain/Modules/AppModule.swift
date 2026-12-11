import Foundation

/// Mini-apps inside Omnia. Each one can be switched off and reordered on the home screen.
public enum AppModule: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case schedule
    case tasks
    case inbox
    case voice
    case weather

    public var id: String { rawValue }

    public var titleRu: String {
        switch self {
        case .schedule: "Расписание"
        case .tasks: "Задачи"
        case .inbox: "Входящие"
        case .voice: "Диктофон"
        case .weather: "Погода"
        }
    }

    public var subtitleRu: String {
        switch self {
        case .schedule: "Пары, переносы, посещаемость"
        case .tasks: "Домашка и напоминания"
        case .inbox: "Быстрые заметки"
        case .voice: "Запись и расшифровка"
        case .weather: "Прогноз перед выходом"
        }
    }

    /// SF Symbol name
    public var symbol: String {
        switch self {
        case .schedule: "calendar.day.timeline.left"
        case .tasks: "checklist"
        case .inbox: "tray"
        case .voice: "waveform"
        case .weather: "cloud.sun"
        }
    }
}

/// Order and on/off state of modules. Stored as JSON in UserDefaults.
public struct ModuleSettings: Codable, Sendable, Hashable {
    public var order: [AppModule]
    public var disabled: Set<AppModule>

    public init(order: [AppModule] = AppModule.allCases, disabled: Set<AppModule> = []) {
        self.order = order
        self.disabled = disabled
        normalize()
    }

    /// Adds modules introduced in newer versions and drops unknown duplicates.
    public mutating func normalize() {
        var seen = Set<AppModule>()
        order = order.filter { seen.insert($0).inserted }
        for m in AppModule.allCases where !seen.contains(m) { order.append(m) }
    }

    public var enabled: [AppModule] { order.filter { !disabled.contains($0) } }

    public func isEnabled(_ m: AppModule) -> Bool { !disabled.contains(m) }

    public mutating func set(_ m: AppModule, enabled: Bool) {
        if enabled { disabled.remove(m) } else { disabled.insert(m) }
    }

    public static let defaultsKey = "omnia.modules.v1"
}
