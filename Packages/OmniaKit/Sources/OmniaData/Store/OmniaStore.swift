#if canImport(SwiftData)
import Foundation
import SwiftData
import OmniaDomain

public enum OmniaDatabase {
    /// Local-only store. A CloudKit build would pass `.private("iCloud.…")` here.
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let config = ModelConfiguration(
            "Omnia",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            allowsSave: true,
            groupContainer: .none,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, migrationPlan: OmniaMigrationPlan.self, configurations: [config])
    }
}

/// Main-actor façade over SwiftData for the schedule module.
@MainActor
public final class ScheduleRepository {
    public let context: ModelContext
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder = JSONDecoder()

    public init(context: ModelContext) {
        self.context = context
    }

    // MARK: Timetables

    public func timetables() -> [Timetable] {
        let records = (try? context.fetch(FetchDescriptor<TimetableRecord>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        return records.compactMap { try? decoder.decode(Timetable.self, from: $0.payload) }
    }

    public func activeTimetable() -> Timetable? {
        let d = FetchDescriptor<TimetableRecord>(predicate: #Predicate { $0.isActive })
        if let r = try? context.fetch(d).first, let tt = try? decoder.decode(Timetable.self, from: r.payload) {
            return tt
        }
        return timetables().first { !$0.isArchived }
    }

    private func record(id: UUID) -> TimetableRecord? {
        let d = FetchDescriptor<TimetableRecord>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(d).first
    }

    public func save(_ tt: Timetable, makeActive: Bool = false) throws {
        let data = try encoder.encode(tt)
        if let r = record(id: tt.id) {
            r.name = tt.name
            r.payload = data
            r.updatedAt = Date()
        } else {
            let count = (try? context.fetchCount(FetchDescriptor<TimetableRecord>())) ?? 0
            context.insert(TimetableRecord(id: tt.id, name: tt.name, payload: data, isActive: count == 0, sortIndex: count))
        }
        if makeActive { try setActive(tt.id) }
        try context.save()
    }

    public func setActive(_ id: UUID) throws {
        for r in try context.fetch(FetchDescriptor<TimetableRecord>()) {
            r.isActive = (r.id == id)
        }
        try context.save()
    }

    public func delete(timetableID id: UUID) throws {
        try context.delete(model: OccurrenceRecord.self, where: #Predicate { $0.timetableID == id })
        if let r = record(id: id) { context.delete(r) }
        try context.save()
    }

    // MARK: Occurrences

    public func storedOccurrences(of timetableID: UUID) -> [LessonOccurrence] {
        let d = FetchDescriptor<OccurrenceRecord>(predicate: #Predicate { $0.timetableID == timetableID })
        let records = (try? context.fetch(d)) ?? []
        return records.compactMap { try? decoder.decode(LessonOccurrence.self, from: $0.payload) }
    }

    private func occurrenceRecord(id: UUID) -> OccurrenceRecord? {
        let d = FetchDescriptor<OccurrenceRecord>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(d).first
    }

    /// Stores (materializes) or updates an occurrence. Keeps its id.
    public func upsert(_ occ: LessonOccurrence) throws {
        let data = try encoder.encode(occ)
        if let r = occurrenceRecord(id: occ.id) {
            r.payload = data
            r.scheduledDay = occ.scheduledDay.dayNumber
        } else {
            context.insert(OccurrenceRecord(id: occ.id, timetableID: occ.timetableID,
                                            scheduledDay: occ.scheduledDay.dayNumber, payload: data))
        }
        try context.save()
    }

    /// Bulk-stores a semester. Skips ids that already exist (idempotent).
    public func materialize(_ tt: Timetable) throws {
        let existing = Set(storedOccurrences(of: tt.id).map(\.id))
        for occ in ScheduleEngine.materialize(tt) where !existing.contains(occ.id) {
            context.insert(OccurrenceRecord(id: occ.id, timetableID: occ.timetableID,
                                            scheduledDay: occ.scheduledDay.dayNumber, payload: try encoder.encode(occ)))
        }
        try context.save()
    }

    /// Deletes a one-off entirely; tombstones a rule-generated lesson.
    public func remove(_ occ: LessonOccurrence) throws {
        if occ.ruleID == nil {
            if let r = occurrenceRecord(id: occ.id) { context.delete(r) }
            try context.save()
        } else {
            var o = occ
            o.status = .removed
            try upsert(o)
        }
    }

    // MARK: Attendance

    public func attendance() -> [UUID: AttendanceStatus] {
        let records = (try? context.fetch(FetchDescriptor<AttendanceRecord>())) ?? []
        return Dictionary(records.map { ($0.occurrenceID, $0.status) }, uniquingKeysWith: { a, _ in a })
    }

    /// Marking attendance stores the occurrence too, so its id is pinned.
    public func mark(_ occ: LessonOccurrence, _ status: AttendanceStatus?) throws {
        if occurrenceRecord(id: occ.id) == nil { try upsert(occ) }
        let id = occ.id
        let existing = try context.fetch(FetchDescriptor<AttendanceRecord>(predicate: #Predicate { $0.occurrenceID == id }))
        if let status {
            if let r = existing.first { r.status = status } else { context.insert(AttendanceRecord(occurrenceID: id, status: status)) }
            for extra in existing.dropFirst() { context.delete(extra) }
        } else {
            existing.forEach(context.delete)
        }
        try context.save()
    }

    // MARK: Widget

    /// Recomputes the widget snapshot. Call after every schedule change.
    public func writeWidgetSnapshot(scheduleEnabled: Bool, grades: [Grade] = [], flashcards: [UUID: [Flashcard]] = [:],
                                    today: LocalDay = .today()) {
        let tt = activeTimetable()
        let stored = tt.map { storedOccurrences(of: $0.id) } ?? []
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        var homework: [UUID: Int] = [:]
        for t in open { if let id = t.occurrenceID { homework[id, default: 0] += 1 } }
        let items = open.filter { $0.dueDay != nil }
            .map { HomeworkItem(id: $0.id, title: $0.title, dueDay: $0.due, occurrenceID: $0.occurrenceID) }
        let snap = WidgetSnapshot.make(timetable: tt, stored: stored, today: today, scheduleEnabled: scheduleEnabled,
                                       homework: homework, tasks: items, grades: grades, flashcards: flashcards)
        try? SnapshotStore.write(snap)
    }
}
#endif
