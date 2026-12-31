import LichtstandKit
import LichtstandUI
import SwiftUI

/// Seite vor den Zielen: Die benutzten Angaben schweben um die Kugel, beim Halten wandern sie hinein, dann zeigt die goldene Seite den Rechenweg.
/// Liegt unter Kopf und Knöpfen der Einrichtung. Gezeigt wird nur, was in die Rechnung eingeht, siehe `GoalSteps`.
struct StartBerechnen: View {
    let run: Berechnung, suggestion: GoalSuggestion, steps: GoalSteps
    /// `isCalm`: „Bewegung reduzieren“. `isList`: große Schrift, alles steht untereinander und niemand muss halten.
    let isCalm: Bool, isList: Bool
    /// Oberkante der Knöpfe auf dem Bildschirm, dort endet die Liste.
    let buttons: CGFloat
    let done: () -> Void
    /// Höhe über dem Inhalt, die der Uhrzeit gehört.
    @State private var top: CGFloat = 62
    @GestureState private var press: CGPoint?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    private var goal: Nutrients { suggestion.plan.goal }
    private var title: String { suggestion.usesHealth ? "Deine Daten sind da" : "Deine Angaben sind da" }

    var body: some View {
        ZStack {
            Color.clear.onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).minY }) { new in
                // Ohne Uhrzeit rückt auf dem kleinen iPhone der obere Rand nach oben, die goldene Seite bleibt stehen.
                if !run.coversHeader { top = new }
            }
            .accessibilityHidden(true)
            GeometryReader { geo in
                let board = Board(size: geo.size, top: top, isLarge: typeSize > .xLarge)
                ZStack {
                    if isList { list(board) } else { stage(board) }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .onAppear { run.numberPlace = board.ring }
                .onChange(of: board.ring) { _, place in run.numberPlace = place }
            }
            .ignoresSafeArea()
        }
        // Verlässt jemand die App, hält auch kein Finger mehr.
        .onChange(of: scenePhase) { _, phase in if phase != .active { run.release() } }
        .onChange(of: run.phase) { _, phase in if phase == .showing { AccessibilityNotification.Announcement("Dein Ziel wird berechnet").post() } }
        .onChange(of: run.hasResult) { _, hasResult in
            if hasResult { AccessibilityNotification.Announcement("Dein Ziel ist fertig, \(Format.number(goal.kcal)) Kilokalorien am Tag").post() }
        }
    }

    @ViewBuilder private func stage(_ board: Board) -> some View {
        let isWaiting = run.phase == .idle || run.phase == .holding
        // Überall drücken zählt. Kopf und Knopf liegen darüber.
        Color.clear.contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).updating($press) { value, state, _ in state = value.startLocation })
            .onChange(of: press) { _, press in if let press { run.begin(suggestion, at: isCalm ? nil : press, done: done) } else { run.release() } }
            .accessibilityHidden(true)
        VStack(spacing: 0) {
            Text.ganz(title).font(.system(.title, weight: .semibold)).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader).padding(.top, board.top + board.title)
            Spacer()
            Text.ganz(run.phase == .idle ? "Zum Berechnen halten" : "Weiter halten …").font(.body).opacity(run.isFree ? 0 : 0.92).multilineTextAlignment(.center)
                .padding(.bottom, 162).accessibilityHidden(true)
        }
        .foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.xl).opacity(isWaiting ? 1 : 0).animation(.easeInOut(duration: 0.3), value: isWaiting)
        .allowsHitTesting(false).accessibilityHidden(!isWaiting)
        ForEach(Array(steps.values.enumerated()), id: \.offset) { index, value in
            Wertkarte(text: value.label, index: index, home: board.home(value), orb: run.place ?? board.orb, width: board.size.width, isHolding: run.phase == .holding, isGone: !isWaiting, isCalm: isCalm)
        }
        Strahlen(run: run, homes: steps.values.map(board.home), orb: run.place ?? board.orb, radius: board.orbSize / 2).opacity(isCalm ? 0 : 1)
        orb(board)
        if run.phase == .showing || run.phase == .done { RechenwegTafel(run: run, steps: steps, goal: goal, isCalm: isCalm, board: board) }
    }

    private func orb(_ board: Board) -> some View {
        let count = Double(max(steps.values.count, 1)), size = board.orbSize, share = Double(run.taken) / count
        let isWaiting = run.phase == .idle || run.phase == .holding
        return ZStack {
            if run.phase == .idle, !isCalm { Ruhepuls(size: size) }
            Goldkreis(phase: run.phase, size: size, isCalm: isCalm)
            LightOrb(isMoving: isWaiting && !isCalm, filled: isWaiting ? share : 1).frame(width: size, height: size)
                .shadow(color: Theme.load.opacity(0.42 + 0.2 * share), radius: 23, y: 10)
                .scaleEffect(isCalm ? 1 : 1 + 0.8 * share)
                // Jeder Wert stößt die Kugel an, danach federt sie weich nach.
                .animation(run.taken == 0 ? .spring(duration: 0.5) : .interpolatingSpring(stiffness: 170, damping: 21, initialVelocity: 2 * count), value: run.taken)
                .opacity(isWaiting ? 1 : 0).animation(run.phase == .filling ? .easeInOut(duration: 0.2).delay(0.1) : nil, value: isWaiting)
        }
        .animation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6), value: share)
        .position(run.phase == .done ? board.ring : run.place ?? board.orb)
        .animation(isCalm ? nil : run.phase == .done ? .timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6) : .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.35), value: run.place)
        .animation(isCalm ? nil : .timingCurve(0.3, 0.7, 0.3, 1, duration: 0.6), value: run.phase == .done)
        .allowsHitTesting(false)
    }

    /// Große Schrift: dieselben Angaben und derselbe Rechenweg untereinander.
    @ViewBuilder private func list(_ board: Board) -> some View {
        let isWaiting = run.phase == .idle || run.phase == .holding
        StartSeite(title: title) {
            LightOrb(isMoving: !isCalm, filled: Double(run.taken) / Double(max(steps.values.count, 1))).frame(width: 116, height: 116)
        } content: {
            VStack(spacing: Theme.Space.s) {
                ForEach(Array(steps.values.enumerated()), id: \.offset) { index, value in Wertkapsel(text: value.label).opacity(run.taken > index ? 0.35 : 1).animation(.easeInOut(duration: 0.3), value: run.taken) }
            }
        }
        .padding(.top, board.top + 56).padding(.bottom, max(board.size.height - buttons, 0)).opacity(isWaiting ? 1 : 0).accessibilityHidden(!isWaiting)
        Goldflaeche().opacity(isWaiting || run.phase == .done ? 0 : 1).animation(.easeInOut(duration: 0.5), value: run.phase)
        if run.phase == .showing || run.phase == .done {
            RechenwegListe(run: run, steps: steps, goal: goal, isCalm: isCalm).padding(.top, board.top)
                .opacity(run.phase == .showing ? 1 : 0).animation(.easeInOut(duration: 0.3), value: run.phase).accessibilityHidden(run.phase != .showing)
        }
    }
}

