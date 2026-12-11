import SwiftUI
import OmniaDomain

/// Forecast for the current place and a warning before the next time you leave for classes.
struct WeatherView: View {
    @State private var model = WeatherModel.shared
    @State private var showSettings = false

    var body: some View {
        List {
            if let f = model.forecast {
                Section {
                    CurrentWeatherHeader(place: model.placeTitle, current: f.current, today: f.daily.first)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section("Следующий выход") {
                    DepartureRow(model: model)
                }

                Section("По часам") {
                    HourlyStrip(hours: f.hours(from: Date(), count: 24))
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                }

                if !f.daily.isEmpty {
                    Section("По дням") {
                        ForEach(f.daily, id: \.day) { DailyRow(day: $0) }
                    }
                }

                Section {
                } footer: {
                    Text("Обновлено \(f.fetchedAt.formatted(.relative(presentation: .named).locale(.ru))) · Open-Meteo")
                }
            } else if model.isLoading {
                ProgressView("Загружаю прогноз…")
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            } else {
                ContentUnavailableView {
                    Label("Нет прогноза", systemImage: "cloud.sun")
                } description: {
                    Text(model.lastError ?? "Разреши геолокацию или выбери город.")
                } actions: {
                    Button("Обновить") { Task { await model.refresh(force: true) } }
                    Button("Выбрать город") { showSettings = true }
                }
                .listRowBackground(Color.clear)
            }

            if let error = model.lastError, model.forecast != nil {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Погода")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Настройки", systemImage: "slider.horizontal.3") { showSettings = true }
            }
        }
        .refreshable { await model.refresh(force: true) }
        .task { await model.refresh(force: false) }
        .sheet(isPresented: $showSettings) {
            NavigationStack { WeatherSettingsView(model: model) }
        }
    }
}

extension Locale {
    static let ru = Locale(identifier: "ru_RU")
}

private struct CurrentWeatherHeader: View {
    let place: String
    let current: WeatherPoint
    let today: DailyWeather?

    var body: some View {
        VStack(spacing: 6) {
            Text(place)
                .font(.headline)
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: current.code.symbol(isDay: current.isDay))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 44))
                Text(WeatherFormat.temperature(current.temperature))
                    .font(.system(size: 64, weight: .light, design: .rounded))
            }
            Text(current.code.titleRu)
                .font(.title3)
            Text(feelsLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Ветер \(Int(current.windSpeed.rounded())) км/ч")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private var feelsLine: String {
        var line = "Ощущается как \(WeatherFormat.temperature(current.apparentTemperature))"
        if let today {
            line += " · \(WeatherFormat.temperature(today.temperatureMin))…\(WeatherFormat.temperature(today.temperatureMax))"
        }
        return line
    }
}

private struct DepartureRow: View {
    let model: WeatherModel

    var body: some View {
        if let w = model.departureWeather() {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(DayLabel.text(w.departure.day)) в \(w.departure.leaveTime.description)")
                        .font(.headline)
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(w.hazards, id: \.self) { Image(systemName: $0.symbol) }
                    }
                    .foregroundStyle(.orange)
                }
                Text("\(w.departure.subjectName) в \(w.departure.lessonTime.description), дорога \(model.settings.travelMinutes) мин")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(w.adviceRu)
                    .font(.subheadline)
                    .foregroundStyle(w.isWarning ? Color.orange : Color.primary)
                if let fire = model.scheduledNotification {
                    Label("Напомню \(fire.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(.ru)))", systemImage: "bell")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if w.isWarning && model.settings.notificationsEnabled
                            && model.notificationAuthorization == .notDetermined {
                    Button("Включить уведомления", systemImage: "bell.badge") {
                        Task { await model.requestNotifications() }
                    }
                    .font(.footnote)
                }
            }
            .padding(.vertical, 4)
        } else if model.departure() == nil {
            Text("В ближайшую неделю пар нет.")
                .foregroundStyle(.secondary)
        } else {
            Text("Прогноз ещё загружается.")
                .foregroundStyle(.secondary)
        }
    }
}

enum DayLabel {
    static func text(_ day: LocalDay, today: LocalDay = .today()) -> String {
        switch LocalDay.days(from: today, to: day) {
        case 0: return "Сегодня"
        case 1: return "Завтра"
        case 2: return "Послезавтра"
        default:
            guard let date = day.date() else { return day.iso }
            return date.formatted(.dateTime.weekday(.wide).locale(.ru)).capitalized(with: .ru)
        }
    }
}

private struct HourlyStrip: View {
    let hours: [WeatherPoint]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 18) {
                ForEach(hours, id: \.time) { h in
                    VStack(spacing: 6) {
                        Text(h.time.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(.ru)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Image(systemName: h.code.symbol(isDay: h.isDay))
                            .symbolRenderingMode(.multicolor)
                            .frame(height: 22)
                        Text(WeatherFormat.temperature(h.temperature))
                            .font(.callout.monospacedDigit())
                        Text(h.precipitationProbability.map { $0 >= 20 ? "\($0)%" : " " } ?? " ")
                            .font(.caption2)
                            .foregroundStyle(.blue)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

private struct DailyRow: View {
    let day: DailyWeather

    var body: some View {
        HStack {
            Text(DayLabel.text(day.day))
                .frame(width: 110, alignment: .leading)
            Image(systemName: day.code.symbol())
                .symbolRenderingMode(.multicolor)
                .frame(width: 28)
            if let p = day.precipitationProbabilityMax, p >= 20 {
                Text("\(p)%").font(.caption).foregroundStyle(.blue)
            }
            Spacer()
            Text("\(WeatherFormat.temperature(day.temperatureMin))  \(WeatherFormat.temperature(day.temperatureMax))")
                .monospacedDigit()
        }
    }
}
