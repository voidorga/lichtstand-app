import LichtstandKit
import LichtstandUI
import SwiftUI

/// Nach „Fertig“: erst die Frage nach der Anstrengung, nach dem Sichern im selben Blatt das Ergebnis.
struct KraftAbschluss: View {
    let control: KraftSteuerung, close: () -> Void

    var body: some View {
        ZStack {
            if let finished = control.finished {
                KraftErgebnis(control: control, finished: finished, close: close).transition(.opacity)
            } else {
                KraftAnstrengung(control: control).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: control.finished == nil)
        .umbruchwache()
    }
}

// MARK: Anstrengung

private struct KraftAnstrengung: View {
    @Environment(\.dismiss) private var dismiss
    let control: KraftSteuerung
    /// Beginnt in der Mitte der Skala, wie im Entwurf. Bis zum Sichern oder Verwerfen hält `keptEffort` die Wahl, egal was die Seite schließt.
    @State private var value: Int
    /// Gilt ab dem Öffnen: Wer hier überlegt, trainiert nicht mehr.
    @State private var end: Date
    /// Kleines iPhone: engere Abstände, damit alles ohne Rollen zu sehen ist.
    @State private var isTight = false
    @State private var hasHomeBar = true
    @State private var isTurning = false

    init(control: KraftSteuerung) {
        self.control = control
        _value = State(initialValue: control.keptEffort ?? 6)
        _end = State(initialValue: control.suggestedEnd)
    }

    private var detail: String {
        TrainingText.joined([TrainingText.length(control.session.activeSeconds(from: control.session.start, to: end))])
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView { question.padding(.horizontal, Theme.Space.l).padding(.bottom, Theme.Space.l) }
                .scrollBounceBehavior(.basedOnSize)
                .unterLeisteAusblenden(isBelowPills: true)
                .safeAreaBar(edge: .top) { back }
            // Neben dem Rollbereich statt darüber: So liegt nie Text unter den Knöpfen.
            buttons
        }
        .background { LinearGradient(stops: [.init(color: Theme.Fitness.effortTop, location: 0.3), .init(color: Theme.Fitness.effortGround, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        .onGeometryChange(for: Bool.self) { $0.size.height < 700 } action: { isTight = $0 }
        .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 0 } action: { hasHomeBar = $0 }
        // Beim Drehen zieht der Finger auch nach unten, das Blatt soll dabei stehen bleiben.
        .interactiveDismissDisabled(isTurning)
        .onChange(of: value) { control.keptEffort = value }
    }

    private var back: some View {
        HStack {
            Button { dismiss() } label: { FitnessKreis("chevron.left", size: 45) }.buttonStyle(.tap).accessibilityLabel("Zurück zum Training")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.l).padding(.top, isTight ? 10 : Theme.Space.l)
    }

    private var question: some View {
        VStack(spacing: 0) {
            Text.ganz("Wie anstrengend war es?").scaledFigure(26, relativeTo: .title).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz("\(control.session.title) · \(detail)").font(.callout.weight(.medium)).foregroundStyle(Theme.Fitness.mid).padding(.top, 6)
            KraftBogen(value: $value, isTurning: $isTurning).padding(.top, isTight ? 14 : 40)
            VStack(spacing: Theme.Space.xs) {
                Text.ganz(TrainingEffort.word(Double(value))).scaledFigure(23, relativeTo: .title2).foregroundStyle(Theme.text)
                Text.ganz(TrainingEffort.strengthDetail(Double(value))).font(.callout.weight(.medium)).foregroundStyle(Theme.Fitness.mid)
            }
            .padding(.top, Theme.Space.s).padding(.horizontal, 24)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, isTight ? 4 : 44)
    }

    /// Der zweite Tipp eines Doppeltipps sichert nicht noch einmal und bleibt still.
    private var buttons: some View {
        VStack(spacing: 9) {
            Button(ganz: "Training sichern") { if control.accepts(.save) { Haptic.success.play(); save(Double(value)) } }.buttonStyle(.fitness(.main, haptic: nil))
            Button { if control.accepts(.save) { Haptic.success.play(); save(nil) } } label: {
                Text.ganz("Überspringen").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Fitness.bright).tapArea(maxWidth: .infinity)
            }
            .buttonStyle(.tap(nil))
        }
        .padding(.horizontal, 20).padding(.top, Theme.Space.s).padding(.bottom, hasHomeBar ? 0 : Theme.Space.m)
    }

    private func save(_ effort: Double?) { control.finish(end: end, effort: effort) }
}

/// Bogen von 1 bis 10. Antippen oder am Ring ziehen, daneben rollt die Seite.
private struct KraftBogen: View {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Binding var value: Int
    @Binding var isTurning: Bool
    @GestureState private var isDown = false