/// Plätze auf der Seite. Der Entwurf misst 402 × 874 Punkt, darunter 62 für die Uhrzeit.
struct Board: Equatable {
    let size: CGSize, top: CGFloat
    /// Größere Schrift, aber noch keine Liste: Die Karten sind höher und breiter.
    let isLarge: Bool

    var tall: CGFloat { min(size.height / 874, 1) }
    var orb: CGPoint { CGPoint(x: size.width / 2, y: size.height * 428 / 874) }
    var orbSize: CGFloat { 148 * max(tall, 0.8) }
    /// Überschrift unter dem oberen Rand. In größerer Schrift braucht sie zwei Zeilen, die Karten darunter bleiben stehen.
    var title: CGFloat { (isLarge ? 64 : 88) * tall }
    /// Mitte des Fortschrittsrings, dort steht danach die große Zahl.
    var ring: CGPoint { CGPoint(x: size.width / 2, y: top + 130 * tall + 88 + 50 * tall) }

    /// Platz einer Angabe, vom Mittelpunkt der Kugel aus.
    func home(_ value: GoalPlan.Input) -> CGPoint {
        let from: CGSize = switch value {
        case .age: .init(width: -141, height: -65)
        case .sex: .init(width: -125, height: 95)
        case .height: .init(width: -129, height: -155)
        case .weight: .init(width: 123, height: -185)
        case .activity: .init(width: 110, height: -111)
        // „Bewegung aus Apple Health“ reicht in großer Schrift bis über das Geschlecht links und steht dann darunter.
        case .steps, .burned, .weightGoal: .init(width: 124, height: isLarge ? 148 : 119)
        }
        return CGPoint(x: orb.x + from.width * size.width / 402, y: orb.y + from.height * tall)
    }
}

