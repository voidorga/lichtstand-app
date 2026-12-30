import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was die Übersicht zeigt.
struct UebersichtEinstellungenView: View {
    var body: some View {
        Form {
            SchwerpunktAbschnitt()
            WetterAbschnitt()
        }
        .unterLeisteAusblenden().lichtForm()
        .navigationTitle("Übersicht").navigationBarTitleDisplayMode(.inline)
    }

    /// Zweite Zeile in den Einstellungen.
    static func summary(_ settings: AppSettings) -> String {
        [settings.focus.map { "Schwerpunkt \($0.name)" }, settings.weatherEnabled ? "Wetter an" : "Wetter aus"].compactMap { $0 }.joined(separator: ", ")
    }
}

private struct SchwerpunktAbschnitt: View {
    @Environment(AppModel.self) private var model
    private static let options: [(value: Focus?, name: String)] = [
        (value: nil, name: "Keiner"), (value: .sleep, name: Focus.sleep.name), (value: .recovery, name: Focus.recovery.name),
        (value: .training, name: Focus.training.name), (value: .food, name: Focus.food.name),
    ]
    private var selection: Binding<Focus?> {
        Binding(get: { model.data.settings.focus }, set: { focus in model.update(\.settings, recompute: false) { $0.focus = focus } })
    }

    var body: some View {
        Section {
            MenueFeld(title: "Schwerpunkt", selection: selection, options: Self.options)
        } header: { FormTitel("Schwerpunkt") } footer: { Text.ganz("Dieser Bereich steht als Erstes unter den Ringen.") }
        .listRowBackground(Theme.card)
    }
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
