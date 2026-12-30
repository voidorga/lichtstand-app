import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was die Übersicht zeigt.
struct UebersichtEinstellungenView: View {
    var body: some View {
        Form {
            WetterAbschnitt()
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Übersicht").navigationBarTitleDisplayMode(.inline)
    }

    /// Zweite Zeile in den Einstellungen.
    static func summary(_ settings: AppSettings) -> String { settings.weatherEnabled ? "Wetter an" : "Wetter aus" }
}

private struct WetterAbschnitt: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.data.settings.weatherEnabled }, set: { isOn in
                model.update(\.settings, recompute: false) { $0.weatherEnabled = isOn }
                if isOn { Task { await WeatherService.shared.refresh() } } else { WeatherService.shared.stop() }
            })) { FarbLabel("Wetter anzeigen", "cloud.sun.fill", Theme.water) }
            if model.data.settings.weatherEnabled, let problem = WeatherService.shared.problem {
                Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention)
            }
            if let source = WeatherService.source { Link(destination: source) { Text.ganz("Wetterdaten von Open-Meteo.com").tapArea() }.formularZeile() }
        } header: { FormTitel("Wetter") } footer: {
            Text.ganz(WeatherService.privacy)
        }
        .listRowBackground(Theme.card)
    }
}