private struct Wertkapsel: View {
    let text: String
    var body: some View {
        Text.ganz(text).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            .padding(.horizontal, 14).padding(.vertical, 7).frame(minHeight: 34).background(Theme.text.opacity(0.13), in: .capsule)
    }
}

/// Eine Angabe neben der Kugel. Beim Halten fliegt sie in flachem Bogen hinein, beim Loslassen zurück.
private struct Wertkarte: View {
    let text: String, index: Int, home: CGPoint, orb: CGPoint, width: CGFloat, isHolding: Bool, isGone: Bool, isCalm: Bool
    @State private var ownWidth: CGFloat = 0

    /// Lange Angaben bleiben ganz auf dem Bildschirm.
    private var place: CGPoint {
        let edge = ownWidth / 2 + Theme.Space.m
        return CGPoint(x: edge * 2 > width ? width / 2 : min(max(home.x, edge), width - edge), y: home.y)
    }

    var body: some View {
        Wertkapsel(text: text).fixedSize()
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { ownWidth = $0 }
            .modifier(Flugbogen(progress: isHolding || isGone ? 1 : 0, from: place, to: orb, side: index.isMultiple(of: 2) ? -1 : 1, isCalm: isCalm))
            .animation(isHolding ? .linear(duration: GoalShow.flight).delay(GoalShow.departure(index)) : .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.5), value: isHolding)
            .position(place).allowsHitTesting(false).accessibilityHidden(isHolding || isGone)
    }
}

private struct Flugbogen: ViewModifier, Animatable {
    var progress: Double
    let from: CGPoint, to: CGPoint, side: Double, isCalm: Bool
    nonisolated var animatableData: Double { get { progress } set { progress = newValue } }

    private var offset: CGSize {
        guard !isCalm else { return .zero }
        let q = GoalShow.path(progress), u = 1 - q
        let middle = CGPoint(x: (from.x + to.x) / 2 - (to.y - from.y) * 0.18 * side, y: (from.y + to.y) / 2 + (to.x - from.x) * 0.18 * side)
        return CGSize(width: u * u * from.x + 2 * u * q * middle.x + q * q * to.x - from.x, height: u * u * from.y + 2 * u * q * middle.y + q * q * to.y - from.y)
    }

    func body(content: Content) -> some View {
        content.scaleEffect(isCalm ? 1 : 1 - 0.75 * progress * progress * progress).offset(offset).opacity(min(1, (1 - progress) * (isCalm ? 1 : 5)))
    }
}

/// Ring, der von der ruhenden Kugel ausgeht.
private struct Ruhepuls: View {
    let size: CGFloat
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { time in
            let q = time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6) / 2.6, eased = 1 - (1 - q) * (1 - q)
            Circle().strokeBorder(Ramp.orb.middle, lineWidth: 2).frame(width: size, height: size).scaleEffect(1 + 0.5 * eased).opacity(0.5 * (1 - eased))
        }
        .accessibilityHidden(true)
    }
}

