import LichtstandKit
import LichtstandUI
import SwiftUI

// Die goldene Seite: Fortschritt, vier Rechenschritte, Ergebnis und Aufteilung. Alle Zahlen kommen aus `GoalSteps` und dem Ziel.

private let working = "Dein Ziel wird berechnet", finished = "Dein Ziel ist fertig"

/// Anordnung wie im Entwurf, alles an festen Plätzen.
struct RechenwegTafel: View {
    let run: Berechnung, steps: GoalSteps, goal: Nutrients, isCalm: Bool, board: Board
    @State private var isShown = false

    /// Die Karte „Ziele“ übernimmt die Zahl, ohne Bewegung blendet sie hier nur aus.
    private var showsNumber: Bool { run.hasResult && !run.isHandedOver && !(isCalm && run.phase == .done) }

    var body: some View {
        ZStack {
            ZStack {
                VStack(spacing: 0) {
                    // Bleibt beim Übergang zu den Zielen stehen.
                    Text.ganz(run.hasResult ? finished : working).font(.system(.title, weight: .bold)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, Theme.Space.xl).padding(.top, board.top + 50 * board.tall)
                    Spacer(minLength: 0)
                }
                Fortschrittsring(run: run).position(board.ring).opacity(run.hasResult ? 0 : 1)
                VStack(spacing: 0) {
                    Color.clear.frame(height: board.ring.y + 88 + 60 * board.tall).accessibilityHidden(true)
                    Schrittkarte(run: run, steps: steps, isCalm: isCalm).padding(.horizontal, Theme.Space.xl)
                    Spacer(minLength: 0)
                }
                .opacity(run.hasResult ? 0 : 1)
                Text.ganz("kcal am Tag").font(.body.weight(.semibold)).position(x: board.ring.x, y: board.ring.y + 54).opacity(run.hasResult ? 1 : 0)
            }
            .animation(.easeInOut(duration: 0.3), value: run.hasResult)
            .opacity(isShown && run.phase == .showing ? 1 : 0).animation(.easeInOut(duration: run.phase == .showing ? 0.4 : 0.2), value: isShown && run.phase == .showing)
            Text.ganz(Format.number(goal.kcal)).scaledFigure(46, relativeTo: .largeTitle).lineLimit(1).minimumScaleFactor(0.5).scaleEffect(1.5).position(board.ring)
                .opacity(showsNumber ? 1 : 0).animation(run.isHandedOver ? nil : .easeInOut(duration: 0.4), value: showsNumber)
            ForEach(Array(Makro.all(goal).enumerated()), id: \.offset) { index, part in
                let isDone = run.phase == .done, side = Double(index - 1)
                Makroscheibe(part: part, delay: isCalm ? 0 : 0.08 + 0.08 * Double(index), isFilled: run.isSplit, isCalm: isCalm)
                    .scaleEffect(isDone && !isCalm ? 0.8 : 1)
                    .offset(y: run.isSplit || isCalm ? 0 : 14)
                    .position(x: board.ring.x + side * (isDone && !isCalm ? 122 : 118) * board.size.width / 402, y: board.ring.y + (isDone && !isCalm ? 130 : 150))
                    .animation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.4), value: isDone)
                    .opacity(run.isSplit && !isDone ? 1 : 0)
                    .animation(isDone ? .easeInOut(duration: 0.25) : .timingCurve(0.215, 0.61, 0.355, 1, duration: 0.5).delay(isCalm ? 0 : 0.08 * Double(index)), value: run.isSplit && !isDone)
            }
        }
        .foregroundStyle(Theme.sunInk).allowsHitTesting(false).accessibilityHidden(run.phase != .showing)
        .onAppear { isShown = true }
    }
}

/// Dasselbe untereinander, für große Schrift.
struct RechenwegListe: View {
    let run: Berechnung, steps: GoalSteps, goal: Nutrients, isCalm: Bool

    var body: some View {
        ScrollViewReader { reader in
            list
                // Der Schritt, der gerade fertig ist, rückt mit seinem Wert ganz ins Bild, darunter rechnet schon der nächste. Am Ende steht das Ergebnis da.
                .onChange(of: run.ticks) { _, ticks in scroll(reader, to: max(ticks, 1) - 1, UnitPoint(x: 0.5, y: 0.1)) }
                .onChange(of: run.hasResult) { _, hasResult in if hasResult { scroll(reader, to: Self.top, .top) } }
        }
        .foregroundStyle(Theme.sunInk)
    }

    private static let top = -1

    private func scroll(_ reader: ScrollViewProxy, to place: Int, _ anchor: UnitPoint) {
        withAnimation(isCalm ? nil : .easeInOut(duration: 0.4)) { reader.scrollTo(place, anchor: anchor) }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: Theme.Space.l) {
                Text.ganz(run.hasResult ? finished : working).font(.system(.title, weight: .bold)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                if run.hasResult {
                    Text.ganz("\(Format.number(goal.kcal)) kcal am Tag").font(.title.weight(.bold)).multilineTextAlignment(.center)
                } else { Fortschrittsring(run: run) }
                Schrittkarte(run: run, steps: steps, isCalm: isCalm)
            }
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.xl).id(Self.top)
        }
        .unterLeisteAusblenden()
    }
}

private struct Fortschrittsring: View {
    let run: Berechnung

