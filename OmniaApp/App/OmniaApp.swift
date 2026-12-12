import SwiftUI
import SwiftData
import WidgetKit
import OmniaDomain
import OmniaData

@main
struct OmniaApp: App {
    let container: ModelContainer
    @State private var app: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        container = AppEnvironment.container
        _app = State(initialValue: AppEnvironment.model)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let screen = ScreenshotMode.screen {
                    ScreenshotRootView(screen: screen)
                } else {
                    RootView()
                }
            }
                .environment(app)
                .environment(app.schedule)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background || phase == .active {
                app.schedule.refreshWidgets()
            }
            if phase == .background { ServerSync.autoSendIfNeeded(context: container.mainContext) }
        }
    }
}

/// The one database and app model of the process, shared by the UI and Siri / Shortcuts intents
/// (an intent can run before or without any window).
enum AppEnvironment {
    static let container: ModelContainer = {
        ScreenshotMode.prepareDefaults()
        do {
            return try OmniaDatabase.makeContainer(inMemory: ScreenshotMode.isActive)
        } catch {
            // A broken store must not brick the app: fall back to memory.
            return try! OmniaDatabase.makeContainer(inMemory: true)
        }
    }()

    static let model: AppModel = {
        let model = AppModel(context: container.mainContext)
        ScreenshotMode.seed(context: container.mainContext, schedule: model.schedule)
        return model
    }()
}

/// App-wide state: enabled modules and per-module models.
@Observable
final class AppModel {
    var modules: ModuleSettings {
        didSet { save() }
    }
    let schedule: ScheduleModel
    let context: ModelContext

    init(context: ModelContext) {
        self.context = context
        if let data = UserDefaults.standard.data(forKey: ModuleSettings.defaultsKey),
           var decoded = try? JSONDecoder().decode(ModuleSettings.self, from: data) {
            decoded.normalize()
            modules = decoded
        } else {
            modules = ModuleSettings()
        }
        schedule = ScheduleModel(repository: ScheduleRepository(context: context))
        schedule.scheduleEnabled = modules.isEnabled(.schedule)
        schedule.weatherEnabled = modules.isEnabled(.weather)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(modules) {
            UserDefaults.standard.set(data, forKey: ModuleSettings.defaultsKey)
        }
        schedule.scheduleEnabled = modules.isEnabled(.schedule)
        schedule.weatherEnabled = modules.isEnabled(.weather)
        schedule.refreshWidgets()
    }
}

struct RootView: View {
    var body: some View {
        NavigationStack {
            HomeView()
                .navigationDestination(for: AppModule.self) { module in
                    ModuleView(module: module)
                }
        }
    }
}

struct ModuleView: View {
    let module: AppModule

    var body: some View {
        switch module {
        case .schedule: ScheduleScreen()
        case .tasks: TasksView()
        case .inbox: InboxView()
        case .voice: VoiceView()
        case .weather: WeatherView()
        }
    }
}
