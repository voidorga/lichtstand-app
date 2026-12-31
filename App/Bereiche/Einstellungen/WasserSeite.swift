import LichtstandKit
import LichtstandUI
import SwiftUI

/// Wasserziel am Tag und die eigenen Getränke. Jeder Teil der Seite ist ein eigener Abschnitt mit eigenem Entwurf, „Sichern“ schreibt alle zusammen.
struct WasserSeite: View {
    /// Meldet der Seite darunter, dass gesichert ist.
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    /// `nil`: noch nicht verstellt, dann gilt das gesicherte Ziel.
    @State private var chosen: Double?
    @State private var drinks = GetraenkeEntwurf()

    private var saved: Double { model.data.profile.waterGoalMl }
    private var goal: Double { chosen ?? saved }
    private var hasNewGoal: Bool { goal != saved }
    private var hasNewDrinks: Bool { drinks.isChanged(from: model.data.standardDrinks[.water]) }
    private var unsaved: String {
        !hasNewDrinks ? "Dein neues Ziel ist noch nicht gesichert." : hasNewGoal ? "Dein neues Ziel und deine Getränke sind noch nicht gesichert." : GetraenkeEntwurf.unsaved
    }

    var body: some View {
        ZielSeite(title: "Wasser", isChanged: hasNewGoal || hasNewDrinks, isEditing: drinks.isEditing, unsaved: unsaved, save: save) {
            goalSection
            GetraenkeAbschnitt(drink: .water, draft: $drinks)
        }
        .getraenkeBlaetter(.water, $drinks)
    }

    private var goalSection: some View {
        Section {
            VStack(spacing: Theme.Space.s) {
                ZielStufen(name: "Wasser", range: .water, value: Binding(get: { goal }, set: { chosen = $0 })) { ZielZahl(value: ZielText.liters(goal), unit: "l") }
                if !GoalRange.water.allows(goal) { ZielSatz("Dein bisheriges Ziel liegt außerhalb von 1 bis 6 l. Es bleibt, bis du es änderst.") }
            }
            .zielKarte()
        } header: {
            FormTitel("Ziel am Tag", topic: "Wasser", info: ["Vorgabe sind 2,5 l am Tag. Du kannst 1 bis 6 l einstellen.", "Gezählt wird, was du als Wasser einträgst."])
        }
    }

    private func save() {
        let goal = goal
        if hasNewGoal { model.update(\.profile) { $0.waterGoalMl = goal } }
        if let list = drinks.list { model.update(\.standardDrinks, recompute: false) { $0[.water] = list } }
        done()
    }
}
