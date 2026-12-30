import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was iPhone und Uhr im Hintergrund erfassen. Nur Anzeige, eintragen lässt sich hier nichts.
struct TagebuchAutomatisch: View {
    @Environment(AppModel.self) private var model
    let day: DayKey

    private struct Wert: Identifiable {
        let emoji: String, title: String, text: String
        var id: String { title }
        /// Ohne Messwert gibt es keine Zeile.
        init?(_ emoji: String, _ title: String, _ value: Double?, _ text: (Double) -> String) {
            guard let value else { return nil }
            self.emoji = emoji; self.title = title; self.text = text(value)
        }
    }

    /// Ein weiterer Wert ist hier eine Zeile. Schritte stehen immer da, damit die Gruppe nie leer ist.
    private var values: [Wert] {
        let record = model.records[day]
        return [
            Wert("👟", "Schritte", record?.steps ?? -1) { $0 < 0 ? "–" : Format.number($0) },
            Wert("📍", "Strecke", record?.distanceMeters) { "\(Format.number($0 / 1000, digits: 1)) km" },
            Wert("🪜", "Stockwerke", record?.flightsClimbed) { Format.number($0) },
            Wert("🔥", "Aktive Kalorien", record?.activeKcal) { "\(Format.number($0)) kcal" },
            Wert("⏱️", "Trainingsminuten", record?.exerciseMinutes) { "\(Format.number($0)) Min." },
            Wert("🧍", "Stehstunden", record?.standHours) { "\(Format.number($0)) Std." },
            Wert("☀️", "Tageslicht", record?.daylightMinutes) { Format.duration($0) },
        ].compactMap { $0 }
    }

    var body: some View {
        TagebuchGruppe(title: "Automatisch") {
            ForEach(values) { value in
                TagebuchReihe(emoji: value.emoji, title: value.title) { TagebuchWert(value.text) }
                    .accessibilityElement(children: .combine)
            }
        }
    }
}