    var body: some View {
        ZStack {
            KraftBogenbild(place: Double(value))
            Text("\(value)").lineLimit(1).fixedSize().font(.figure(92)).foregroundStyle(Theme.Fitness.workSign).contentTransition(.numericText(value: Double(value))).position(x: 165, y: 148)
            end("1", at: 54); end("10", at: 276)
        }
        .animation(reducesMotion ? nil : .spring(duration: 0.3), value: value)
        .frame(width: KraftBogenbild.size.width, height: KraftBogenbild.size.height)
        .contentShape(KraftRing()).gesture(turn)
        .onChange(of: isDown) { _, new in isTurning = new }
        .haptic(.slide, trigger: value)
        .accessibilityElement(children: .ignore).accessibilityLabel("Anstrengung").accessibilityIdentifier("anstrengung")
        .accessibilityValue("\(value) von 10, \(TrainingEffort.word(Double(value)))")
        .accessibilityAdjustableAction { direction in
            switch direction { case .increment: value = min(value + 1, 10); case .decrement: value = max(value - 1, 1); @unknown default: break }
        }
    }

    private func end(_ text: String, at x: CGFloat) -> some View {
        Text(text).lineLimit(1).fixedSize().font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.Fitness.mid).position(x: x, y: 271)
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isDown) { _, state, _ in state = true }
            .onChanged { finger in
                let center = KraftBogenbild.center
                let degrees = Double(atan2(finger.location.y - center.y, finger.location.x - center.x)) * 180 / .pi
                // Der erste Druck darf überall hin, erst beim Ziehen gilt die Lücke als Ende.
                value = EffortDial.value(atDegrees: degrees, from: finger.translation == .zero ? nil : value)
            }
    }
}

/// Nur der Ring nimmt Berührungen an, breiter als gezeichnet.
private struct KraftRing: Shape {
    func path(in rect: CGRect) -> Path { KraftBogenbild.arc(from: 1, to: 10).strokedPath(StrokeStyle(lineWidth: 60, lineCap: .round)) }
}

/// Der gezeichnete Bogen. `place` läuft beim Ändern weich mit, so folgt der Griff dem Ring.
private struct KraftBogenbild: View, Animatable {
    var place: Double
    nonisolated var animatableData: Double {
        get { place }
        set { place = newValue }
    }

    nonisolated static let size = CGSize(width: 330, height: 282), center = CGPoint(x: 165, y: 160), radius: CGFloat = 140

    nonisolated static func arc(from: Double, to: Double) -> Path {
        var path = Path()
        path.addArc(center: center, radius: radius, startAngle: .degrees(EffortDial.degrees(of: from)), endAngle: .degrees(EffortDial.degrees(of: to)), clockwise: false)
        return path
    }
    private nonisolated static func point(_ value: Double) -> CGPoint {
        let angle: Double = EffortDial.degrees(of: value) * .pi / 180
        return CGPoint(x: center.x + radius * CGFloat(cos(angle)), y: center.y + radius * CGFloat(sin(angle)))
    }
    private nonisolated static func circle(_ value: Double, radius: CGFloat) -> Path {
        let middle = point(value)
        return Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
    }

    var body: some View {
        Canvas { context, _ in
            let round = StrokeStyle(lineWidth: 22, lineCap: .round), flat = StrokeStyle(lineWidth: 22, lineCap: .butt)
            context.stroke(Self.arc(from: 1, to: 10), with: .color(Theme.Fitness.chip), style: round)
            for (index, color) in Theme.Fitness.effort.enumerated() {
                let from = Double(index + 1)
                guard place > from else { break }
                context.stroke(Self.arc(from: from, to: min(place, from + 1)), with: .color(color), style: index == 0 ? round : flat)
            }
            for number in 1...10 {
                let value = Double(number)
                context.fill(Self.circle(value, radius: 3.5), with: .color(Theme.Fitness.restFill.opacity(value <= place ? 0.85 : 0.35)))
            }
            context.fill(Self.circle(place, radius: 17), with: .color(Theme.Fitness.restFill))
            context.fill(Self.circle(place, radius: 8), with: .color(Theme.Fitness.tint))
        }
    }
}
