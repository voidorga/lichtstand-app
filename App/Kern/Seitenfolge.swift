#if DEBUG
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Öffnet mehrere Seiten in einem Start nacheinander, damit ein Bedientest nicht für jede die App neu startet.
/// Start: `-pruefansicht seitenfolge -seiten schlaf,profil`. Mit dem Ruf `lichtstand.seite.weiter` kommt die nächste.
struct Seitenfolge: View {
    @Environment(AppModel.self) private var model
    @State private var index = 0

    /// Seiten, die es als eigene Prüfansicht nicht gibt.
    private enum Extra: String {
        case profil, appearance, mitteilungen, datenSichern, health, rechnung, rechnungThema, quellen, kalenderblatt, koerperBlatt
        case naehrwerte, qualitaet, mengeEssen, trinken, koffeinSeite, eintragNeu, kraft, kraftLeer, reihenfolge
    }

    private static let names: [String] = {
        let args = Pruefansicht.arguments
        guard let i = args.firstIndex(of: "-seiten"), args.indices.contains(i + 1) else { return [] }
        return args[i + 1].split(separator: ",").map(String.init)
    }()

    private static let next = Notification.Name("seite.next")
    private static let listens: Void = {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { NotificationCenter.default.post(name: Seitenfolge.next, object: nil) }
        }, "lichtstand.seite.weiter" as CFString, nil, .deliverImmediately)
    }()

    var body: some View {
        Group {
            if Self.names.indices.contains(index) {
                page(Self.names[index]).id(index)
                    // Daran erkennt der Test, dass die nächste Seite steht.
                    .overlay(alignment: .topLeading) { Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("seite-\(Self.names[index])") }
            }
        }
        .onAppear { _ = Self.listens }
        .onReceive(NotificationCenter.default.publisher(for: Self.next)) { _ in index += 1 }
    }

    /// Ein unbekannter Name bleibt leer, das meldet der Test.
    @ViewBuilder private func page(_ name: String) -> some View {
        if let screen = Pruefansicht(rawValue: name) { screen.view(model) } else if let extra = Extra(rawValue: name) { view(extra) }
    }

    @ViewBuilder private func view(_ extra: Extra) -> some View {
        switch extra {
        case .profil: NavigationStack { ProfilView() }
        case .appearance: NavigationStack { AppearanceView() }
        case .mitteilungen: NavigationStack { MitteilungenView() }
        case .datenSichern: NavigationStack { DatenSichernView() }
        case .health: NavigationStack { HealthEinstellungenView() }
        case .rechnung: NavigationStack { RechnungView() }
        // Wie in der App mit Zurück-Knopf: Ohne ihn hätte die Seite keine Kopfleiste, und die Maske endete mitten in der Uhrzeit.
        case .rechnungThema: NavigationStack(path: .constant([0])) { Color.clear.navigationDestination(for: Int.self) { _ in RechnungView.zyklus() } }
        case .quellen: NavigationStack { QuellenView() }
        case .kalenderblatt: CalendarSheet()
        case .koerperBlatt: if let report = model.output.shareableBioAge { VertrauenBlatt(report: report, trust: model.trust(in: report)) {} }
        case .naehrwerte: if let report = model.report(.today)?.nutrition { ErnaehrungWerteBlatt(report: report) }
        case .qualitaet: if let report = model.report(.today)?.nutrition { ErnaehrungScoreBlatt(report: report, isToday: true) }
        case .mengeEssen: if let food = model.data.meals.last?.food { NavigationStack { EssenMengeView(food: food, day: .today, date: nil) { _ in } } }
        case .trinken: TagebuchTrinkBlatt(drink: .water, day: .today)
        case .koffeinSeite: KoffeinSeite()
        case .eintragNeu: TagebuchNeuView()
        case .kraft: if let routine = model.data.routines.first { KraftProbe(session: StrengthSession(routineID: routine.id, title: routine.name, blocks: routine.blocks)) }
        case .kraftLeer: KraftProbe(session: StrengthSession(title: "Krafttraining"))
        case .reihenfolge: if let routine = model.data.routines.first { TrainingReihenfolge(blocks: routine.blocks) { _ in } }
        }
    }
}

/// Die Trainingsseite für sich, ohne Blatt und ohne Eintrag in den Daten.
private struct KraftProbe: View {
    @Environment(AppModel.self) private var model
    @State private var control: KraftSteuerung
    init(session: StrengthSession) { _control = State(initialValue: KraftSteuerung(session: session)) }
    var body: some View { KraftView(control: control).onAppear { control.attach(model) } }
}
#endif
