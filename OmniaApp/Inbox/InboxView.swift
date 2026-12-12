import SwiftUI
import SwiftData
import OmniaData

/// Quick capture: anything goes here first, sorted later.
struct InboxView: View {
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Query(filter: #Predicate<InboxRecord> { !$0.isArchived }, sort: \InboxRecord.createdAt, order: .reverse)
    private var items: [InboxRecord]
    @State private var text = ""
    @FocusState private var focused: Bool
    @State private var showTriage = false

    var body: some View {
        List {
            Section {
                TextField("Запиши мысль…", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($focused)
                    .onSubmit(add)
                    .submitLabel(.done)
            }
            Section {
                if items.isEmpty { Text("Пусто").foregroundStyle(.secondary) }
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.text)
                        HStack(spacing: 8) {
                            Text(item.createdAt, format: .dateTime.day().month().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            // Looks like a task (a date or a subject is mentioned): one tap to move it.
                            let plan = TaskCreation.plan(item.text, schedule: schedule)
                            if let summary = plan.summary {
                                Spacer(minLength: 0)
                                Button {
                                    item.isArchived = true
                                    TaskCreation.create(plan, schedule: schedule, context: context)
                                } label: {
                                    Label("В задачи · \(summary)", systemImage: "checklist")
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("В задачи", systemImage: "checklist") {
                            // Recognises due day and subject ("…по физике к пятнице").
                            item.isArchived = true
                            TaskCreation.create(TaskCreation.plan(item.text, schedule: schedule), schedule: schedule, context: context)
                        }
                        .tint(.blue)
                    }
                    .swipeActions {
                        Button("Архив", systemImage: "archivebox") {
                            item.isArchived = true
                            try? context.save()
                        }
                    }
                }
            }
        }
        .navigationTitle("Входящие")
        .sheet(isPresented: $showTriage) { InboxTriageSheet() }
        .toolbar {
            if items.count > 1 {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Разобрать", systemImage: "rectangle.stack") { showTriage = true }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить", action: add).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func add() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        context.insert(InboxRecord(text: t))
        try? context.save()
        text = ""
    }
}
