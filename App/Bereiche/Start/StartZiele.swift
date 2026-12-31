import LichtstandKit
import LichtstandUI
import SwiftUI

/// Tagesziele in der Einrichtung: gleich ausgerechnet, mit Gewicht und Zielgewicht zum Anpassen.
struct StartZiele: View {
    @Binding var profile: UserProfile
    /// In der Einrichtung eingegeben, falls Apple Health keins kennt.
    @Binding var typedWeight: Double?
    let records: [DayKey: DayRecord], isLoading: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var measured: Double? { GoalSuggestion(profile: profile, records: records).weight }
    private var goal: Nutrients { GoalSuggestion(profile: profile, records: records, typedWeight: measured == nil ? typedWeight : nil).goal }

    var body: some View {
        VStack(spacing: 10) { calories; macros }
            .skeleton(isLoading) { SkeletonCard(lines: 1, chartHeight: 60) }
        VStack(spacing: 0) {
            // Erst nach dem Laden, sonst verschwände das Feld unter den Fingern.
            if !isLoading, measured == nil {
                ZahlFeld(title: "Gewicht", unit: "kg", range: 20...350, value: $typedWeight)
                Divider().overlay(Theme.line)
            }
            ZahlFeld(title: "Zielgewicht", unit: "kg", range: GoalRange.weight.limits, value: $profile.weightGoalKg)
        }
        .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.xs)
        .glassCard(padding: 0)
    }

    private var calories: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Color.clear.frame(height: 1).tapSquare().accessibilityHidden(true)
                Text.ganz("Kalorien am Tag").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity)
                InfoButton("Deine Ziele", "Kennt Apple Health deinen Verbrauch, zählt der Durchschnitt der letzten 14 Tage. Sonst rechnet Lichtstand mit Gewicht, Größe, Alter und Geschlecht.",
                           "Willst du abnehmen, sind es 300 kcal weniger, aber nie unter 1.400. Willst du zunehmen, sind es 250 mehr.", "Alles lässt sich später unter Ernährung ändern.")
            }
            Text.ganz(Format.number(goal.kcal)).scaledFigure(48, relativeTo: .largeTitle).foregroundStyle(Theme.text).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
            Text.ganz("kcal").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
        }
        .frame(maxWidth: .infinity).glassCard()
    }

    private var macros: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            tile("Protein", goal.protein, Theme.protein)
            tile("Kohlenhydrate", goal.carbs, Theme.carbs)
            tile("Fett", goal.fat, Theme.fat)
        }
    }

    private func tile(_ name: String, _ grams: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz("\(Format.number(grams)) g").scaledFigure(22).foregroundStyle(Theme.text).contentTransition(.numericText())
            Text.ganz(name).font(.footnote.weight(.semibold)).foregroundStyle(color)
        }
        .lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
    }
}
