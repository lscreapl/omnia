import Foundation

/// Which part of a pair a lesson occupies.
public enum LessonPart: String, Codable, Sendable, CaseIterable, Hashable {
    case full
    case firstHalf
    case secondHalf

    public var titleRu: String {
        switch self {
        case .full: "Вся пара"
        case .firstHalf: "1-я половина"
        case .secondHalf: "2-я половина"
        }
    }
}

/// One numbered pair in the bell schedule ("2-я пара, 10:40–12:10").
/// Half boundaries are explicit, because a pair can contain a break
/// (09:00–09:45 · 09:50–10:35) and halving the duration would be wrong.
public struct BellSlot: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var number: Int
    public var start: TimeOfDay
    public var end: TimeOfDay
    public var firstHalfEnd: TimeOfDay?
    public var secondHalfStart: TimeOfDay?

    public init(
        id: UUID = UUID(),
        number: Int,
        start: TimeOfDay,
        end: TimeOfDay,
        firstHalfEnd: TimeOfDay? = nil,
        secondHalfStart: TimeOfDay? = nil
    ) {
        self.id = id
        self.number = number
        self.start = start
        self.end = end
        self.firstHalfEnd = firstHalfEnd
        self.secondHalfStart = secondHalfStart
    }

    public var range: TimeRange { TimeRange(start: start, end: end) }

    /// Midpoint fallback when the grid doesn't define half boundaries.
    private var midpoint: TimeOfDay { TimeOfDay(minutes: (start.minutes + end.minutes) / 2) }

    public func range(for part: LessonPart) -> TimeRange {
        switch part {
        case .full:
            return range
        case .firstHalf:
            return TimeRange(start: start, end: firstHalfEnd ?? midpoint)
        case .secondHalf:
            return TimeRange(start: secondHalfStart ?? firstHalfEnd ?? midpoint, end: end)
        }
    }

    public var title: String { "\(number) пара" }
}

/// The bell schedule: numbered pairs with their times.
public struct BellGrid: Hashable, Codable, Sendable {
    public private(set) var slots: [BellSlot]

    public init(slots: [BellSlot]) {
        self.slots = slots.sorted { $0.start < $1.start }
    }

    public func slot(id: UUID) -> BellSlot? { slots.first { $0.id == id } }
    public func slot(number: Int) -> BellSlot? { slots.first { $0.number == number } }

    public mutating func upsert(_ slot: BellSlot) {
        if let i = slots.firstIndex(where: { $0.id == slot.id }) {
            slots[i] = slot
        } else {
            slots.append(slot)
        }
        slots.sort { $0.start < $1.start }
    }

    public mutating func remove(id: UUID) {
        slots.removeAll { $0.id == id }
    }

    /// Full span of the grid, or nil when empty.
    public var span: TimeRange? {
        guard let first = slots.first else { return nil }
        let end = slots.map(\.end).max() ?? first.end
        return TimeRange(start: first.start, end: end)
    }

    /// Every distinct start/end/half time; the timetable draws a line at each one.
    public var boundaries: [TimeOfDay] {
        var set = Set<TimeOfDay>()
        for s in slots {
            set.insert(s.start)
            set.insert(s.end)
        }
        return set.sorted()
    }

    /// A typical Russian university grid: 7 pairs of 90 minutes, 45+45 with a 5 minute break inside.
    public static var standard: BellGrid {
        let starts: [(Int, Int)] = [(9, 0), (10, 40), (12, 40), (14, 20), (16, 0), (17, 40), (19, 20)]
        return BellGrid(slots: starts.enumerated().map { i, hm in
            let start = TimeOfDay(hour: hm.0, minute: hm.1)
            return BellSlot(
                number: i + 1,
                start: start,
                end: start.adding(minutes: 95),
                firstHalfEnd: start.adding(minutes: 45),
                secondHalfStart: start.adding(minutes: 50)
            )
        })
    }
}
