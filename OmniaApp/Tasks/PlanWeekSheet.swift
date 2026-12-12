import SwiftUI
import SwiftData
import OmniaData
import OmniaDomain

/// Preview of "Распланировать неделю": undated and overdue tasks spread over the lightest days.
struct PlanWeekSheet: View {
    let tasks: [TaskRecord]
    @Environment(\.modelContext) private var context
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.dismiss) private var dismiss
    @State private var plan: [UUID: LocalDay] = [:]

    var body: some View {
        NavigationStack {
            List {
                let byDay = Dictionary(grouping: tasks.filter { plan[$0.id] != nil }) { plan[$0.id]! }
                ForEach(byDay.keys.sorted(), id: \.self) { day in
                    Section(header(day)) {
                        ForEach(byDay[day] ?? []) { t in
                            Text(t.title)
                        }
                    }
                }
            }
            .navigationTitle("План на неделю")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Text("Задачи без срока и просроченные разложены по дням, где меньше пар и дел.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Применить") {
                        for t in tasks { if let d = plan[t.id] { t.due = d } }
                        try? context.save()
                        schedule.refreshWidgets()
                        dismiss()
                    }
                    .disabled(plan.isEmpty)
                }
            }
            .onAppear(perform: makePlan)
        }
    }

    private func header(_ day: LocalDay) -> String {
        let lessons = schedule.lessons(from: day, through: day).filter { $0.occurrence.status == .scheduled }.count
        let name = day == LocalDay.today() ? "Сегодня" : day == LocalDay.today().adding(days: 1) ? "Завтра" : day.weekday.fullRu
        return "\(name), \(day.day).\(String(format: "%02d", day.month))" + (lessons > 0 ? " · пар: \(lessons)" : "")
    }

    private func makePlan() {
        let today = LocalDay.today()
        var lessonsPerDay: [LocalDay: Int] = [:]
        for l in schedule.lessons(from: today, through: today.adding(days: 8)) where l.occurrence.status == .scheduled {
            lessonsPerDay[l.day, default: 0] += 1
        }
        let open = (try? context.fetch(FetchDescriptor<TaskRecord>(predicate: #Predicate { !$0.isDone }))) ?? []
        var tasksPerDay: [LocalDay: Int] = [:]
        for t in open { if let d = t.due, d >= today { tasksPerDay[d, default: 0] += 1 } }
        let evening = Calendar.current.component(.hour, from: Date()) >= 18
        plan = WeekPlanner.plan(undated: tasks.map(\.id), today: today,
                                lessonsPerDay: lessonsPerDay, tasksPerDay: tasksPerDay, includeToday: !evening)
    }
}
