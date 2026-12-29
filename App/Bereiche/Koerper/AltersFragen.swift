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
            VStack(spacing: Theme.Space.xxl) {
                VStack(spacing: Theme.Space.s) {
                    Text.ganz(title).font(.title2.weight(.semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                    Text.ganz(text).font(.subheadline).foregroundStyle(Theme.textSoft)
                }
                .multilineTextAlignment(.center).padding(.horizontal, Theme.Space.l)
                VStack(spacing: Theme.Space.m) { content }.padding(.horizontal, Theme.Space.l)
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

/// Je Seite genau eine Frage. Jahr und Menge kommen erst danach.
struct FrageRauchen: View {
    @Binding var draft: AntwortEntwurf
    let hasJournal: Bool

    var body: some View {
        FrageSeite(title: "Rauchst du oder hast du geraucht?", text: "Nach dem Aufhören sinkt das Risiko Jahr für Jahr.") {
            AntwortKarten(options: [.init(habit: .never, name: "Nie", text: "Ich habe nie geraucht.", symbol: "leaf.fill"),
                                    .init(habit: .former, name: "Früher", text: "Ich habe aufgehört.", symbol: "clock.arrow.circlepath"),
                                    .init(habit: .current, name: "Ja", text: "Ich rauche zurzeit.", symbol: "flame.fill")], selection: $draft.smokes)
            if hasJournal { JournalVorrang() }
        }
    }
}

struct FrageRauchstopp: View {
    @Binding var draft: AntwortEntwurf

    var body: some View {
        FrageSeite(title: "Wann hast du aufgehört?", text: "Das Jahr reicht.") {
            MengenKreise(title: "Aufgehört im Jahr", unit: "aufgehört", range: 1960...DayKey.today.year, value: $draft.stopped)
        }
    }
}

struct FrageZigaretten: View {
    @Binding var draft: AntwortEntwurf

    var body: some View {
        let isFormer = draft.smokes == .former
        FrageSeite(title: isFormer ? "Wie viel hast du damals geraucht?" : "Wie viel rauchst du?", text: "Zigaretten am Tag, grob geschätzt.") {
            MengenKreise(title: isFormer ? "Zigaretten am Tag damals" : "Zigaretten am Tag", unit: "am Tag", range: 1...60, value: $draft.cigarettes)
        }
    }
}

struct FrageAlkohol: View {
    @Binding var draft: AntwortEntwurf
    let hasJournal: Bool

    var body: some View {
        FrageSeite(title: "Trinkst du Alkohol oder hast du welchen getrunken?", text: "Gemeint ist alles, von Bier bis Schnaps.") {
            AntwortKarten(options: [.init(habit: .never, name: "Nie", text: "Ich trinke keinen Alkohol.", symbol: "drop.fill"),
                                    .init(habit: .former, name: "Früher", text: "Ich trinke keinen mehr.", symbol: "clock.arrow.circlepath"),
                                    .init(habit: .current, name: "Ja", text: "Ich trinke ab und zu oder öfter.", symbol: "wineglass.fill")], selection: $draft.drinks)
            if draft.drinks == .former {
                Text.ganz("Früherer Alkohol ändert dein Alter nicht. Studien können nicht sicher sagen, wie viel davon bleibt.")
                    .font(.subheadline).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s)
                    .transition(.opacity)
            }
            if hasJournal { JournalVorrang() }
        }
    }
}

struct FrageGlaeser: View {
    @Binding var draft: AntwortEntwurf

    var body: some View {
        FrageSeite(title: "Wie viel trinkst du?", text: "Gläser in einer Woche, grob geschätzt.") {
            MengenKreise(title: "Gläser je Woche", unit: "je Woche", range: 1...50, value: $draft.glasses)
        }
    }
}

/// Breite Karten untereinander. Der Rand der gewählten gleitet zur nächsten.
private struct AntwortKarten: View {
    struct Option { let habit: AntwortEntwurf.Habit, name: String, text: String, symbol: String }
    let options: [Option]
    @Binding var selection: AntwortEntwurf.Habit?
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.m) { ForEach(options, id: \.habit) { card($0) } }
            // Ein Rahmen über allen Karten, sonst liefe er auf dem Weg nach oben hinter ihnen durch.
            .overlay {
                if let selection {
                    shape.fill(Theme.accent.opacity(0.1)).strokeBorder(Theme.accent, lineWidth: 2)
                        .matchedGeometryEffect(id: selection, in: space, isSource: false).allowsHitTesting(false).transition(.opacity)
                }
            }
            .haptic(.select, trigger: selection)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous) }

    private func card(_ option: Option) -> some View {
        let isOn = selection == option.habit
        return Button { withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { selection = option.habit } } label: {
            HStack(spacing: Theme.Space.m) {
                ZeichenReihe(alignment: .center, spacing: Theme.Space.l) {
                    Image(systemName: option.symbol).font(.system(size: 21, weight: .medium)).foregroundStyle(isOn ? Theme.onAccent : Theme.textSoft)
                        .frame(width: 50, height: 50).background(isOn ? Theme.accent : Theme.cardStrong, in: .circle).accessibilityHidden(true)
                } content: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(option.name).font(.headline).foregroundStyle(Theme.text)
                        Text.ganz(option.text).font(.subheadline).foregroundStyle(Theme.textSoft)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.system(size: 24, weight: .light)).foregroundStyle(isOn ? Theme.accent : Theme.textFaint)
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace)).accessibilityHidden(true)
            }
            .padding(Theme.Space.l).frame(maxWidth: .infinity, minHeight: 86).background(Theme.card, in: shape).matchedGeometryEffect(id: option.habit, in: space)
            .contentShape(shape)
        }
        .buttonStyle(.card(nil)).accessibilityLabel("\(option.name), \(option.text)").accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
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
    @ScaledMetric(relativeTo: .title) private var scaled = 160.0
    @State private var position = ScrollPosition()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nur Streichen wählt eine Zahl, Berühren nicht. Beim Aufbau und bei neuer Schriftgröße richtet sich die Leiste nach der Zahl.
    @State private var isByHand = false
    private var size: CGFloat { min(scaled, 240) }
    private var step: CGFloat { size + Theme.Space.m }
    private var index: Int { min(max(value, range.lowerBound), range.upperBound) - range.lowerBound }
    /// Der Inhalt ist genau `(Anzahl − 1) · step` breiter als die Leiste. Dieser Anteil stellt deshalb den gewählten Kreis in die Mitte.
    private var start: UnitPoint { UnitPoint(x: Double(index) / Double(max(range.count - 1, 1)), y: 0.5) }

    var body: some View {
        VStack(spacing: Theme.Space.xl) {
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
            ruler
        }
        .padding(.horizontal, -Theme.Space.l).padding(.top, Theme.Space.xxl)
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

    /// Feste Skala mit dem Zeiger in der Mitte.
    private var ruler: some View {
        HStack(spacing: 0) {
            ForEach(0..<11, id: \.self) { place in
                if place > 0 { Spacer(minLength: 0) }
                if place == 5 { Image(systemName: "arrowtriangle.up.fill").font(.system(size: 13)).foregroundStyle(Theme.accent) }
                else { Capsule().fill(Theme.textFaint.opacity(0.55)).frame(width: 4, height: place == 0 || place == 10 ? 10 : 4) }
            }
        }
        .padding(.horizontal, Theme.Space.xl).accessibilityHidden(true)
    }

    private func circle(_ number: Int) -> some View {
        let isOn = number == value
        return VStack(spacing: 2) {
            Text(verbatim: "\(number)").scaledFigure(50, relativeTo: .title).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(Theme.text)
            Text.ganz(unit).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.5)
        }
        .padding(Theme.Space.m).frame(width: size, height: size)
        .background { Circle().fill(Theme.cardStrong).overlay { Circle().fill(Theme.accent.opacity(isOn ? 0.16 : 0)) } }
        .overlay { Circle().strokeBorder(isOn ? Theme.accent : Theme.line, lineWidth: isOn ? 2 : 1) }
        .opacity(isOn ? 1 : 0.5).scaleEffect(isOn || reduceMotion ? 1 : 0.88)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: isOn)
    }
}
