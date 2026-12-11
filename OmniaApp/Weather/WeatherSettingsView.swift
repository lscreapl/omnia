import SwiftUI
import OmniaDomain

struct WeatherSettingsView: View {
    @Bindable var model: WeatherModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [SavedPlace] = []

    var body: some View {
        Form {
            Section {
                Button {
                    model.settings.place = nil
                } label: {
                    HStack {
                        Label("Текущее место", systemImage: "location")
                        Spacer()
                        if model.settings.place == nil { Image(systemName: "checkmark") }
                    }
                }
                if let p = model.settings.place {
                    HStack {
                        Label(p.name, systemImage: "mappin.and.ellipse")
                        Spacer()
                        Image(systemName: "checkmark")
                    }
                }
                TextField("Найти город", text: $query)
                    .autocorrectionDisabled()
                    .onSubmit { search() }
                    .onChange(of: query) { _, _ in search() }
                ForEach(results, id: \.self) { place in
                    Button {
                        model.settings.place = place
                        query = ""
                        results = []
                    } label: {
                        VStack(alignment: .leading) {
                            Text(place.name)
                            if let d = place.detail {
                                Text(d).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } header: {
                Text("Место")
            } footer: {
                if model.settings.place == nil && model.location.isDenied {
                    Text("Геолокация запрещена. Разреши её в Настройках iOS или выбери город.")
                }
            }

            Section {
                Stepper("Дорога: \(model.settings.travelMinutes) мин", value: $model.settings.travelMinutes, in: 5...180, step: 5)
            } header: {
                Text("Выход из дома")
            } footer: {
                Text("Выход = начало первой пары следующего учебного дня минус время дороги.")
            }

            Section {
                Toggle("Предупреждать о погоде", isOn: $model.settings.notificationsEnabled)
                    .onChange(of: model.settings.notificationsEnabled) { _, on in
                        if on { Task { await model.requestNotifications() } }
                    }
                if model.settings.notificationsEnabled {
                    Stepper(leadText, value: $model.settings.leadMinutes, in: 0...180, step: 5)
                    Stepper("Сильный холод: ощущается ≤ \(WeatherFormat.temperature(model.settings.coldThreshold))",
                            value: $model.settings.coldThreshold, in: -40...10, step: 1)
                    Picker("Осадки, если вероятность", selection: $model.settings.precipitationProbability) {
                        ForEach([30, 40, 50, 60, 70, 80], id: \.self) { Text("от \($0)%").tag($0) }
                    }
                }
            } header: {
                Text("Уведомление")
            } footer: {
                if model.notificationAuthorization == .denied {
                    Text("Уведомления для Omnia выключены в Настройках iOS.")
                } else {
                    Text("Придёт, только если по дороге дождь, снег или сильный холод.")
                }
            }
        }
        .navigationTitle("Погода")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Готово") { dismiss() }
            }
        }
    }

    private var leadText: String {
        let m = model.settings.leadMinutes
        return m == 0 ? "Напомнить: в момент выхода" : "Напомнить за \(m) мин до выхода"
    }

    private func search() {
        let q = query
        guard q.trimmingCharacters(in: .whitespaces).count >= 2 else {
            results = []
            return
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            guard q == query else { return }
            let found = await model.searchPlaces(q)
            if q == query { results = found }
        }
    }
}
