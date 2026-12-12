import SwiftUI
import SwiftData
import OmniaData
import OmniaDomain

/// "Разобрать": one inbox note at a time, with the fitting actions for it.
struct InboxTriageSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<InboxRecord> { !$0.isArchived }, sort: \InboxRecord.createdAt)
    private var items: [InboxRecord]
    @State private var skipped: Set<UUID> = []
    @State private var handled = 0

    var body: some View {
        NavigationStack {
            let queue = items.filter { !skipped.contains($0.id) }
            Group {
                if let item = queue.first {
                    card(item, left: queue.count)
                } else {
                    ContentUnavailableView("Всё разобрано", systemImage: "tray",
                                           description: Text(handled > 0 ? "Разобрано: \(handled)" : "Во «Входящих» пусто"))
                }
            }
            .navigationTitle("Разобрать")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }

    @ViewBuilder
    private func card(_ item: InboxRecord, left: Int) -> some View {
        let plan = TaskCreation.plan(item.text, schedule: schedule)
        let grade = gradeAction(item.text)
        VStack(alignment: .leading, spacing: 16) {
            Text("Осталось: \(left)").font(.caption).foregroundStyle(.secondary)
            ScrollView {
                Text(item.text).font(.title3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 260)
            Text(item.createdAt, format: .dateTime.day().month().hour().minute())
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            VStack(spacing: 10) {
                if let grade {
                    action("Оценка \(grade.value) · \(grade.subject)", "graduationcap", .green) {
                        GradeStore.shared.add(Grade(subjectID: grade.id, value: grade.value, day: LocalDay(date: item.createdAt)))
                        finish(item)
                    }
                }
                action(plan.summary.map { "В задачи · \($0)" } ?? "В задачи", "checklist", .blue) {
                    TaskCreation.create(plan, schedule: schedule, context: context)
                    finish(item)
                }
                action("В архив", "archivebox", .secondary) { finish(item) }
                Button("Пропустить") { skipped.insert(item.id) }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
            }
        }
        .padding()
    }

    private func action(_ title: String, _ symbol: String, _ tint: Color, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).lineLimit(1).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(tint)
        .controlSize(.large)
    }

    private func finish(_ item: InboxRecord) {
        item.isArchived = true
        try? context.save()
        handled += 1
    }

    /// A note that is a mark for a named subject.
    private func gradeAction(_ text: String) -> (value: Int, id: UUID, subject: String)? {
        guard let value = InboxGrade.value(in: text), let subjects = schedule.active?.subjects,
              let cmd = GradeCommand.parse(text, subjects: subjects, todayLessons: [], today: .today(), now: TimeOfDay(date: Date())),
              let sid = cmd.subjectID, let s = schedule.active?.subject(id: sid) else { return nil }
        return (value, sid, s.displayShort)
    }
}
