import SwiftUI
import SwiftData
import OmniaDomain

/// "Итоги семестра": everything the app knows about the term on one screen, ready to share.
struct SemesterReportView: View {
    @Environment(\.modelContext) private var context
    @State private var report: SemesterReport?
    @State private var loaded = false

    var body: some View {
        List {
            if let r = report {
                Section {
                    Text(SemesterReport.dateText(r.from) + " – " + SemesterReport.dateText(r.through))
                        .font(.subheadline).foregroundStyle(.secondary)
                    if let p = r.attendancePercent {
                        LabeledContent("Посещаемость", value: "\(p)%")
                        LabeledContent("Пары", value: "\(r.lessonsAttended) из \(r.lessonsMarked)")
                    }
                    if let avg = r.grades.averageText {
                        LabeledContent("Средний балл", value: avg)
                    }
                    LabeledContent("Сделано задач", value: "\(r.tasksDone)")
                    if r.focusMinutes > 0 {
                        LabeledContent("Фокус", value: SemesterReport.duration(r.focusMinutes))
                    }
                }
                if !r.highlights.isEmpty {
                    Section("Главное") {
                        ForEach(r.highlights, id: \.self) { Text($0) }
                    }
                }
                if !r.rows.isEmpty {
                    Section("Предметы") {
                        ForEach(r.rows) { row in
                            NavigationLink {
                                SubjectDetailView(subjectID: row.subjectID)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.name).lineLimit(1)
                                    Text(row.caption).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if loaded && report == nil {
                ContentUnavailableView("Нет расписания", systemImage: "calendar",
                                       description: Text("Итоги появятся, когда будет активное расписание."))
            }
        }
        .navigationTitle("Итоги семестра")
        .toolbar {
            if let r = report {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: r.text) { Image(systemName: "square.and.arrow.up") }
                }
            }
        }
        .task {
            report = ServerSync.makeArchive(context: context).semesterReport(today: .today())
            loaded = true
        }
    }
}
