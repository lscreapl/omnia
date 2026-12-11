import Foundation

/// Geometry of the vertical time axis, shared by the app and tests.
public struct TimelineLayout: Sendable, Hashable {
    public var range: TimeRange
    public var height: Double
    /// Extra space above the first and below the last line, so labels aren't clipped.
    public var padding: Double

    public init(range: TimeRange, height: Double, padding: Double = 10) {
        self.range = range
        self.height = height
        self.padding = padding
    }

    public var pointsPerMinute: Double {
        let usable = max(1, height - padding * 2)
        return usable / Double(max(1, range.durationMinutes))
    }

    public func y(_ t: TimeOfDay) -> Double {
        padding + Double(t.minutes - range.start.minutes) * pointsPerMinute
    }

    public func frame(_ r: TimeRange) -> (y: Double, height: Double) {
        (y(r.start), Double(r.durationMinutes) * pointsPerMinute)
    }

    public func time(atY y: Double) -> TimeOfDay {
        TimeOfDay(minutes: range.start.minutes + Int(((y - padding) / pointsPerMinute).rounded()))
    }

    public enum LabelAnchor: Sendable, Hashable {
        /// Vertically centered on the line.
        case center
        /// Bottom edge sits on the line (label above it).
        case above
        /// Top edge sits on the line (label below it).
        case below
    }

    public struct AxisLabel: Sendable, Hashable {
        public var time: TimeOfDay
        public var y: Double
        public var anchor: LabelAnchor

        /// Center y of the label box for a given label height.
        public func centerY(labelHeight: Double) -> Double {
            switch anchor {
            case .center: y
            case .above: y - labelHeight / 2
            case .below: y + labelHeight / 2
            }
        }
    }

    /// Places a label at each boundary. When two lines are closer than one label
    /// height (10:35 end, 10:40 start) the earlier label goes above its line and the
    /// later one below, so they never overlap.
    public func axisLabels(for boundaries: [TimeOfDay], labelHeight: Double) -> [AxisLabel] {
        let sorted = Array(Set(boundaries)).sorted().filter { $0 >= range.start && $0 <= range.end }
        var labels = sorted.map { AxisLabel(time: $0, y: y($0), anchor: .center) }
        guard labels.count > 1 else { return labels }
        for i in 1..<labels.count where labels[i].y - labels[i - 1].y < labelHeight {
            if labels[i - 1].anchor == .below {
                // Previous one already pushed down: can't go above, keep center to minimize overlap.
                labels[i].anchor = .below
            } else {
                labels[i - 1].anchor = .above
                labels[i].anchor = .below
            }
        }
        return labels
    }
}
