import Foundation
import SwiftData
import UIKit
import OmniaDomain
import OmniaData
import OmniaServices

/// Builds the full `OmniaArchive` from the local store and sends it to the user's server.
enum ServerSync {
    static let urlKey = "server.url"
    static let autoKey = "server.autoSend"
    static let lastSentKey = "server.lastSent"
    static let lastEtagKey = "server.lastEtag"
    static let tokenKey = "server.token"

    static func makeArchive(context: ModelContext) -> OmniaArchive {
        let repo = ScheduleRepository(context: context)
        let decoder = JSONDecoder()
        let occurrences = ((try? context.fetch(FetchDescriptor<OccurrenceRecord>())) ?? [])
            .compactMap { try? decoder.decode(LessonOccurrence.self, from: $0.payload) }
        let tasks = ((try? context.fetch(FetchDescriptor<TaskRecord>())) ?? []).map {
            OmniaArchive.TaskItem(id: $0.id, title: $0.title, notes: $0.notes, due: $0.due, occurrenceID: $0.occurrenceID,
                                  subjectID: $0.subjectID, isDone: $0.isDone, createdAt: $0.createdAt, completedAt: $0.completedAt)
        }
        let inbox = ((try? context.fetch(FetchDescriptor<InboxRecord>())) ?? []).map {
            OmniaArchive.InboxItem(id: $0.id, text: $0.text, source: $0.source, isArchived: $0.isArchived, createdAt: $0.createdAt)
        }
        let recordings = ((try? context.fetch(FetchDescriptor<RecordingRecord>())) ?? []).map {
            OmniaArchive.RecordingItem(id: $0.id, title: $0.title, folder: $0.folder, duration: $0.duration, createdAt: $0.createdAt,
                                       state: $0.stateRaw, transcript: $0.transcript, summary: $0.summary)
        }
        return OmniaArchive(
            device: UIDevice.current.name,
            activeTimetableID: repo.activeTimetable()?.id,
            timetables: repo.timetables(),
            occurrences: occurrences,
            attendance: repo.attendance().map { OmniaArchive.AttendanceMark(occurrenceID: $0.key, status: $0.value) },
            tasks: tasks,
            inbox: inbox,
            recordings: recordings,
            grades: GradeStore.shared.grades,
            focus: FocusModel.shared.log,
            steps: TaskSubtaskStore.shared.steps,
            tickets: ExamTicketStore.shared.tickets,
            links: SubjectLinkStore.shared.links,
            cards: FlashcardStore.shared.cards
        )
    }

    static var client: SyncClient? {
        SyncClient(address: UserDefaults.standard.string(forKey: urlKey) ?? "", token: Keychain.get(tokenKey))
    }

    @discardableResult
    static func send(context: ModelContext) async throws -> ArchiveInfo {
        guard let client else { throw SyncClient.SyncError.rejected(status: 0, message: "Не указан адрес сервера") }
        let info = try await client.upload(makeArchive(context: context))
        UserDefaults.standard.set(Date().timeIntervalSinceReferenceDate, forKey: lastSentKey)
        UserDefaults.standard.set(info.etag, forKey: lastEtagKey)
        return info
    }

    /// Called when the app goes to the background. Silent; at most once every 10 minutes.
    static func autoSendIfNeeded(context: ModelContext) {
        let d = UserDefaults.standard
        guard d.bool(forKey: autoKey), client != nil else { return }
        if Date().timeIntervalSinceReferenceDate - d.double(forKey: lastSentKey) < 600 { return }
        let app = UIApplication.shared
        let task = BackgroundTask()
        task.id = app.beginBackgroundTask(withName: "omnia.sync") { task.end() }
        Task {
            _ = try? await send(context: context)
            task.end()
        }
    }

    /// Main-actor box so the expiration handler and the upload end the same task once.
    final class BackgroundTask {
        var id: UIBackgroundTaskIdentifier = .invalid
        func end() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}
