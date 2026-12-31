import LichtstandKit
import LichtstandUI
import SwiftUI

/// Tagesziele aus den bestätigten Antworten und Apple Health.
struct StartZiele: View {
    @Binding var answers: StartAnswers
    @Binding var isWrong: Bool
    /// Tagesziel und Herkunft, mit dem Entwurf auf dieser Seite gerechnet.
    let suggestion: GoalSuggestion
    let hasHealth: Bool
    /// Die Zahl kommt als Ziel eines üblichen Tages aus dem Berechnen an. Erst wenn sie steht, zählt mit „Jeden Tag anpassen“ das von heute.
    let showsToday: Bool
    /// Kommt die Seite aus dem Berechnen, wandert die große Zahl von dort in die Karte und der Rest steigt nacheinander auf.
    let run: Berechnung?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// So schmal darf „Kohlenhydrate“ werden, gut vier Fünftel der vollen Breite. Darunter stünde es viel kleiner da als „Protein“ und „Fett“.
    @ScaledMetric(relativeTo: .footnote) private var leastName: CGFloat = 72
    /// Weg der Zahl vom goldenen Bild bis hierher. `nil`: Er ist noch nicht bekannt.
    @State private var way: CGSize?
    @State private var isSettled = false

    private var goal: Nutrients { showsToday ? suggestion.goal : suggestion.plan.goal }
    private var isIn: Bool { run == nil || isSettled }

    var body: some View {
        StartSeite(title: "Deine Ziele", text: suggestion.origin) {
            VStack(spacing: 10) {
                calories
                macros
                StartFeld { ZahlFeld(title: "Zielgewicht", unit: "kg", range: 20...350, value: $answers.weightGoalKg, isWrong: $isWrong, box: $0) }.auftritt(0.45, isIn: isIn)
                StartSchalter(symbol: "flame.fill", color: Theme.carbs, title: "Jeden Tag anpassen", text: suggestion.daily.note(hasHealth: hasHealth),
                              isOn: suggestion.canAdjustDaily ? $answers.adjustsDaily : .constant(false)).disabled(!suggestion.canAdjustDaily).auftritt(0.55, isIn: isIn)
            }
        }
        .environment(\.startHeading, isIn)
    }

    private var info: [String] {
        let loss = "Willst du abnehmen, sind es 300 kcal weniger, aber nie unter 1.400. Willst du zunehmen, sind es 250 mehr."
        guard hasHealth else {
            return ["Lichtstand rechnet mit Gewicht, Größe, Alter, Geschlecht und Aktivität.", loss, "Protein richtet sich nach deinem Gewicht. Ohne Gewicht passt es sich an, sobald eines da ist."]
        }
        return ["Lichtstand rechnet mit Gewicht, Größe, Alter, Geschlecht und Aktivität. Kennt Apple Health mindestens 3 Tage, zählt dein gemessener Verbrauch.", loss] + GoalSuggestion.dailyInfo
    }

    private var calories: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                Color.clear.frame(height: 1).tapSquare().accessibilityHidden(true)
                Text.ganz(showsToday && suggestion.canAdjustDaily && answers.adjustsDaily ? "Kalorien heute" : "Kalorien am Tag").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                InfoButton("Deine Ziele", paragraphs: info)
            }
            .auftritt(0.15, isIn: isIn)
            number
            Text.ganz("kcal").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).auftritt(0.15, isIn: isIn)
        }
        .frame(maxWidth: .infinity).padding(Theme.Space.l)
        // Die Karte hinter der Zahl steigt für sich auf, die Zahl kommt aus der Mitte.
        .background { Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity).glassCard(padding: 0, radius: 22).auftritt(0.1, isIn: isIn) }
    }

    private var number: some View {
        Text.ganz(Format.number(goal.kcal)).scaledFigure(46, relativeTo: .largeTitle).contentTransition(.numericText()).animation(.smooth(duration: 0.5), value: goal.kcal).lineLimit(1).minimumScaleFactor(0.5)
            .foregroundStyle(isIn ? Theme.text : Theme.sunInk).animation(.easeInOut(duration: 0.4).delay(0.15), value: isIn)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in arrive(frame) }
            .scaleEffect(isIn ? 1 : 1.5).offset(isIn ? .zero : way ?? .zero).animation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6), value: isIn)
            .opacity(run == nil || way != nil ? 1 : 0)
    }

    /// Sobald feststeht, wo die Zahl hingehört, übernimmt die Karte sie von der goldenen Seite.
    private func arrive(_ frame: CGRect) {
        guard let run, way == nil, let from = run.numberPlace else { return }
        way = CGSize(width: from.x - frame.midX, height: from.y - frame.midY)
        run.isHandedOver = true
        // Erst zeichnen, wo sie herkommt, dann losschicken.
        Task { try? await Task.sleep(for: .milliseconds(30)); isSettled = true }
    }

    /// Nebeneinander, solange „Kohlenhydrate“ lesbar in seine Kachel passt, sonst untereinander.
    private var macros: some View {
        let parts = Array(Makro.all(goal).enumerated())
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { ForEach(parts, id: \.offset) { index, part in tile(part).auftritt(0.2 + 0.06 * Double(index), isIn: isIn) } }.fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) { ForEach(parts, id: \.offset) { index, part in row(part).auftritt(0.2 + 0.06 * Double(index), isIn: isIn) } }.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ part: Makro) -> some View {
        VStack(alignment: .leading, spacing: 2) { grams(part); name(part) }
            .frame(minWidth: leastName, idealWidth: leastName, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func row(_ part: Makro) -> some View {
        if typeSize.isAccessibilitySize { tile(part) } else {
            HStack(spacing: Theme.Space.m) { name(part); Spacer(minLength: 0); grams(part) }.glassCard(padding: 14, radius: 22).accessibilityElement(children: .combine)
        }
    }

    private func grams(_ part: Makro) -> some View {
        Text.ganz("\(Format.number(part.grams)) g").scaledFigure(22).foregroundStyle(Theme.text).contentTransition(.numericText()).animation(.smooth(duration: 0.5), value: part.grams)
            .lineLimit(1).minimumScaleFactor(0.6)
    }

    private func name(_ part: Makro) -> some View {
        Text.ganz(part.name).font(.footnote.weight(.semibold)).foregroundStyle(part.color).lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// Elemente der Seite „Ziele“ steigen nach dem Berechnen nacheinander auf.
private struct Auftritt: ViewModifier {
    let delay: Double, isIn: Bool
    func body(content: Content) -> some View {
        content.opacity(isIn ? 1 : 0).animation(.easeInOut(duration: 0.45).delay(delay), value: isIn)
            .offset(y: isIn ? 0 : 22).animation(.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.6).delay(delay), value: isIn)
    }
}

extension View {
    func auftritt(_ delay: Double, isIn: Bool) -> some View { modifier(Auftritt(delay: delay, isIn: isIn)) }
}

private struct StartHeadingKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    /// Überschrift einer `StartSeite` ist da. Aus, solange sie noch auf ihren Auftritt wartet.
    var startHeading: Bool { get { self[StartHeadingKey.self] } set { self[StartHeadingKey.self] = newValue } }
}
