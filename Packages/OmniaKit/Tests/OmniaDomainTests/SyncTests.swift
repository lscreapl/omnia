import Foundation
import Testing
@testable import OmniaDomain
@testable import OmniaServices

enum ArchiveFixture {
    static let json = """
    {
      "name": "Тест", "mode": { "type": "simple", "start": "2026-12-07" },
      "bells": [ { "number": 1, "start": "09:00", "end": "10:30" }, { "number": 2, "start": "10:40", "end": "12:10" } ],
      "lessons": [
        { "subject": "Матанализ", "day": "mon", "pair": 1 },
        { "subject": "Физика", "day": "wed", "pair": 2, "room": "204" }
      ]
    }
    """

    static func make() throws -> OmniaArchive {
        let tt = try TimetableImporter.decode(json, today: LocalDay(year: 2026, month: 12, day: 10)).timetable
        let monday = LocalDay(year: 2026, month: 12, day: 7)
        let firstMonday = ScheduleEngine.resolve(tt, stored: [], from: monday, through: monday)[0]
        var cancelled = firstMonday.occurrence
        cancelled.status = .cancelled
        let created = Date(timeIntervalSince1970: 1_800_000_000)
        let homeworkID = UUID()
        return OmniaArchive(
            exportedAt: created, device: "iPhone", activeTimetableID: tt.id, timetables: [tt],
            occurrences: [cancelled],
            attendance: [.init(occurrenceID: cancelled.id, status: .absent)],
            tasks: [
                .init(id: UUID(), title: "Без срока", createdAt: created),
                .init(id: UUID(), title: "Сделано", isDone: true, createdAt: created, completedAt: created),
                .init(id: homeworkID, title: "Домашка", due: monday.adding(days: 2), occurrenceID: cancelled.id, createdAt: created),
            ],
            inbox: [.init(id: UUID(), text: "Купить тетрадь", createdAt: created)],
            recordings: [.init(id: UUID(), title: "Лекция", folder: "Общее", duration: 60, createdAt: created,
                               state: "done", transcript: "текст", summary: "сводка")],
            grades: [Grade(subjectID: tt.subjects[0].id, value: 5, day: monday, lessonID: cancelled.id)],
            focus: [FocusSession(title: "Матанализ", subjectID: tt.subjects[0].id, start: created, plannedMinutes: 25, minutes: 25)],
            steps: [homeworkID: [Subtask(title: "№1", isDone: true), Subtask(title: "№2")]],
            tickets: [homeworkID: ExamTickets.make(from: "Пределы\nПроизводная")],
            links: [tt.subjects[0].id: [SubjectLink(title: "Чат", url: URL(string: "https://t.me/x")!)]],
            cards: [tt.subjects[0].id: [Flashcard(front: "sin' x", back: "cos x")]]
        )
    }
}

@Suite struct ArchiveTests {
    @Test func roundTrip() throws {
        let a = try ArchiveFixture.make()
        let back = try OmniaArchive.decode(try a.encoded())
        #expect(back == a)
        #expect(try OmniaArchive.header(of: a.encoded()).device == "iPhone")
    }

    @Test func rejectsForeignAndFutureFiles() throws {
        #expect(throws: ArchiveError.notAnArchive) { try OmniaArchive.decode(Data("[1,2]".utf8)) }
        #expect(throws: ArchiveError.notAnArchive) {
            try OmniaArchive.decode(Data(#"{"format":"x","version":1,"exportedAt":"2026-12-10T00:00:00Z"}"#.utf8))
        }
        #expect(throws: ArchiveError.unsupportedVersion(9)) {
            try OmniaArchive.decode(Data(#"{"format":"omnia.archive","version":9,"exportedAt":"2026-12-10T00:00:00Z"}"#.utf8))
        }
    }

    @Test func minimalArchiveOpens() throws {
        let a = try OmniaArchive.decode(Data(#"{"format":"omnia.archive","version":1,"exportedAt":"2026-12-10T00:00:00Z"}"#.utf8))
        #expect(a.timetables.isEmpty && a.tasks.isEmpty && a.activeTimetable == nil)
    }

    @Test func resolvesStoredEdits() throws {
        let a = try ArchiveFixture.make()
        let tt = try #require(a.activeTimetable)
        let week = a.lessons(of: tt, from: LocalDay(year: 2026, month: 12, day: 7), through: LocalDay(year: 2026, month: 12, day: 13))
        #expect(week.count == 2)
        #expect(week[0].occurrence.status == .cancelled)
        #expect(a.attendanceStatus(of: week[0].id) == .absent)
        #expect(a.tasks(for: week[0].id).map(\.title) == ["Домашка"])
        #expect(week[1].occurrence.room == "204")
    }

    @Test func taskOrder() throws {
        #expect(try ArchiveFixture.make().sortedTasks.map(\.title) == ["Домашка", "Без срока", "Сделано"])
    }
}

@Suite struct SyncClientTests {
    @Test func normalizesAddresses() {
        #expect(SyncClient.normalize("192.168.1.10:8080")?.absoluteString == "http://192.168.1.10:8080")
        #expect(SyncClient.normalize(" https://omnia.example.com/ ")?.absoluteString == "https://omnia.example.com")
        #expect(SyncClient.normalize("") == nil)
        #expect(SyncClient.normalize("ftp://x") == nil)
    }

    @Test func buildsAuthorizedUpload() throws {
        let c = try #require(SyncClient(address: "10.0.0.2:8080", token: "secret"))
        let req = c.uploadRequest(Data("{}".utf8))
        #expect(req.url?.absoluteString == "http://10.0.0.2:8080/v1/archive")
        #expect(req.httpMethod == "PUT")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer secret")
        #expect(req.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let anon = try #require(SyncClient(address: "10.0.0.2:8080", token: ""))
        #expect(anon.request("GET", "health").value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func mapsStatuses() {
        #expect(throws: SyncClient.SyncError.unauthorized) { try SyncClient.check(401, Data()) }
        #expect(throws: SyncClient.SyncError.noArchive) { try SyncClient.check(404, Data()) }
        #expect(throws: SyncClient.SyncError.rejected(status: 413, message: "big")) { try SyncClient.check(413, Data("big".utf8)) }
    }
}
