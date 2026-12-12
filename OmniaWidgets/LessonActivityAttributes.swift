import Foundation
import ActivityKit

/// Live Activity of the current (or about to start) lesson. Shared by the app and the widget.
nonisolated struct LessonActivityAttributes: ActivityAttributes, Sendable {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var start: Date
        var end: Date
        var room: String?
        /// "Дальше: Физика в 12:20"
        var next: String?
    }

    var lessonID: UUID
    var title: String
    var colorHex: String
}