    var body: some View {
        TimelineView(.animation(paused: run.hasResult || run.phase != .showing)) { time in
            let percent = run.hasResult ? 100 : GoalShow.percent(at: time.date.timeIntervalSince(run.showingSince), done: run.ticks)
            ZStack {
                Circle().stroke(Theme.sunInk.opacity(0.13), lineWidth: 10)
                Circle().trim(from: 0, to: percent / 100).stroke(Theme.sunInk, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90)).opacity(percent > 0.4 ? 1 : 0)
                // Innen sind 142 Punkt frei. So bleibt auch bei „100 %“ und in größerer Schrift links und rechts Luft.
                Text(verbatim: "\(Int(percent))\u{00A0}%").scaledFigure(42, relativeTo: .largeTitle).fontWeight(.bold).lineLimit(1).minimumScaleFactor(0.4).frame(maxWidth: 112)
            }
            .frame(width: 152, height: 152).padding(12)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("Fortschritt").accessibilityAddTraits(.updatesFrequently)
        .accessibilityValue("\(run.ticks) von 4 Schritten")
    }
}

private struct Schrittkarte: View {
    let run: Berechnung, steps: GoalSteps, isCalm: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: typeSize.isAccessibilitySize ? Theme.Space.m : 0) { ForEach(steps.steps) { step in row(step).id(step.id) } }
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
            .background(Theme.sunCard.opacity(0.55), in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func row(_ step: GoalSteps.Step) -> some View {
        let isDone = run.ticks > step.id, isNow = run.ticks == step.id
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Space.s))
        return ZeichenReihe(alignment: .center) {
            Schrittzeichen(isDone: isDone, isNow: isNow && run.phase == .showing, isCalm: isCalm).frame(width: 22, height: 22)
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                layout {
                    Text.ganz(step.name).frame(maxWidth: .infinity, alignment: .leading)
                    if let value = step.value { Text.ganz(value).monospacedDigit().lineLimit(1).fixedSize().opacity(isDone ? 1 : 0) }
                }
                .font(.subheadline.weight(.semibold))
                if let detail = step.detail { Text.ganz(detail).font(.footnote.weight(.medium)).foregroundStyle(Theme.sunInkSoft) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: step.detail == nil ? 44 : 56, alignment: .leading)
        .opacity(isDone || isNow ? 1 : 0.45).animation(.easeInOut(duration: 0.3), value: run.ticks)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([step.name, isDone ? step.value : nil, step.detail].compactMap { $0 }.joined(separator: ", ")).accessibilityValue(isDone ? "fertig" : isNow ? "rechnet" : "wartet")
    }
}

/// Wartet, rechnet oder ist fertig.
private struct Schrittzeichen: View {
    let isDone: Bool, isNow: Bool, isCalm: Bool

    var body: some View {
        ZStack {
            Circle().inset(by: 2).stroke(Theme.sunInk, lineWidth: 2).opacity(isDone || isNow ? 0 : 1)
            ZStack {
                Circle().inset(by: 2).stroke(Theme.sunInk.opacity(0.2), lineWidth: 2.5)
                TimelineView(.animation(paused: !isNow || isCalm)) { time in
                    Circle().inset(by: 2).trim(from: 0, to: 0.3).stroke(Theme.sunInk, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(isCalm ? -90 : time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.3) / 1.3 * 360))
                }
            }
            .opacity(isNow ? 1 : 0)
            ZStack {
                Circle().fill(Theme.sunInk)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.sun[0].color)
            }
            .opacity(isDone ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// Einer der drei Nährstoffe mit seinem Anteil an den Kalorien.
struct Makro {
    let name: String, grams: Double, share: Double, color: Color

    static func all(_ goal: Nutrients) -> [Makro] {
        let kcal = max(goal.kcal, 1)
        return [Makro(name: "Protein", grams: goal.protein, share: goal.protein * 4 / kcal, color: Theme.protein),
                Makro(name: "Kohlenhydrate", grams: goal.carbs, share: goal.carbs * 4 / kcal, color: Theme.carbs),
                Makro(name: "Fett", grams: goal.fat, share: goal.fat * 9 / kcal, color: Theme.fat)]
    }
}

private struct Makroscheibe: View {
    let part: Makro, delay: Double, isFilled: Bool, isCalm: Bool

    var body: some View {
        ZStack {
            Circle().fill(Theme.sunInk)
            Makrostand(value: isFilled ? 1 : 0, part: part).animation(isCalm ? nil : .timingCurve(0.215, 0.61, 0.355, 1, duration: 0.9).delay(delay), value: isFilled)
        }
        .frame(width: 96, height: 96)
        .overlay(alignment: .bottom) {
            Text.ganz(part.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 114).offset(y: 28)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(part.name).accessibilityValue("\(Format.number(part.grams)) Gramm")
    }
}

/// Bogen und Zahl laufen zusammen hoch.
private struct Makrostand: View, Animatable {
    var value: Double
    let part: Makro
    nonisolated var animatableData: Double { get { value } set { value = newValue } }

    var body: some View {
        ZStack {
            Circle().inset(by: 8.5).stroke(Theme.sun[0].color.opacity(0.16), lineWidth: 7).padding(3.5)
            Circle().inset(by: 8.5).trim(from: 0, to: min(max(part.share * value, 0), 1)).stroke(part.color, lineWidth: 7).rotationEffect(.degrees(-90)).padding(3.5)
            Text(verbatim: "\(Format.number((part.grams * value).rounded()))\u{00A0}g").font(.figure(18)).foregroundStyle(Theme.sunText).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 58)
        }
    }
}
