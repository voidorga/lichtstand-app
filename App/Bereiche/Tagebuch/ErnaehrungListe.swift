import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was an einem Tag gegessen wurde, der Uhrzeit nach, mit den Punkten für den Essen-Score.
struct ErnaehrungListe: View {
    let entries: [MealEntry]
    /// Gibt es schon, bevor der Tag einen Score hat.
    let scores: [UUID: FoodEntryScore]
    let edit: (MealEntry) -> Void
    let delete: (MealEntry) -> Void

    var body: some View {
        if entries.isEmpty {
            Text.ganz("Noch nichts eingetragen").font(.subheadline).foregroundStyle(Theme.textSoft)
                .frame(maxWidth: .infinity, alignment: .leading).glassCard()
        } else {
            VStack(spacing: Theme.Space.s) {
                ForEach(entries) { meal in
                    if meal.id != entries.first?.id { Divider().overlay(Theme.line) }
                    row(meal)
                }
            }
            .glassCard(padding: Theme.Space.m)
        }
    }

    private func row(_ meal: MealEntry) -> some View {
        AktionsReihe(name: meal.food.name) {
            Button {
                edit(meal)
            } label: {
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(meal.food.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text.ganz(note(meal)).font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let score = scores[meal.id] { ErnaehrungPunkte(value: score.points, sign: score.sign) }
                }
                .padding(.leading, Theme.Space.xs)
                .tapArea(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.tap)
            .accessibilityHint("Eintrag ändern")
        } actions: {
            Button("Ändern", systemImage: "pencil") { Haptic.tap.play(); edit(meal) }
            Button("Löschen", systemImage: "trash", role: .destructive) { Haptic.tap.play(); delete(meal) }
        }
    }

    private func note(_ meal: MealEntry) -> String {
        "\(Format.clock(meal.date)) · \(TagebuchZahl.text(meal.grams)) g · \(Format.number(meal.nutrients.kcal)) kcal\(meal.isEstimated ? ", geschätzt" : "")"
    }
}

/// „+14“, „−3“ oder bei 0 die Richtung: „+0“, „−0“, sonst „0“. Orange statt Rot: Ein Lebensmittel ist kein Fehler.
struct ErnaehrungPunkte: View {
    let value: Int, sign: FoodSign
    /// Die Veränderung des Scores statt der Punkte eines Eintrags.
    var isChange = false
    private var spoken: String {
        guard isChange else { return sign.spoken(value) }
        return value == 0 ? "Essen-Score gleich geblieben" : "Essen-Score um \(abs(value)) \(value < 0 ? "gesunken" : "gestiegen")"
    }
    private var color: Color { value > 0 ? Theme.good : value < 0 ? Theme.attention : Theme.textSoft }

    var body: some View {
        Text.ganz(sign.text(value), spoken: spoken)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(color).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 5).background(color.opacity(0.14), in: .capsule)
    }
}
