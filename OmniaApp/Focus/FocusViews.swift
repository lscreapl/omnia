import SwiftUI
import OmniaDomain

/// Full-screen-ish timer for the running focus block.
struct FocusSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let focus = FocusModel.shared

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 24) {
                    if let s = focus.active {
                        Spacer()
                        Text(s.title).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                        if s.isOver(at: context.date) {
                            Text("Готово!").font(.system(size: 56, weight: .semibold, design: .rounded))
                            Text("\(FocusStats.format(minutes: s.plannedMinutes)) сосредоточенной работы")
                                .foregroundStyle(.secondary)
                        } else {
                            Text(timerInterval: context.date...s.plannedEnd, countsDown: true)
                                .font(.system(size: 64, weight: .semibold, design: .rounded).monospacedDigit())
                            ProgressView(value: context.date.timeIntervalSince(s.start),
                                         total: Double(s.plannedMinutes * 60))
                                .padding(.horizontal, 40)
                        }
                        Spacer()
                        Button(s.isOver(at: context.date) ? "Завершить" : "Остановить") {
                            focus.stop()
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    } else {
                        ContentUnavailableView("Фокус не запущен", systemImage: "timer")
                    }
                }
                .padding()
            }
            .navigationTitle("Фокус")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Свернуть") { dismiss() } } }
        }
    }
}

/// Home card while a block is running.
struct FocusCard: View {
    let session: FocusSession
    let now: Date
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.title2).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Фокус · \(session.title)").lineLimit(1)
                    if session.isOver(at: now) {
                        Text("Время вышло — отметь завершение").font(.caption).foregroundStyle(.secondary)
                    } else {
                        let left = Int(session.plannedEnd.timeIntervalSince(now) / 60) + 1
                        Text("осталось \(FocusStats.format(minutes: left))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// "Фокус 25 мин" etc. for context menus.
struct FocusStartMenu: View {
    let title: String
    var subjectID: UUID? = nil
    var taskID: UUID? = nil
    var onStart: () -> Void = {}

    var body: some View {
        Menu {
            ForEach(FocusModel.lengths, id: \.self) { m in
                Button(FocusStats.format(minutes: m)) {
                    FocusModel.shared.start(title: title, minutes: m, subjectID: subjectID, taskID: taskID)
                    onStart()
                }
            }
        } label: {
            Label("Фокус", systemImage: "timer")
        }
    }
}
