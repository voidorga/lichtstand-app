import LichtstandKit
import LichtstandUI
import SwiftUI

/// Antworten während des Ausfüllens. Mengen bleiben stehen, wenn jemand zwischen den Karten wechselt.
struct AntwortEntwurf {
    enum Habit: CaseIterable { case never, former, current }
    var smokes: Habit?, drinks: Habit?
    var cigarettes = 10, glasses = 3, stopped = DayKey.today.year - 5

    init(_ saved: Lifestyle? = nil) {
        switch saved?.smoking {
        case .never?: smokes = .never
        case .former(let year, let perDay)?: smokes = .former; stopped = year; cigarettes = Int(perDay)
        case .current(let perDay)?: smokes = .current; cigarettes = Int(perDay)
        case nil: break
        }
        switch saved?.drinking {
        case .never?: drinks = .never
        case .former?: drinks = .former
        case .current(let perWeek)?: drinks = .current; glasses = Int(perWeek)
        case nil: break
        }
    }

    var answers: Lifestyle {
        let smoking: Lifestyle.Smoking? = switch smokes {
        case .never?: .never
        case .former?: .former(stopped: stopped, perDay: Double(cigarettes))
        case .current?: .current(perDay: Double(cigarettes))
        case nil: nil
        }
        let drinking: Lifestyle.Drinking? = switch drinks {
        case .never?: .never
        case .former?: .former
        case .current?: .current(perWeek: Double(glasses))
        case nil: nil
        }
        return Lifestyle(smoking: smoking, drinking: drinking, isDone: true)
    }
}

/// Aufbau jeder Seite der Einrichtung: Überschrift, ein Satz, Inhalt.
struct FrageSeite<Content: View>: View {
    let title: String, text: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.l) {
                VStack(spacing: Theme.Space.s) {
                    Text.ganz(title).font(.title2.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz(text).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.center).padding(.horizontal, Theme.Space.l)
                content.padding(.horizontal, Theme.Space.l)
            }
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, Theme.Space.l).padding(.bottom, Theme.Space.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Sagt beim Ändern, warum eine neue Menge nichts bewirkt.
private struct JournalVorrang: View {
    var body: some View {
        Text.ganz("Für heute zählt dein Journal, denn dort trägst du es regelmäßig ein.")
            .font(.subheadline).foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, alignment: .leading).glassCard()
    }
}

struct FrageRauchen: View {
    @Binding var draft: AntwortEntwurf
    let hasJournal: Bool

    var body: some View {
        FrageSeite(title: "Rauchst du oder hast du geraucht?", text: "Nach dem Aufhören sinkt das Risiko Jahr für Jahr.") {
            AntwortKarten(options: [(.never, "Nie", "nosign"), (.former, "Früher", "clock.arrow.circlepath"), (.current, "Ja", "smoke.fill")], selection: $draft.smokes)
            if draft.smokes == .former {
                MengenKreise(title: "Aufgehört im Jahr", unit: "aufgehört", range: 1960...DayKey.today.year, value: $draft.stopped)
            }
            if let habit = draft.smokes, habit != .never {
                MengenKreise(title: habit == .former ? "Zigaretten am Tag damals" : "Zigaretten am Tag", unit: "am Tag", range: 1...60, value: $draft.cigarettes)
            }
            if hasJournal { JournalVorrang() }
        }
    }
}

struct FrageAlkohol: View {
    @Binding var draft: AntwortEntwurf
    let hasJournal: Bool

    var body: some View {
        FrageSeite(title: "Trinkst du Alkohol oder hast du welchen getrunken?", text: "Eine grobe Schätzung reicht.") {
            AntwortKarten(options: [(.never, "Nie", "nosign"), (.former, "Früher", "clock.arrow.circlepath"), (.current, "Ja", "wineglass.fill")], selection: $draft.drinks)
            if draft.drinks == .former {
                Text.ganz("Früherer Alkohol ändert dein Alter nicht. Studien können nicht sicher sagen, wie viel davon bleibt.")
                    .font(.subheadline).foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, alignment: .leading).glassCard()
            }
            if draft.drinks == .current { MengenKreise(title: "Gläser je Woche", unit: "je Woche", range: 1...50, value: $draft.glasses) }
            if hasJournal { JournalVorrang() }
        }
    }
}

