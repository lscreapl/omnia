import SwiftUI
import OmniaDomain

/// Turn mini-apps on/off and reorder them. Always reachable, so a disabled module can come back.
struct ModulesSettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            List {
                Section {
                    ForEach(app.modules.order) { module in
                        Toggle(isOn: Binding(
                            get: { app.modules.isEnabled(module) },
                            set: { app.modules.set(module, enabled: $0) }
                        )) {
                            Label {
                                VStack(alignment: .leading) {
                                    Text(module.titleRu)
                                    Text(module.subtitleRu).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: module.symbol)
                            }
                        }
                    }
                    .onMove { from, to in
                        app.modules.order.move(fromOffsets: from, toOffset: to)
                    }
                } footer: {
                    Text("Выключенные модули пропадают с главного экрана и из виджетов. Данные остаются.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Модули")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
