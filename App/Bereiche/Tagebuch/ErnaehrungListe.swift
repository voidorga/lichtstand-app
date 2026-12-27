import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was an einem Tag gegessen wurde, der Uhrzeit nach, mit den Punkten für den Essen-Score.
struct ErnaehrungListe: View {
    @Environment(AppModel.self) private var model
    let entries: [MealEntry]
    /// Leer, solange es keinen Score gibt.
    let points: [UUID: Int]
    let edit: (MealEntry) -> Void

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
                    if let value = points[meal.id] { ErnaehrungPunkte(value: value) }
                }
                .padding(.leading, Theme.Space.xs)
                .tapArea(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Eintrag ändern")
        } actions: {
            Button("Ändern", systemImage: "pencil") { edit(meal) }
            Button("Löschen", systemImage: "trash", role: .destructive) { model.deleteMeal(meal) }
        }
    }

    private func note(_ meal: MealEntry) -> String {
        "\(Format.clock(meal.date)) · \(TagebuchZahl.text(meal.grams)) g · \(Format.number(meal.nutrients.kcal)) kcal\(meal.isEstimated ? ", geschätzt" : "")"
    }
}

/// „+14“ oder „−3“. Orange statt Rot: Ein Lebensmittel ist kein Fehler.
struct ErnaehrungPunkte: View {
    let value: Int

    var body: some View {
        Text.ganz(value > 0 ? "+\(value)" : value < 0 ? "−\(-value)" : "±0", spoken: "\(value) Punkte für den Essen-Score")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(value > 0 ? Theme.good : value < 0 ? Theme.attention : Theme.textSoft)
            .fixedSize()
    }
}
