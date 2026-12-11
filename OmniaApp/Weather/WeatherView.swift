import SwiftUI

/// Placeholder. Owned by the weather thread: Open-Meteo forecast and a warning before leaving home.
struct WeatherView: View {
    var body: some View {
        ContentUnavailableView("Погода скоро", systemImage: "cloud.sun",
                               description: Text("Прогноз и предупреждение перед выходом из дома."))
            .navigationTitle("Погода")
    }
}
