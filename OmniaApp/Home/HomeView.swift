import SwiftUI
import OmniaDomain

/// Two-column grid of enabled mini-apps.
struct HomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(ScheduleModel.self) private var schedule
    @State private var showModules = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if app.modules.isEnabled(.schedule) {
                    NextLessonCard()
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(app.modules.enabled) { module in
                        NavigationLink(value: module) {
                            ModuleTile(module: module)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if app.modules.enabled.isEmpty {
                    ContentUnavailableView("Все модули выключены", systemImage: "square.grid.2x2",
                                           description: Text("Включи нужные в разделе «Модули»."))
                }
            }
            .padding()
        }
        .navigationTitle("Omnia")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Модули", systemImage: "square.grid.2x2") { showModules = true }
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Настройки", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $showModules) {
            ModulesSettingsView()
        }
    }
}

struct ModuleTile: View {
    let module: AppModule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: module.symbol)
                .font(.title2)
                .foregroundStyle(.tint)
            Spacer(minLength: 0)
            Text(module.titleRu)
                .font(.headline)
            Text(module.subtitleRu)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .padding(14)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// "Сейчас / Дальше" strip on top of the home screen.
struct NextLessonCard: View {
    @Environment(ScheduleModel.self) private var schedule

    var body: some View {
        TimelineView(.everyMinute) { context in
            let today = LocalDay(date: context.date)
            let now = TimeOfDay(minutes: Calendar.current.component(.hour, from: context.date) * 60
                                + Calendar.current.component(.minute, from: context.date))
            let next = schedule.upcoming(from: today, time: now, limit: 2)
            if let first = next.first {
                NavigationLink(value: AppModule.schedule) {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(hex: first.subject.colorHex))
                            .frame(width: 5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(first.day == today && first.time.contains(now) ? "Сейчас" : label(for: first.day, today: today))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(first.subject.name).font(.headline)
                            Text("\(first.time.description) · \(first.slot.number) пара\(first.occurrence.room.map { " · \($0)" } ?? "")")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func label(for day: LocalDay, today: LocalDay) -> String {
        switch LocalDay.days(from: today, to: day) {
        case 0: "Сегодня"
        case 1: "Завтра"
        default: "\(day.weekday.fullRu), \(day.day).\(String(format: "%02d", day.month))"
        }
    }
}
