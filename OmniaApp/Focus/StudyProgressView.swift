import SwiftUI
import SwiftData
import Charts
import OmniaData
import OmniaDomain

/// The week at a glance: focus minutes and finished tasks per day, streak, focus by subject.
struct StudyProgressView: View {
    @Environment(ScheduleModel.self) private var schedule
    @Query(filter: #Predicate<TaskRecord> { $0.isDone }) private var doneTasks: [TaskRecord]
    private let focus = FocusModel.shared

    var body: some View {
        let today = LocalDay.today()
        let days = ProgressStats.daily(today: today, focus: focus.log,
                                       completed: doneTasks.compactMap { $0.completedAt.map { LocalDay(date: $0) } })
        let totalFocus = days.reduce(0) { $0 + $1.focusMinutes }
        let totalDone = days.reduce(0) { $0 + $1.tasksDone }
        let streak = ProgressStats.streak(days)
        List {
            Section {
                HStack(spacing: 0) {
                    stat(FocusStats.format(minutes: totalFocus), "в фокусе")
                    stat("\(totalDone)", RussianPlural.word(totalDone, "задача", "задачи", "задач"))
                    stat("\(streak)", "\(RussianPlural.word(streak, "день", "дня", "дней")) подряд")
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Последние 7 дней.")
            }

            Section("Фокус, минут") {
                Chart(days) { d in
                    BarMark(x: .value("День", d.day.weekday.shortRu), y: .value("Минуты", d.focusMinutes))
                        .foregroundStyle(d.day == today ? Color.accentColor : Color.accentColor.opacity(0.5))
                        .cornerRadius(4)
                }
                .frame(height: 160)
            }

            Section("Сделано задач") {
                Chart(days) { d in
                    BarMark(x: .value("День", d.day.weekday.shortRu), y: .value("Задачи", d.tasksDone))
                        .foregroundStyle(d.day == today ? Color.green : Color.green.opacity(0.5))
                        .cornerRadius(4)
                }
                .frame(height: 120)
            }

            let bySubject = FocusStats.minutesBySubject(focus.log, since: Date().addingTimeInterval(-7 * 86_400))
                .sorted { $0.value > $1.value }
            if !bySubject.isEmpty {
                Section("Фокус по предметам") {
                    ForEach(bySubject, id: \.key) { entry in
                        let subject = entry.key.flatMap { schedule.active?.subject(id: $0) }
                        HStack {
                            Circle().fill(Color(hex: subject?.colorHex ?? "#888888")).frame(width: 8, height: 8)
                            Text(subject?.name ?? "Без предмета")
                            Spacer()
                            Text(FocusStats.format(minutes: entry.value)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
        }
        .navigationTitle("Прогресс")
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
