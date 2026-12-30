import LichtstandKit
import LichtstandUI
import SwiftUI

/// Tagesziele, gerechnet nur aus den bestätigten Antworten. Apple Health kommt erst danach.
struct StartZiele: View {
    @Binding var answers: StartAnswers
    @Environment(\.dynamicTypeSize) private var typeSize

    private var goal: Nutrients { answers.suggestion().goal }

    var body: some View {
        StartSeite(title: "Deine Ziele", text: answers.isGuideline ? "Ein allgemeiner Richtwert, denn es fehlen Angaben." : "Aus deinen Angaben berechnet.") {
            VStack(spacing: 10) {
                calories
                macros
                StartFeld { ZahlFeld(title: "Zielgewicht", unit: "kg", range: 20...350, value: $answers.weightGoalKg, box: $0) }
                Text.ganz("Mit „Weiter“ gelten diese Kalorien, bis du sie unter Ernährung änderst. Überspringst du, rechnet Lichtstand jeden Tag neu.")
                    .font(.footnote).foregroundStyle(Theme.text.opacity(0.78)).multilineTextAlignment(.center).padding(.top, Theme.Space.xs)
            }
        }
    }

    private var calories: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Color.clear.frame(height: 1).tapSquare().accessibilityHidden(true)
                Text.ganz("Kalorien am Tag").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                InfoButton("Deine Ziele", "Lichtstand rechnet mit Gewicht, Größe, Alter und Geschlecht. Fehlt etwas davon, steht hier ein Richtwert.",
                           "Willst du abnehmen, sind es 300 kcal weniger, aber nie unter 1.400. Willst du zunehmen, sind es 250 mehr.",
                           "Protein richtet sich nach deinem Gewicht. Ohne Gewicht passt es sich an, sobald eines da ist.")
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
