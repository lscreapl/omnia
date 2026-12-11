import Foundation

/// Turns rules + stored edits into concrete lessons. Pure and deterministic.
///
/// Every rule-generated lesson has a deterministic id derived from (rule, original day).
/// In simple mode occurrences stay virtual until the first edit, mark or homework,
/// and then get stored with that same id. In semester mode the whole term is
/// materialized up front (`materialize`). Both paths agree on ids.
public enum ScheduleEngine {

    // MARK: Identity

    public static func occurrenceID(ruleID: UUID, day: LocalDay) -> UUID {
        var bytes = withUnsafeBytes(of: ruleID.uuid) { Array($0) }
        withUnsafeBytes(of: Int64(day.dayNumber).littleEndian) { bytes.append(contentsOf: $0) }
        let a = fnv1a64(bytes, seed: 0xcbf2_9ce4_8422_2325)
        let b = fnv1a64(bytes, seed: 0x8422_2325_cbf2_9ce4 ^ a)
        var out = [UInt8](repeating: 0, count: 16)
        for i in 0..<8 {
            out[i] = UInt8(truncatingIfNeeded: a >> (8 * UInt64(i)))
            out[8 + i] = UInt8(truncatingIfNeeded: b >> (8 * UInt64(i)))
        }
        out[6] = (out[6] & 0x0F) | 0x80 // version 8 (custom)
        out[8] = (out[8] & 0x3F) | 0x80 // RFC 4122 variant
        return UUID(uuid: (out[0], out[1], out[2], out[3], out[4], out[5], out[6], out[7],
                           out[8], out[9], out[10], out[11], out[12], out[13], out[14], out[15]))
    }

    private static func fnv1a64(_ bytes: [UInt8], seed: UInt64) -> UInt64 {
        var h = seed
        for byte in bytes {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }

    // MARK: Generation

    /// Occurrences the rules produce for original days in `from...through`.
    public static func virtualOccurrences(
        of timetable: Timetable,
        from: LocalDay,
        through: LocalDay
    ) -> [LessonOccurrence] {
        guard from <= through else { return [] }
        var result: [LessonOccurrence] = []
        let rulesByWeekday = Dictionary(grouping: timetable.rules, by: \.weekday)
        var day = from
        while day <= through {
            defer { day = day.adding(days: 1) }
            guard timetable.isStudyDay(day), let rules = rulesByWeekday[day.weekday] else { continue }
            let week = timetable.weekNumber(of: day)
            for rule in rules where rule.pattern.matches(weekNumber: week, cycleLength: timetable.cycleLength) {
                guard timetable.grid.slot(id: rule.slotID) != nil else { continue }
                let subject = timetable.subject(id: rule.subjectID)
                result.append(LessonOccurrence(
                    id: occurrenceID(ruleID: rule.id, day: day),
                    timetableID: timetable.id,
                    ruleID: rule.id,
                    subjectID: rule.subjectID,
                    originalDay: day,
                    slotID: rule.slotID,
                    part: rule.part,
                    kind: rule.kind,
                    room: rule.room ?? subject?.defaultRoom,
                    note: rule.note
                ))
            }
        }
        return result
    }

    /// All occurrences of a dated semester, to be stored once.
    /// Returns an empty array in simple mode.
    public static func materialize(_ timetable: Timetable) -> [LessonOccurrence] {
        guard let s = timetable.mode.semester else { return [] }
        return virtualOccurrences(of: timetable, from: s.start, through: s.end)
    }

    /// The lessons to show for `from...through`.
    ///
    /// - Parameters:
    ///   - stored: every stored occurrence of this timetable (edited, marked, one-off, or materialized).
    public static func resolve(
        _ timetable: Timetable,
        stored: [LessonOccurrence],
        from: LocalDay,
        through: LocalDay,
        includeCancelled: Bool = true
    ) -> [ResolvedLesson] {
        let storedByID = Dictionary(stored.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        var occurrences: [LessonOccurrence] = []
        var virtualIDs = Set<UUID>()

        // Rule-generated lessons whose original day is in range and which haven't been stored.
        // A stored copy wins regardless of where it moved to.
        for v in virtualOccurrences(of: timetable, from: from, through: through) where storedByID[v.id] == nil {
            occurrences.append(v)
            virtualIDs.insert(v.id)
        }
        // Stored lessons currently scheduled in range (including ones moved in from elsewhere).
        for s in stored where s.timetableID == timetable.id && s.scheduledDay >= from && s.scheduledDay <= through {
            occurrences.append(s)
        }

        return occurrences.compactMap { occ -> ResolvedLesson? in
            if occ.status == .removed { return nil }
            if !includeCancelled && occ.status == .cancelled { return nil }
            guard let slot = timetable.grid.slot(id: occ.slotID) else { return nil }
            let subject = timetable.subject(id: occ.subjectID)
                ?? Subject(id: occ.subjectID, name: "Без предмета", colorHex: "#8E8E93")
            return ResolvedLesson(
                occurrence: occ,
                subject: subject,
                slot: slot,
                time: slot.range(for: occ.part),
                isVirtual: virtualIDs.contains(occ.id)
            )
        }
        .sorted { ($0.day, $0.time.start.minutes, $0.slot.number) < ($1.day, $1.time.start.minutes, $1.slot.number) }
    }

    // MARK: Editing

    /// Move a lesson keeping its identity.
    public static func move(
        _ occurrence: LessonOccurrence,
        to day: LocalDay,
        slotID: UUID? = nil,
        part: LessonPart? = nil
    ) -> LessonOccurrence {
        var o = occurrence
        o.scheduledDay = day
        if let slotID { o.slotID = slotID }
        if let part { o.part = part }
        return o
    }

    /// A one-off lesson outside any rule.
    public static func oneOff(
        timetableID: UUID,
        subjectID: UUID,
        day: LocalDay,
        slotID: UUID,
        part: LessonPart = .full,
        room: String? = nil
    ) -> LessonOccurrence {
        LessonOccurrence(timetableID: timetableID, ruleID: nil, subjectID: subjectID,
                         originalDay: day, slotID: slotID, part: part, room: room)
    }

    // MARK: Layout helpers

    /// The vertical time span for a set of days: earliest start to latest end of the
    /// lessons in the *whole week(s)* containing them, so the axis doesn't jump
    /// while paging inside a week. Falls back to the bell grid, then 08:00–18:00.
    public static func visibleRange(
        _ timetable: Timetable,
        stored: [LessonOccurrence],
        days: [LocalDay]
    ) -> TimeRange {
        guard let first = days.min(), let last = days.max() else {
            return timetable.grid.span ?? TimeRange(start: TimeOfDay(hour: 8), end: TimeOfDay(hour: 18))
        }
        let weekStart = first.mondayOfWeek
        let weekEnd = last.mondayOfWeek.adding(days: 6)
        let lessons = resolve(timetable, stored: stored, from: weekStart, through: weekEnd, includeCancelled: true)
        guard var range = lessons.first?.time else {
            return timetable.grid.span ?? TimeRange(start: TimeOfDay(hour: 8), end: TimeOfDay(hour: 18))
        }
        for l in lessons.dropFirst() { range = range.union(l.time) }
        return range
    }
}