/// Große Karten zur Auswahl, die gewählte mit Rand und Haken.
private struct AntwortKarten: View {
    let options: [(habit: AntwortEntwurf.Habit, name: String, symbol: String)]
    @Binding var selection: AntwortEntwurf.Habit?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        layout { ForEach(options, id: \.habit) { option in card(option.name, option.symbol, isOn: selection == option.habit) { selection = option.habit } } }
            .haptic(.select, trigger: selection)
    }

    private func card(_ name: String, _ symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
        return Button { withAnimation(.smooth(duration: 0.25)) { action() } } label: {
            VStack(spacing: Theme.Space.m) {
                Image(systemName: symbol).font(.system(size: 26, weight: .medium)).foregroundStyle(isOn ? Theme.accent : Theme.textSoft).frame(height: 32).accessibilityHidden(true)
                Text.ganz(name).font(.headline).foregroundStyle(Theme.text)
            }
            .frame(maxWidth: .infinity, minHeight: 124).background(Theme.card, in: shape)
            .overlay { shape.strokeBorder(isOn ? Theme.accent : Theme.line, lineWidth: isOn ? 2 : 1) }
            .overlay(alignment: .topTrailing) {
                if isOn { Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(Theme.accent).padding(10).accessibilityHidden(true) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.card(nil)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Hält immer mit einem Kreis genau in der Mitte.
private struct KreisRaster: ScrollTargetBehavior {
    let step: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / step).rounded() * step
    }
}

/// Waagerecht streichbare Kreise mit einer Zahl. Der mittlere gilt.
private struct MengenKreise: View {
    let title: String, unit: String, range: ClosedRange<Int>
    @Binding var value: Int
    @ScaledMetric(relativeTo: .title) private var scaled = 124.0
    @State private var position = ScrollPosition()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nur Streichen wählt eine Zahl, Berühren nicht. Beim Aufbau und bei neuer Schriftgröße richtet sich die Leiste nach der Zahl.
    @State private var isByHand = false
    private var size: CGFloat { min(scaled, 230) }
    private var step: CGFloat { size + Theme.Space.m }
    private var index: Int { min(max(value, range.lowerBound), range.upperBound) - range.lowerBound }
    /// Der Inhalt ist genau `(Anzahl − 1) · step` breiter als die Leiste. Dieser Anteil stellt deshalb den gewählten Kreis in die Mitte.
    private var start: UnitPoint { UnitPoint(x: Double(index) / Double(max(range.count - 1, 1)), y: 0.5) }

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
            GeometryReader { geo in
                // Gerechnet wird mit der Strecke statt mit `scrollPosition(id:)`: Das übernimmt keinen Startwert und stellte eine andere Zahl in die Mitte.
                ScrollView(.horizontal) {
                    HStack(spacing: Theme.Space.m) { ForEach(Array(range), id: \.self) { circle($0) } }
                        .padding(.horizontal, max(0, (geo.size.width - size) / 2))
                }
                .scrollTargetBehavior(KreisRaster(step: step)).scrollIndicators(.hidden)
                .defaultScrollAnchor(start, for: .initialOffset).scrollPosition($position)
                .onScrollPhaseChange { _, phase, context in
                    if phase == .interacting { isByHand = true }
                    guard phase == .idle, isByHand else { return }
                    isByHand = false
                    // Ein abgebrochenes Streichen kann zwischen zwei Kreisen enden.
                    let x = context.geometry.contentOffset.x, middle = CGFloat(choose(at: x)) * step
                    if abs(x - middle) > 0.5 { withAnimation(reduceMotion ? nil : .smooth) { position.scrollTo(x: middle) } }
                }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in if isByHand { choose(at: x) } }
                .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.width } action: { _, _ in position.scrollTo(x: CGFloat(index) * step) }
            }
            .frame(height: size)
            Image(systemName: "arrowtriangle.up.fill").font(.system(size: 11)).foregroundStyle(Theme.accent).accessibilityHidden(true)
        }
        .padding(.horizontal, -Theme.Space.l)
        .haptic(.select, trigger: value)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(String(value))
        .accessibilityAdjustableAction { way in
            switch way { case .increment: value = min(value + 1, range.upperBound); case .decrement: value = max(value - 1, range.lowerBound); @unknown default: break }
            position.scrollTo(x: CGFloat(index) * step)
        }
    }

    /// Wählt den Kreis, der der Mitte am nächsten ist, und nennt seinen Platz.
    @discardableResult private func choose(at x: CGFloat) -> Int {
        let place = min(max(Int((x / step).rounded()), 0), range.count - 1)
        if range.lowerBound + place != value { value = range.lowerBound + place }
        return place
    }

    private func circle(_ number: Int) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(number)").scaledFigure(38, relativeTo: .title).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Theme.text)
            Text.ganz(unit).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
        }
        .padding(Theme.Space.s).frame(width: size, height: size).background(Theme.cardStrong, in: .circle)
        .overlay { Circle().strokeBorder(number == value ? Theme.accent.opacity(0.7) : Theme.line, lineWidth: 1.5) }
        .scrollTransition { content, phase in content.opacity(phase.isIdentity ? 1 : 0.45).scaleEffect(phase.isIdentity ? 1 : 0.88) }
    }
}