/// Welle und Funken an der Kugel, sobald ein Wert ankommt.
private struct Strahlen: View {
    let run: Berechnung, homes: [CGPoint], orb: CGPoint, radius: CGFloat

    var body: some View {
        TimelineView(.animation(paused: run.phase != .holding)) { time in
            Canvas { context, _ in
                guard run.phase == .holding else { return }
                for strike in run.strikes where homes.indices.contains(strike.id) { draw(strike, time.date.timeIntervalSince(strike.date), in: &context) }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ strike: Berechnung.Strike, _ age: Double, in context: inout GraphicsContext) {
        guard age >= 0, age < 0.62 else { return }
        let start = radius * (1 + 0.8 * Double(strike.id) / Double(homes.count)), wave = age / 0.56
        if wave < 1 {
            let reach = start + 34 * (1 - pow(1 - wave, 3))
            context.stroke(Path(ellipseIn: CGRect(x: orb.x - reach, y: orb.y - reach, width: 2 * reach, height: 2 * reach)), with: .color(Theme.sun[1].color.opacity(0.35 * (1 - wave))), lineWidth: 1.5)
        }
        let home = homes[strike.id], toward = atan2(home.y - orb.y, home.x - orb.x)
        for spark in 0..<5 {
            let life = 0.42 + 0.2 * chance(strike.id, spark, 1), q = age / life
            guard q < 1 else { continue }
            let angle = toward + (chance(strike.id, spark, 2) - 0.5) * 1.6, speed = 50 + 70 * chance(strike.id, spark, 3)
            // Die Funken werden schnell langsamer: Nach einer Sekunde bliebe ein Sechzehntel der Geschwindigkeit.
            let way = start + speed * (1 - pow(0.06, age)) / -log(0.06), size = 1 + 1.1 * chance(strike.id, spark, 4)
            let place = CGPoint(x: orb.x + cos(angle) * way, y: orb.y + sin(angle) * way)
            context.fill(Path(ellipseIn: CGRect(x: place.x - size, y: place.y - size, width: 2 * size, height: 2 * size)), with: .color(Theme.sun[0].color.opacity(0.7 * (1 - q))))
        }
    }

    /// Feste „Zufallszahl“ 0…1, sonst spränge jeder Funke mit jedem Bild.
    private func chance(_ strike: Int, _ spark: Int, _ kind: Int) -> Double {
        let value = sin(Double(strike) * 12.9898 + Double(spark) * 78.233 + Double(kind) * 37.719) * 43_758.5453
        return value - value.rounded(.down)
    }
}

/// Das Licht der Kugel, das die Seite füllt und am Ende wieder verschwindet.
private struct Goldkreis: View {
    let phase: Berechnung.Phase, size: CGFloat, isCalm: Bool

    private var isFull: Bool { phase == .filling || phase == .showing }
    var body: some View {
        Circle().fill(RadialGradient(stops: Theme.sun, center: .init(x: 0.38, y: 0.28), startRadius: 0, endRadius: size * 0.95))
            .frame(width: size, height: size)
            .scaleEffect(isCalm ? 15 : isFull ? 15 : phase == .done ? 1.2 : 1)
            .animation(isCalm ? nil : phase == .done ? .timingCurve(0.3, 0.7, 0.3, 1, duration: 0.7) : phase == .filling ? .timingCurve(0.6, 0, 0.4, 1, duration: 0.8) : nil, value: phase)
            .opacity(isFull ? 1 : 0)
            .animation(phase == .done ? .easeInOut(duration: 0.4).delay(isCalm ? 0 : 0.25) : phase == .filling ? .easeInOut(duration: isCalm ? 0.6 : 0.15) : nil, value: phase)
            .accessibilityHidden(true)
    }
}

private struct Goldflaeche: View {
    var body: some View {
        GeometryReader { geo in
            Rectangle().fill(RadialGradient(stops: Theme.sun, center: .init(x: 0.38, y: 0.28), startRadius: 0, endRadius: max(geo.size.width, geo.size.height)))
        }
        .accessibilityHidden(true)
    }
}
