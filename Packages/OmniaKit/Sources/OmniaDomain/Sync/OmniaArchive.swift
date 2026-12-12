import Foundation

/// Everything the phone sends to the user's own server, and the Mac reads back.
/// One JSON document, versioned. Timetables are full domain values, so the Mac
/// resolves lessons with the same `ScheduleEngine` as the phone.
public struct OmniaArchive: Codable, Sendable, Hashable {
    public static let formatID = "omnia.archive"
    public static let currentVersion = 1

    public var format: String
    public var version: Int
    public var exportedAt: Date
    /// Human-readable name of the sending device ("iPhone Марка").
    public var device: String
    public var activeTimetableID: UUID?
    public var timetables: [Timetable]
    /// Stored (edited, moved, cancelled, one-off, materialized) lessons of all timetables.
    public var occurrences: [LessonOccurrence]
    public var attendance: [AttendanceMark]
    public var tasks: [TaskItem]
    public var inbox: [InboxItem]
    public var recordings: [RecordingItem]
    /// Marks per subject (2…5).
    public var grades: [Grade]
    /// Finished focus blocks.
    public var focus: [FocusSession]
    /// Steps of tasks, by task id.
    public var steps: [UUID: [Subtask]]
    /// Exam tickets, by exam task id.
    public var tickets: [UUID: [ExamTicket]]
    /// Links per subject id.
    public var links: [UUID: [SubjectLink]]
    /// Flashcards per subject id.
    public var cards: [UUID: [Flashcard]]

    public init(
        exportedAt: Date = Date(),
        device: String,
        activeTimetableID: UUID?,
        timetables: [Timetable],
        occurrences: [LessonOccurrence] = [],
        attendance: [AttendanceMark] = [],
        tasks: [TaskItem] = [],
        inbox: [InboxItem] = [],
        recordings: [RecordingItem] = [],
        grades: [Grade] = [],
        focus: [FocusSession] = [],
        steps: [UUID: [Subtask]] = [:],
        tickets: [UUID: [ExamTicket]] = [:],
        links: [UUID: [SubjectLink]] = [:],
        cards: [UUID: [Flashcard]] = [:]
    ) {
        self.format = Self.formatID
        self.version = Self.currentVersion
        self.exportedAt = exportedAt
        self.device = device
        self.activeTimetableID = activeTimetableID
        self.timetables = timetables
        self.occurrences = occurrences
        self.attendance = attendance
        self.tasks = tasks
        self.inbox = inbox
        self.recordings = recordings
        self.grades = grades
        self.focus = focus
        self.steps = steps
        self.tickets = tickets
        self.links = links
        self.cards = cards
    }

    // Missing arrays decode as empty, so older/partial archives still open.
    private enum CodingKeys: String, CodingKey {
        case format, version, exportedAt, device, activeTimetableID, timetables, occurrences, attendance, tasks, inbox, recordings, grades, focus, steps, tickets, links, cards
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(String.self, forKey: .format)
        version = try c.decode(Int.self, forKey: .version)
        exportedAt = try c.decode(Date.self, forKey: .exportedAt)
        device = try c.decodeIfPresent(String.self, forKey: .device) ?? ""
        activeTimetableID = try c.decodeIfPresent(UUID.self, forKey: .activeTimetableID)
        timetables = try c.decodeIfPresent([Timetable].self, forKey: .timetables) ?? []
        occurrences = try c.decodeIfPresent([LessonOccurrence].self, forKey: .occurrences) ?? []
        attendance = try c.decodeIfPresent([AttendanceMark].self, forKey: .attendance) ?? []
        tasks = try c.decodeIfPresent([TaskItem].self, forKey: .tasks) ?? []
        inbox = try c.decodeIfPresent([InboxItem].self, forKey: .inbox) ?? []
        recordings = try c.decodeIfPresent([RecordingItem].self, forKey: .recordings) ?? []
        grades = try c.decodeIfPresent([Grade].self, forKey: .grades) ?? []
        focus = try c.decodeIfPresent([FocusSession].self, forKey: .focus) ?? []
        steps = try c.decodeIfPresent([UUID: [Subtask]].self, forKey: .steps) ?? [:]
        tickets = try c.decodeIfPresent([UUID: [ExamTicket]].self, forKey: .tickets) ?? [:]
        links = try c.decodeIfPresent([UUID: [SubjectLink]].self, forKey: .links) ?? [:]
        cards = try c.decodeIfPresent([UUID: [Flashcard]].self, forKey: .cards) ?? [:]
    }

    public struct AttendanceMark: Codable, Sendable, Hashable {
        public var occurrenceID: UUID
        public var status: AttendanceStatus
        public init(occurrenceID: UUID, status: AttendanceStatus) {
            self.occurrenceID = occurrenceID
            self.status = status
        }
    }

    public struct TaskItem: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var title: String
        public var notes: String
        public var due: LocalDay?
        public var occurrenceID: UUID?
        public var subjectID: UUID?
        public var isDone: Bool
        public var createdAt: Date
        public var completedAt: Date?

