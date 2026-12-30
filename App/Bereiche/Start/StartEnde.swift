import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was nach dem Verbinden aus Apple Health kam. Gelesen wird so viel, wie die Vergleiche von heute brauchen, dann stimmen die Ringe mit der Übersicht überein.
struct StartWerte: Sendable {
    /// Vergleichswerte reichen 60 Tage zurück, dazu die Tage, aus denen deren erste entstehen.
    static let days = 90
    var records: [DayKey: DayRecord] = [:]
    var today: DayReport?

    var hasScore: Bool { today?.load != nil || today?.recovery != nil || today?.sleep != nil }
}

/// Letzte Seite: Ringe mit echten Werten oder leer, nie mit Beispielen.
struct StartEnde<Rest: View>: View {
    let name: String?, values: StartWerte, isLoading: Bool, offer: GoalOffer?
    /// Ohne Apple Health auf dem Gerät gibt es nur die Beispieldaten.
    let hasHealth: Bool
    @Binding var takesOffer: Bool
    @Binding var wantsWeather: Bool
    @ViewBuilder let rest: Rest

    private var text: String {
        let first = "Erholung siehst du nach \(RecoveryReport.firstNight) Nächten mit HRV und Puls, etwa von einer Apple Watch."
        if !hasHealth { return "Auf diesem Gerät gibt es kein Apple Health. Sieh dir Lichtstand mit Beispieldaten an." }
        if isLoading { return "Lichtstand liest deine Werte …" }
        if values.today?.recovery != nil { return "Deine ersten Werte sind da." }
        return values.hasScore ? "Deine ersten Werte sind da. \(first)" : "Schlaf und Belastung erscheinen, sobald Werte da sind. \(first)"
    }

    var body: some View {
        StartSeite(title: name.map { "Alles bereit, \($0)" } ?? "Alles bereit", text: text) {
            if hasHealth { rings }
            VStack(spacing: 10) {
                if let offer { StartZielFrage(offer: offer, takesOffer: $takesOffer) }
                if hasHealth {
                    StartPunkt(symbol: "applewatch", color: Theme.accent, title: "Uhr nachts tragen", text: "Hast du eine Apple Watch, misst sie im Schlaf HRV und Puls. Lade sie am besten abends kurz auf.")
                }
                StartWetter(isOn: $wantsWeather)
                rest
            }
        }
    }

    private var rings: some View {
        HStack(alignment: .top, spacing: Theme.Space.m) {
            ForEach(DayScore.allCases) { (score: DayScore) in
                let value = score.value(values.today)
                VStack(spacing: Theme.Space.s) {
                    ScoreRing(value: value, ramp: score.ramp, target: score == .load ? values.today?.load?.target.range : nil).frame(maxWidth: 109)
                    Text(score.name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text.opacity(0.78)).lineLimit(1).minimumScaleFactor(0.7)
                        // Sonst schrumpft nur der längste Name.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(score.name) \(value.map { Format.number($0) } ?? (isLoading ? "wird geladen" : "noch kein Wert"))")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Apple Health käme auf ein anderes Ziel. Das bestätigte bleibt, bis jemand umschaltet.
private struct StartZielFrage: View {
    let offer: GoalOffer
    @Binding var takesOffer: Bool

    private func text(_ measured: Double) -> String {
        let kcal = "Deine Messwerte ergeben \(Format.number(measured)) kcal statt \(Format.number(offer.chosenKcal)). Eingeschaltet rechnet Lichtstand jeden Tag neu, sonst bleibt dein Ziel."
        guard let protein = offer.protein else { return kcal }
        return kcal + " Protein richtet sich nach deinem Gewicht, zurzeit \(Format.number(protein)) g."
    }

    var body: some View {
        if let measured = offer.measuredKcal {
            StartSchalter(symbol: "flame.fill", color: Theme.nutrition, title: "Ziel aus Apple Health", text: text(measured), isOn: $takesOffer)
        } else if let protein = offer.protein {
            StartPunkt(symbol: "scalemass.fill", color: Theme.nutrition, title: "Protein angepasst", text: "Mit deinem Gewicht aus Apple Health sind es \(Format.number(protein)) g am Tag. Deine Kalorien bleiben.")
        }
    }
}

/// Wetter gleich beim Einstieg einschalten. Die Frage von iOS nach dem Standort kommt direkt beim Umlegen.
private struct StartWetter: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            StartSchalter(symbol: "cloud.sun.fill", color: Theme.water, title: "Wetter anzeigen", text: WeatherService.privacy, isOn: $isOn)
            if isOn, let problem = WeatherService.shared.problem { Text.ganz(problem).font(.footnote).foregroundStyle(Theme.attention).multilineTextAlignment(.center) }
        }
        .onChange(of: isOn) { _, isOn in if isOn { Task { await WeatherService.shared.refresh() } } else { WeatherService.shared.stop() } }
    }
}
