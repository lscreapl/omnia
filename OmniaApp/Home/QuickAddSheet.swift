import SwiftUI
import SwiftData
import OmniaDomain
import OmniaData

/// One field for everything: a task (date and subject recognised) or a note for the Inbox.
struct QuickAddSheet: View {
    enum Kind: String, CaseIterable { case task = "Задача", note = "Заметка" }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ScheduleModel.self) private var schedule
    @State private var text = ""
    @State private var kind: Kind
    @FocusState private var focused: Bool

    init(kind: Kind = .task) {
        _kind = State(initialValue: kind)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Что", selection: $kind) {
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    TextField(kind == .task ? "Решить №5 по физике к пятнице" : "Мысль, идея, что угодно", text: $text, axis: .vertical)
                        .lineLimit(1...6)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                } footer: {
                    if kind == .task, !trimmed.isEmpty,
                       let summary = TaskCreation.plan(trimmed, schedule: schedule).summary {
                        Label(summary, systemImage: "calendar.badge.clock")
                    }
                }
            }
            .navigationTitle("Добавить")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить", action: save).disabled(trimmed.isEmpty)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func save() {
        guard !trimmed.isEmpty else { return }
        switch kind {
        case .task:
            TaskCreation.create(TaskCreation.plan(trimmed, schedule: schedule), schedule: schedule, context: context)
        case .note:
            context.insert(InboxRecord(text: trimmed))
            try? context.save()
        }
        dismiss()
    }
}
