import SwiftUI
import SwiftData
import OmniaData
import OmniaDomain

/// Turns one exam-like task into a few preparation tasks spread over the free-er days before it.
struct ExamPrepSheet: View {
    let exam: TaskRecord
    let examDay: LocalDay
    @Environment(ScheduleModel.self) private var schedule
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var sessions = 1
    @State private var includeToday = false

    private var today: LocalDay { .today() }

    private var busy: [LocalDay: Int] {
        var counts: [LocalDay: Int] = [:]
        for l in schedule.lessons(from: today, through: examDay) where l.occurrence.status == .scheduled {
            counts[l.day, default: 0] += 1
        }
        return counts
    }

    private var plan: [ExamPrepPlanner.Session] {
        ExamPrepPlanner.plan(examTitle: exam.title, examDay: examDay, today: today, sessions: sessions,
                             lessonsPerDay: busy, startToday: includeToday)
    }

    var body: some View {
        NavigationStack {
            let plan = plan
            let busy = busy
            Form {
                Section {
                    LabeledContent(exam.title, value: dayLabel(examDay))
                } footer: {
                    Text("Разложу подготовку по дням до экзамена, выбирая дни, где меньше пар. Последний день — повторение.")
                }
                Section {
                    Stepper("Занятий: \(sessions)", value: $sessions, in: 1...6)
                    Toggle("Можно начать сегодня", isOn: $includeToday)
                }
                Section("План") {
                    if plan.isEmpty {
                        Text("До экзамена не осталось свободных дней.").foregroundStyle(.secondary)
                    }
                    ForEach(plan, id: \.day) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title)
                            let n = busy[s.day] ?? 0
                            Text(dayLabel(s.day) + " · " + (n == 0 ? "пар нет" : RussianPlural.count(n, "пара", "пары", "пар")))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Подготовка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Создать") { create(plan) }.disabled(plan.isEmpty)
                }
            }
            .onAppear { sessions = ExamPrepPlanner.suggestedSessions(today: today, examDay: examDay) }
        }
    }

    private func create(_ plan: [ExamPrepPlanner.Session]) {
        for s in plan {
            context.insert(TaskRecord(title: s.title, dueDay: s.day, subjectID: exam.subjectID))
        }
        try? context.save()
        schedule.refreshWidgets()
        dismiss()
    }

    private func dayLabel(_ d: LocalDay) -> String {
        "\(d.weekday.shortRu) \(d.day).\(String(format: "%02d", d.month))"
    }
}