        public init(id: UUID, title: String, notes: String = "", due: LocalDay? = nil, occurrenceID: UUID? = nil,
                    subjectID: UUID? = nil, isDone: Bool = false, createdAt: Date, completedAt: Date? = nil) {
            self.id = id
            self.title = title
            self.notes = notes
            self.due = due
            self.occurrenceID = occurrenceID
            self.subjectID = subjectID
            self.isDone = isDone
            self.createdAt = createdAt
            self.completedAt = completedAt
        }
    }

    public struct InboxItem: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var text: String
        public var source: String
        public var isArchived: Bool
        public var createdAt: Date

        public init(id: UUID, text: String, source: String = "manual", isArchived: Bool = false, createdAt: Date) {
            self.id = id
            self.text = text
            self.source = source
            self.isArchived = isArchived
            self.createdAt = createdAt
        }
    }

    /// Metadata and text of a voice recording. Audio stays on the phone.
    public struct RecordingItem: Codable, Sendable, Hashable, Identifiable {
        public var id: UUID
        public var title: String
        public var folder: String
        public var duration: Double
        public var createdAt: Date
        public var state: String
        public var transcript: String?
        public var summary: String?

        public init(id: UUID, title: String, folder: String, duration: Double, createdAt: Date, state: String,
                    transcript: String? = nil, summary: String? = nil) {
            self.id = id
            self.title = title
            self.folder = folder
            self.duration = duration
            self.createdAt = createdAt
            self.state = state
            self.transcript = transcript
            self.summary = summary
        }
    }
}

// MARK: Coding

public enum ArchiveError: Error, Equatable, Sendable, CustomStringConvertible {
    case notAnArchive
    case unsupportedVersion(Int)
    case malformed(String)

    public var description: String {
        switch self {
        case .notAnArchive: "Это не архив Omnia"
        case .unsupportedVersion(let v): "Архив версии \(v) новее этой программы — обнови приложение"
        case .malformed(let m): "Архив повреждён: \(m)"
        }
    }
}

extension OmniaArchive {
    public static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    public static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public func encoded() throws -> Data {
        try Self.makeEncoder().encode(self)
    }

    /// Decodes and validates format and version.
    public static func decode(_ data: Data) throws -> OmniaArchive {
        let header: Header
        do {
            header = try makeDecoder().decode(Header.self, from: data)
        } catch {
            throw ArchiveError.notAnArchive
        }
        guard header.format == formatID else { throw ArchiveError.notAnArchive }
        guard header.version <= currentVersion else { throw ArchiveError.unsupportedVersion(header.version) }
        do {
            return try makeDecoder().decode(OmniaArchive.self, from: data)
        } catch {
            throw ArchiveError.malformed(String(describing: error).prefix(200).description)
        }
    }

    /// Cheap peek at the envelope without decoding the content.
    public struct Header: Codable, Sendable, Hashable {
        public var format: String
        public var version: Int
        public var exportedAt: Date
        public var device: String?
    }

    public static func header(of data: Data) throws -> Header {
        guard let h = try? makeDecoder().decode(Header.self, from: data), h.format == formatID else {
            throw ArchiveError.notAnArchive
        }
        guard h.version <= currentVersion else { throw ArchiveError.unsupportedVersion(h.version) }
        return h
    }
}

// MARK: Queries used by the Mac viewer

extension OmniaArchive {
    public var activeTimetable: Timetable? {
        if let id = activeTimetableID, let tt = timetables.first(where: { $0.id == id }) { return tt }
        return timetables.first { !$0.isArchived }
    }

    public func lessons(of timetable: Timetable, from: LocalDay, through: LocalDay) -> [ResolvedLesson] {
        ScheduleEngine.resolve(timetable, stored: occurrences.filter { $0.timetableID == timetable.id },
                               from: from, through: through)
    }

    public func attendanceStatus(of occurrenceID: UUID) -> AttendanceStatus? {
        attendance.first { $0.occurrenceID == occurrenceID }?.status
    }

    /// Open tasks first (by due day, undated last), then done ones, newest first.
    public var sortedTasks: [TaskItem] {
        let open = tasks.filter { !$0.isDone }.sorted {
            switch ($0.due, $1.due) {
            case let (a?, b?): a == b ? $0.createdAt < $1.createdAt : a < b
            case (.some, .none): true
            case (.none, .some): false
            case (.none, .none): $0.createdAt < $1.createdAt
            }
        }
        let done = tasks.filter(\.isDone).sorted { ($0.completedAt ?? $0.createdAt) > ($1.completedAt ?? $1.createdAt) }
        return open + done
    }

    public func tasks(for occurrenceID: UUID) -> [TaskItem] {
        tasks.filter { $0.occurrenceID == occurrenceID }
    }
}

/// What the server says about the archive it holds. Shared by server, phone and Mac.
public struct ArchiveInfo: Codable, Sendable, Hashable {
    public var receivedAt: Date
    public var exportedAt: Date
    public var device: String
    public var bytes: Int
    /// Content hash, also served as the ETag.
    public var etag: String

    public init(receivedAt: Date, exportedAt: Date, device: String, bytes: Int, etag: String) {
        self.receivedAt = receivedAt
        self.exportedAt = exportedAt
        self.device = device
        self.bytes = bytes
        self.etag = etag
    }
}
