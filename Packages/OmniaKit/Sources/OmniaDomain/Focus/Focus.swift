import Foundation

/// A focused study block ("помидор"), optionally for a task and/or a subject.
public struct FocusSession: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var subjectID: UUID?
    public var taskID: UUID?
    public var start: Date
    /// Planned length.
    public var plannedMinutes: Int
    /// Actual length once finished or stopped (nil while running).
    public var minutes: Int?

    public init(id: UUID = UUID(), title: String, subjectID: UUID? = nil, taskID: UUID? = nil,
                start: Date, plannedMinutes: Int, minutes: Int? = nil) {
        self.id = id
        self.title = title
        self.subjectID = subjectID
        self.taskID = taskID
        self.start = start
        self.plannedMinutes = plannedMinutes
        self.minutes = minutes
    }

    public var plannedEnd: Date { start.addingTimeInterval(TimeInterval(plannedMinutes * 60)) }

    public func isOver(at now: Date) -> Bool { now >= plannedEnd }

    /// Ends the session at `now`: counts the minutes actually spent, capped by the plan.
    public func finished(at now: Date) -> FocusSession {
        var s = self
        let spent = Int(now.timeIntervalSince(start) / 60)
        s.minutes = max(0, min(plannedMinutes, spent))
        return s
    }
}

public enum FocusStats {
    /// Shorter sessions are not worth keeping.
    public static let minimumMinutes = 5

    /// Minutes spent from `since` on, per subject (nil key = no subject).
    public static func minutesBySubject(_ log: [FocusSession], since: Date) -> [UUID?: Int] {
        var out: [UUID?: Int] = [:]
        for s in log where s.start >= since { out[s.subjectID, default: 0] += s.minutes ?? 0 }
        return out
    }

    public static func total(_ log: [FocusSession], since: Date) -> Int {
        log.filter { $0.start >= since }.reduce(0) { $0 + ($1.minutes ?? 0) }
    }

    /// "45 мин", "1 ч", "2 ч 05 мин".
    public static func format(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) мин" }
        if m == 0 { return "\(h) ч" }
        return "\(h) ч \(m < 10 ? "0" : "")\(m) мин"
    }

    /// Keeps a finished session if it was long enough; the log stays newest-last and bounded.
    public static func append(_ session: FocusSession, to log: [FocusSession], limit: Int = 500) -> [FocusSession] {
        guard (session.minutes ?? 0) >= minimumMinutes else { return log }
        var out = log
        out.append(session)
        if out.count > limit { out.removeFirst(out.count - limit) }
        return out
    }
}
