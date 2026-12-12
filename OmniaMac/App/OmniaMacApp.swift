import SwiftUI
import OmniaDomain

@main
struct OmniaMacApp: App {
    @State private var model = ArchiveModel()

    var body: some Scene {
        WindowGroup("Omnia") {
            MainView()
                .environment(model)
                .frame(minWidth: 820, minHeight: 520)
                .task { await model.start() }
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Обновить") { Task { await model.refresh(force: true) } }
                    .keyboardShortcut("r")
            }
        }

        Settings {
            MacSettingsView()
                .environment(model)
        }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable, Hashable {
    case today, schedule, tasks, grades, cards, ask, inbox, recordings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Сегодня"
        case .schedule: "Расписание"
        case .tasks: "Задачи"
        case .grades: "Оценки"
        case .cards: "Карточки"
        case .ask: "Спросить ИИ"
        case .inbox: "Входящие"
        case .recordings: "Записи"
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .schedule: "calendar"
        case .tasks: "checklist"
        case .grades: "graduationcap"
        case .cards: "rectangle.stack"
        case .ask: "sparkles"
        case .inbox: "tray"
        case .recordings: "waveform"
        }
    }
}

struct MainView: View {
    @Environment(ArchiveModel.self) private var model
    @SceneStorage("section") private var section: SidebarItem = .schedule
    @State private var importing = false
    @State private var query = ""

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: Binding($section)) { s in
                Label(s.title, systemImage: s.symbol)
                    .badge(badge(for: s))
                    .tag(s)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
            .safeAreaInset(edge: .bottom) { SyncStatusView().padding(10) }
        } detail: {
            if let archive = model.archive, !query.trimmingCharacters(in: .whitespaces).isEmpty {
                MacSearchView(archive: archive, query: query)
            } else if let archive = model.archive {
                switch section {
                case .today: TodayView(archive: archive)
                case .schedule: ScheduleWeekView(archive: archive)
                case .tasks: TasksListView(archive: archive)
                case .grades: GradesMacView(archive: archive)
                case .cards: FlashcardsMacView(archive: archive)
                case .ask: AskMacView(archive: archive)
                case .inbox: InboxListView(archive: archive)
                case .recordings: RecordingsView(archive: archive)
                }
            } else {
                EmptyArchiveView(importing: $importing)
            }
        }
        .searchable(text: $query, prompt: "Поиск")
        .toolbar {
            ToolbarItem {
                Button("Открыть архив…", systemImage: "doc") { importing = true }
            }
            ToolbarItem {
                Button("Обновить", systemImage: "arrow.clockwise") { Task { await model.refresh(force: true) } }
                    .disabled(!model.hasServer || model.isLoading)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { model.importFile(url) }
        }
    }

    private func badge(for s: SidebarItem) -> Int {
        guard let a = model.archive else { return 0 }
        switch s {
        case .tasks: return a.tasks.filter { !$0.isDone }.count
        case .inbox: return a.inbox.filter { !$0.isArchived }.count
        default: return 0
        }
    }
}

struct SyncStatusView: View {
    @Environment(ArchiveModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if model.isLoading {
                ProgressView().controlSize(.small)
            } else if let error = model.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if let archive = model.archive {
                Text("С \(archive.device.isEmpty ? "телефона" : archive.device)")
                Text(archive.exportedAt, format: .relative(presentation: .named))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .lineLimit(3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EmptyArchiveView: View {
    @Environment(ArchiveModel.self) private var model
    @Binding var importing: Bool

    var body: some View {
        ContentUnavailableView {
            Label("Пока пусто", systemImage: "iphone.and.arrow.forward")
        } description: {
            Text(model.hasServer
                 ? "На телефоне: Настройки → Свой сервер → «Отправить на сервер». Mac заберёт архив сам."
                 : "Укажи адрес своего сервера в настройках (⌘,) или открой файл архива.")
        } actions: {
            if model.hasServer {
                Button("Обновить") { Task { await model.refresh(force: true) } }
            } else {
                SettingsLink { Text("Настройки…") }
            }
            Button("Открыть архив…") { importing = true }
        }
    }
}
