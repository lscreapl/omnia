import SwiftUI
import SwiftData
import OmniaData

/// Quick capture: anything goes here first, sorted later.
struct InboxView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<InboxRecord> { !$0.isArchived }, sort: \InboxRecord.createdAt, order: .reverse)
    private var items: [InboxRecord]
    @State private var text = ""
    @FocusState private var focused: Bool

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
                        Text(item.createdAt, format: .dateTime.day().month().hour().minute())
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .swipeActions(edge: .leading) {
                        Button("В задачи", systemImage: "checklist") {
                            context.insert(TaskRecord(title: item.text))
                            item.isArchived = true
                            try? context.save()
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
        .toolbar {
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
