import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was nach dem Verbinden aus Apple Health kam. Gelesen wird so viel, wie die Vergleiche von heute brauchen, dann stimmen die Ringe mit der Übersicht überein.
struct StartWerte: Sendable {
    /// Vergleichswerte reichen 60 Tage zurück, dazu die Tage, aus denen deren erste entstehen.
    static let days = 90
    /// `nil`: nicht gelesen, weil es noch läuft, gescheitert ist oder das Gerät kein Apple Health hat.
    var records: [DayKey: DayRecord]?
    var today: DayReport?
    private var rings: RingSet?

    /// Ringe und Satz wissen, ob es an anderen Tagen Werte gibt, wie in der Übersicht.
    mutating func take(_ output: EngineOutput, source: HealthSource) {
        today = output.days[.today]; rings = RingSet(output, on: .today, today: .today, source: source)
    }
    func rings(_ source: HealthSource) -> RingSet { rings ?? RingSet(nil, source: source) }
}

/// Letzte Seite: Ringe mit echten Werten oder leer, nie mit Beispielen.
struct StartEnde<Rest: View>: View {
    let name: String?, values: StartWerte, isLoading: Bool, hasHealth: Bool
    /// Erinnerungen sind an, aber es gibt noch keine Nacht, aus der ihre Uhrzeit entsteht.
    let waitsForNight: Bool
    /// Die Ringe sind unterwegs in die Übersicht, der Rest macht Platz.
    let isLeaving: Bool, showsRings: Bool
    @Binding var wantsWeather: Bool
    @ViewBuilder let rest: Rest
    @Environment(\.dynamicTypeSize) private var typeSize

    private var rings: RingSet { values.rings(hasHealth ? .connected : .unavailable) }

    var body: some View {
        StartSeite(title: name.map { "Alles bereit, \($0)" } ?? "Alles bereit", text: isLoading ? "Lichtstand liest deine Werte …" : rings.intro) {
            row
            VStack(spacing: 10) {
                if hasHealth {
                    StartPunkt(symbol: "applewatch", color: Theme.accent, title: "Uhr nachts tragen", text: "Hast du eine Apple Watch, misst sie im Schlaf HRV und Puls. Lade sie am besten abends kurz auf.")
                }
                StartWetter(isOn: $wantsWeather)
                if waitsForNight { Text.ganz(Reminders.firstNightNote).font(.footnote).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center) }
                rest
            }
            .abgang(isLeaving)
        }
        .environment(\.startHeading, !isLeaving)
    }

    private var row: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.m))
        return layout {
            ForEach(RingKind.allCases) { (kind: RingKind) in
                RingTile(kind.name, ring: rings[kind], ramp: kind.ramp, target: kind == .load ? values.today?.load?.target.range : nil, size: 109, label: Ringflug.label)
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { Ringflug.shared.leaves(kind, from: $0) }
            }
        }
        .environment(\.ringEntrance, .counts).opacity(showsRings ? 1 : 0).frame(maxWidth: .infinity)
    }
}

extension View {
    /// Wird beim Öffnen der Übersicht blass und etwas kleiner.
    func abgang(_ isLeaving: Bool) -> some View {
        opacity(isLeaving ? 0 : 1).animation(.easeInOut(duration: 0.35), value: isLeaving).scaleEffect(isLeaving ? 0.94 : 1).animation(.easeInOut(duration: 0.5), value: isLeaving)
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
