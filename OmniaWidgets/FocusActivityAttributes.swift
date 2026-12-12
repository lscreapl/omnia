import Foundation
import ActivityKit

/// Live Activity of a running focus block. Shared by the app (starts/ends it) and the widget (draws it).
nonisolated struct FocusActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        var start: Date
        var end: Date
    }

    var title: String
}
