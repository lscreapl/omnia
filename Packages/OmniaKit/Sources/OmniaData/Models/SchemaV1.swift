#if canImport(SwiftData)
import Foundation
import SwiftData
import OmniaDomain

// Rules (kept CloudKit-compatible for a future sync build):
// every attribute has a default or is optional, no @Attribute(.unique), no required relationships.
// Domain value types are stored as JSON `payload` blobs, so the schema stays small and
// migrations only happen when indexing columns change.

public enum SchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            TimetableRecord.self, OccurrenceRecord.self, AttendanceRecord.self,
            TaskRecord.self, InboxRecord.self, RecordingRecord.self, JobRecord.self,
        ]
    }

    @Model
    public final class TimetableRecord {
        public var id: UUID = UUID()
        public var name: String = ""
        public var payload: Data = Data()
        public var isActive: Bool = false
        public var sortIndex: Int = 0
        public var updatedAt: Date = Date()

        public init(id: UUID, name: String, payload: Data, isActive: Bool, sortIndex: Int) {
            self.id = id
            self.name = name
            self.payload = payload
            self.isActive = isActive
            self.sortIndex = sortIndex
        }
    }

    /// A stored (edited, marked, one-off or materialized) lesson.
    @Model
    public final class OccurrenceRecord {
        public var id: UUID = UUID()
        public var timetableID: UUID = UUID()
        /// `LocalDay.dayNumber` of the scheduled day, for range queries.
        public var scheduledDay: Int = 0
        public var payload: Data = Data()

        public init(id: UUID, timetableID: UUID, scheduledDay: Int, payload: Data) {
            self.id = id
            self.timetableID = timetableID
            self.scheduledDay = scheduledDay
            self.payload = payload
        }
    }

    @Model
    public final class AttendanceRecord {
        public var occurrenceID: UUID = UUID()
        public var statusRaw: String = AttendanceStatus.present.rawValue
        public var markedAt: Date = Date()

        public init(occurrenceID: UUID, status: AttendanceStatus) {
            self.occurrenceID = occurrenceID
            self.statusRaw = status.rawValue
        }

        public var status: AttendanceStatus {
            get { AttendanceStatus(rawValue: statusRaw) ?? .present }
            set { statusRaw = newValue.rawValue; markedAt = Date() }
        }
    }

    /// Homework or a plain to-do. `occurrenceID` links it to a concrete lesson.
    @Model
    public final class TaskRecord {
        public var id: UUID = UUID()
        public var title: String = ""
        public var notes: String = ""
        /// `LocalDay.dayNumber`
        public var dueDay: Int?
        public var occurrenceID: UUID?
        public var subjectID: UUID?
        public var isDone: Bool = false
        public var createdAt: Date = Date()
        public var completedAt: Date?

        public init(title: String, notes: String = "", dueDay: LocalDay? = nil, occurrenceID: UUID? = nil, subjectID: UUID? = nil) {
            self.title = title
            self.notes = notes
            self.dueDay = dueDay?.dayNumber
            self.occurrenceID = occurrenceID
            self.subjectID = subjectID
        }

        public var due: LocalDay? {
            get { dueDay.map(LocalDay.init(dayNumber:)) }
            set { dueDay = newValue?.dayNumber }
        }
    }

    @Model
    public final class InboxRecord {
        public var id: UUID = UUID()
        public var text: String = ""
        /// "manual", "voice", "share", "ai"
        public var source: String = "manual"
        public var isArchived: Bool = false
        public var createdAt: Date = Date()

        public init(text: String, source: String = "manual") {
            self.text = text
            self.source = source
        }
    }

    @Model
    public final class RecordingRecord {
        public var id: UUID = UUID()
        public var title: String = ""
        /// File name inside `RecordingFiles.directory`.
        public var fileName: String = ""
        public var folder: String = "Общее"
        public var duration: Double = 0
        public var createdAt: Date = Date()
        /// `RecordingState.rawValue`
        public var stateRaw: String = "recorded"
        public var transcript: String?
        public var summary: String?
        public var errorMessage: String?

        public init(id: UUID, title: String, fileName: String, folder: String, duration: Double) {
            self.id = id
            self.title = title
            self.fileName = fileName
            self.folder = folder
            self.duration = duration
        }

        public var state: RecordingState {
            get { RecordingState(rawValue: stateRaw) ?? .recorded }
            set { stateRaw = newValue.rawValue }
        }
    }

    /// Persistent work item (transcribe, summarize). Survives app kills; retried with backoff.
    @Model
    public final class JobRecord {
        public var id: UUID = UUID()
        public var kindRaw: String = JobKind.transcribe.rawValue
        public var targetID: UUID = UUID()
        public var attempts: Int = 0
        public var notBefore: Date = Date()
        public var lastError: String?
        public var createdAt: Date = Date()

        public init(kind: JobKind, targetID: UUID) {
            self.kindRaw = kind.rawValue
            self.targetID = targetID
        }

        public var kind: JobKind { JobKind(rawValue: kindRaw) ?? .transcribe }
    }
}

public typealias TimetableRecord = SchemaV1.TimetableRecord
public typealias OccurrenceRecord = SchemaV1.OccurrenceRecord
public typealias AttendanceRecord = SchemaV1.AttendanceRecord
public typealias TaskRecord = SchemaV1.TaskRecord
public typealias InboxRecord = SchemaV1.InboxRecord
public typealias RecordingRecord = SchemaV1.RecordingRecord
public typealias JobRecord = SchemaV1.JobRecord

public enum OmniaMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    public static var stages: [MigrationStage] { [] }
}
#endif
