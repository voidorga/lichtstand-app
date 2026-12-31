import LichtstandKit
import LichtstandUI
import SwiftUI

/// Kalorien und Protein am Tag. Zahl und Rechenweg kommen aus `GoalSuggestion`, derselben Rechnung wie auf der Seite Ernährung.
struct KalorienSeite: View {
    /// Meldet der Seite darunter, dass gesichert ist.
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    /// `nil`: noch nicht verstellt, dann gilt der gesicherte Stand.
    @State private var automatic: Bool?
    /// Bleibt stehen, wenn jemand „Automatisch“ aus- und wieder einschaltet.
    @State private var own: Double?
    @State private var protein: Double?

    private var saved: UserProfile { model.data.profile }
    private var isAutomatic: Bool { automatic ?? (saved.ownKcalGoal == nil) }
    private var ownGoal: Double? { own ?? saved.ownKcalGoal }
    private var perKg: Double { protein ?? saved.proteinPerKg }
    /// Das Profil, wie es nach „Sichern“ wäre.
    private var draft: UserProfile {
        var profile = saved
        profile.kcalGoal = isAutomatic ? nil : ownGoal; profile.proteinPerKg = perKg
        return profile
    }
    private var isChanged: Bool { draft.ownKcalGoal != saved.ownKcalGoal || perKg != saved.proteinPerKg }

    var body: some View {
        let shown = GoalSuggestion(profile: draft, records: model.records)
        ZielSeite(title: "Kalorien und Protein", isChanged: isChanged, save: save) {
            energySection(shown)
            proteinSection(shown)
        }
    }

    private func energySection(_ shown: GoalSuggestion) -> some View {
        Section {
            // Vor den ersten Werten fehlt die Zahl, bei der ein eigenes Ziel beginnt.
            Toggle(isOn: Binding(get: { isAutomatic }, set: { setAutomatic($0, start: shown.energy.automatic) })) { Text.ganz("Automatisch").blassWennGesperrt() }
                .toggleStyle(SchalterStil(isShort: true)).disabled(model.awaitsFirstValues && ownGoal == nil)
            VStack(spacing: Theme.Space.s) {
                if isAutomatic {
                    ZielZahl(value: model.awaitsFirstValues ? "–" : Format.number(shown.energy.kcal), unit: "kcal")
                } else {
                    ZielStufen(name: "Kalorien", range: .energy, value: Binding(get: { ownGoal }, set: { own = $0 })) { ZielZahl(value: Format.number(shown.energy.kcal), unit: "kcal") }
                }
                ZielSatz(model.awaitsFirstValues ? ZielText.reading : shown.energy.note)
                if let kept = shown.energy.own, !GoalRange.energy.allows(kept) { ZielSatz("Dein bisheriges Ziel liegt außerhalb von 1.200 bis 6.000 kcal. Es bleibt, bis du es änderst.") }
            }
            .frame(maxWidth: .infinity).zielKarte()
        } header: { FormTitel("Kalorien", info: Self.energyInfo) }
        .listRowBackground(Theme.card)
    }

    private func proteinSection(_ shown: GoalSuggestion) -> some View {
        Section {
            VStack(spacing: Theme.Space.s) {
                ZielStufen(name: "Protein", range: .protein, value: Binding(get: { perKg }, set: { protein = $0 })) { ZielZahl(value: ZielText.decimal(perKg), unit: "g je kg") }
                ZielSatz(model.awaitsFirstValues ? ZielText.reading : "Das sind \(Format.number(shown.goal.protein)) g am Tag")
                if !GoalRange.protein.allows(perKg) { ZielSatz("Dein bisheriges Ziel liegt außerhalb von 0,8 bis 3,0 g. Es bleibt, bis du es änderst.") }
            }
            .zielKarte()
        } header: {
            FormTitel("Protein", info: ["Vorgabe sind 1,6 g je Kilogramm Körpergewicht. Du kannst 0,8 bis 3,0 g einstellen.", "Mehr als 40 % deiner Kalorien werden es nie."])
        } footer: {
            if !model.awaitsFirstValues { Text.ganz(shown.isProteinCapped ? "\(shown.protein.note) Mehr als 40 % deiner Kalorien werden es nie." : shown.protein.note) }
        }
    }

    /// Steht auch auf der Seite Gewicht hinter dem „i“.
    static let energyInfo = ["„Automatisch“ nimmt deinen Verbrauch der letzten 14 Tage. Fehlt er, rechnet Lichtstand mit Geschlecht, Größe, Gewicht und Alter.",
                             "Liegt dein Gewichtsziel mehr als 1 kg unter deinem Gewicht, sind es 300 kcal weniger, aber nie unter 1.400. Liegt es mehr als 1 kg darüber, sind es 250 kcal mehr.",
                             "Ein eigenes Ziel zwischen 1.200 und 6.000 kcal bleibt immer so, wie du es einstellst."]

    /// Das erste eigene Ziel beginnt beim automatischen, auf 50 kcal gerundet.
    private func setAutomatic(_ isOn: Bool, start: Double) {
        if !isOn, ownGoal == nil { own = min(max((start / 50).rounded() * 50, GoalRange.energy.limits.lowerBound), GoalRange.energy.limits.upperBound) }
        automatic = isOn
    }

    private func save() {
        let kcal = draft.kcalGoal, perKg = perKg
        model.update(\.profile) { $0.kcalGoal = kcal; $0.proteinPerKg = perKg }
        done()
    }
}
