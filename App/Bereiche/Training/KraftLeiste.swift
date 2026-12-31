import LichtstandKit
import LichtstandUI
import SwiftUI

/// Grund der Trainingsseite: oben neutral, unten blau vor dem Satz und in der Pause, braun im Satz, grau angehalten.
struct KraftGrund: View {
    let stage: KraftSteuerung.Stage
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            tone(Theme.Fitness.restGround)
            tone(Theme.Fitness.workGround).opacity(stage == .working ? 1 : 0)
            tone(Theme.Fitness.pauseGround).opacity(stage == .paused ? 1 : 0)
        }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.7), value: stage)
        .ignoresSafeArea().accessibilityHidden(true)
    }
    private func tone(_ color: Color) -> some View {
        LinearGradient(stops: [.init(color: Theme.page, location: 0.45), .init(color: color, location: 1)], startPoint: .top, endPoint: .bottom)
    }
}

/// Lässt die Seite hinter der Leiste in ihrem Grund verschwinden. Liegt über den Übungen und unter den Knöpfen.
struct KraftVerlauf: View {
    let stage: KraftSteuerung.Stage
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    private var tone: Color { switch stage { case .working: Theme.Fitness.workGround; case .paused: Theme.Fitness.pauseGround; default: Theme.Fitness.restGround } }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            LinearGradient(stops: [.init(color: tone.opacity(0), location: 0), .init(color: tone, location: 0.48)], startPoint: .top, endPoint: .bottom).frame(height: stage == .paused ? 420 : 172)
        }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.7), value: stage)
        .ignoresSafeArea(.container, edges: .bottom).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Unten auf der Trainingsseite: was gerade läuft, wie lange, und der eine Knopf für den nächsten Schritt.
struct KraftLeiste: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let control: KraftSteuerung
    /// Schläge pro Minute, wenn ein Gerät sie gerade liefert.
    let pulse: Int?
    /// Knopf rechts und Tipp auf die Leiste, die dann zum Satz rollt.
    let press: () -> Void, show: () -> Void

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            if control.notificationsDenied, control.stage == .resting { KraftHinweis(text: "Es kommt keine Mitteilung, das Pausenende siehst du nur hier. Sind Mitteilungen erlaubt?") }
            // Der Stil ist still: Die Haptik steht an der Seite (`haptic(at:of:)`). Fehlen die Wiederholungen, weicht diese Leiste im selben Moment der Tastatur, und mit ihr wäre die Warnung weg.
            HStack(spacing: Theme.Space.s) { bar; button.buttonStyle(.card(nil)) }
        }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.7), value: isWorking)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var stage: KraftSteuerung.Stage { control.stage }
    private var isWorking: Bool { stage == .working }
    private var tint: Color { isWorking ? Theme.Fitness.workBar : Theme.Fitness.restBar }
    private var words: KraftWorte { KraftWorte(control: control, model: model) }

    // MARK: Leiste

    /// Der Takt umschließt den ganzen Knopf, damit auch VoiceOver die aktuelle Zeit liest.
    private var bar: some View { KraftTakt(start: control.clockStart) { now in bar(at: now) } }
    private func bar(at now: Date) -> some View {
        Button(action: show) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Theme.Space.s) {
                        KraftBalken(isWorking: isWorking)
                        KraftEineZeile(text: words.name)
                    }
                    Text(line(at: now)).lineLimit(1).monospacedDigit()
                }
                .font(.subheadline.weight(.semibold))
                if let pulse {
                    HStack(spacing: 5) {
                        Text(pulse, format: .number).lineLimit(1).font(.callout.weight(.semibold).monospacedDigit())
                        Image(systemName: "heart.fill").font(.callout).foregroundStyle(Theme.Fitness.heart)
                    }
                    .fixedSize()
                }
            }
            .foregroundStyle(Theme.text).padding(.horizontal, 20).frame(maxWidth: .infinity, minHeight: 62).contentShape(.capsule)
            .background(tint, in: .capsule).overlay { Capsule().strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }
            .shadow(color: Theme.Fitness.shade, radius: 12, y: 8)
        }
        .buttonStyle(.card)
        .accessibilityLabel(words.spokenName).accessibilityValue(words.spokenTime(at: now) + (pulse.map { ", Puls \($0)" } ?? "")).accessibilityHint("Zeigt den Satz auf der Seite").accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("trainingsleiste")
    }

    private var button: some View {
        // Haptik: der Stil steht in `body`, `haptic(at:of:)` in `KraftView`
        Button(action: press) {
            Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.text)
                .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
                .frame(width: 62, height: 62).contentShape(.circle)
                .background(tint, in: .circle).overlay { Circle().strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }
                .shadow(color: Theme.Fitness.shade, radius: 12, y: 8)
        }
        .accessibilityLabel(action)
    }

    // MARK: Inhalt

    /// Zweite Zeile: vor dem Satz seine Nummer, sonst die Zeit.
    private func line(at now: Date) -> String {
        switch stage {
        case .allDone: TrainingText.count(control.doneSets, "Satz", "Sätze")
        case .working: words.setTime(at: now)
        case .ready, .paused: words.setTitle
        case .resting: TrainingText.running(words.restLeft(at: now))
        }
    }
    private var symbol: String {
        switch stage { case .working: "checkmark"; case .allDone: "flag.checkered"; case .ready, .resting, .paused: "play.fill" }
    }
    private var action: String {
        switch stage {
        case .working: "Satz abhaken"
        case .ready, .resting, .paused: "Nächsten Satz starten"
        case .allDone: "Zum Abschluss"
        }
    }
}

/// Worte und Zeiten zum aktuellen Satz, gleich in der großen und in der kleinen Leiste.
@MainActor
struct KraftWorte {
    let control: KraftSteuerung, model: AppModel

    /// Die Übung, sonst der Name des Trainings.
    var name: String {
        // Ohne einen einzigen Satz ist nichts erledigt.
        if control.stage == .allDone, control.doneSets > 0 { return "Alle Sätze erledigt" }
        return control.current.flatMap { control.session.blocks.block(containing: $0.id) }.map { model.exerciseName($0.exerciseID) } ?? control.session.title
    }
    var setTitle: String {
        guard let set = control.current, let block = control.session.blocks.block(containing: set.id) else { return "" }
        return block.sets.title(of: set)
    }
    func restLeft(at now: Date) -> Int { Int(control.session.restLeft(at: now).rounded(.up)) }
    /// Bei Halteübungen läuft die Vorgabe herunter und zählt danach mit „+“ weiter, beendet wird von Hand.
    func setTime(at now: Date) -> String {
        switch control.session.setClock(at: now) {
        case .hold(let left)?: "noch \(TrainingText.running(left))"
        case .over(let seconds)?: "+\(TrainingText.running(seconds))"
        default: TrainingText.running(control.workingSeconds(at: now))
        }
    }

    var spokenName: String {
        switch control.stage {
        case .working: "\(name), \(setTitle) läuft"
        case .resting: "Pause, danach \(name), \(setTitle)"
        case .ready, .paused: "Als Nächstes \(name), \(setTitle)"
        case .allDone: name
        }
    }
    func spokenTime(at now: Date) -> String {
        switch control.stage {
        case .working: TrainingText.spokenTime(control.workingSeconds(at: now))
        case .resting: "Noch \(TrainingText.spokenTime(restLeft(at: now)))"
        case .ready, .paused: ""
        case .allDone: TrainingText.count(control.doneSets, "Satz", "Sätze")
        }
    }
}

/// Kurzer Satz über der Leiste.
struct KraftHinweis: View {
    let text: String
    var body: some View {
        Text.ganz(text).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s)
            .glassSurface(.regular.tint(Theme.raised), in: .rect(cornerRadius: 20), solid: Theme.raised)
    }
}

/// Kleines Zeichen neben dem Namen: im Satz fünf bewegte Säulen, sonst vier Punkte.
struct KraftBalken: View {
    let isWorking: Bool
    @Environment(\.accessibilityReduceMotion) private var systemReducesMotion
    @State private var savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var isStill: Bool {
        #if DEBUG && targetEnvironment(simulator)
        if !Pruefansicht.twinkles { return true }
        #endif
        return !isWorking || systemReducesMotion || savesPower
    }

    var body: some View {
        Group {
            // Im Stillstand braucht es keinen Zeitgeber.
            if isStill { columns(at: 0) } else { TimelineView(.periodic(from: .now, by: 0.25)) { context in columns(at: Int(context.date.timeIntervalSinceReferenceDate * 4)) } }
        }
        .frame(width: 22, height: 16)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .accessibilityHidden(true)
    }

    /// Höhen der Säulen, sie wandern von einer zur nächsten. In Ruhe steht das Muster des ersten Takts.
    private static let heights: [CGFloat] = [4, 12, 6, 14, 4, 10, 8, 14]
    private func columns(at step: Int) -> some View {
        Canvas { context, size in
            if isWorking {
                for column in 0..<5 {
                    let height = Self.heights[(column + step) % Self.heights.count], x = 2 + CGFloat(column) * (size.width - 4) / 4
                    context.fill(Path(roundedRect: CGRect(x: x - 1.3, y: (size.height - height) / 2, width: 2.6, height: height), cornerRadius: 1.3), with: .color(Theme.Fitness.workSign))
                }
            } else {
                for dot in 0..<4 {
                    context.fill(Path(ellipseIn: CGRect(x: 0.2 + CGFloat(dot) * 6, y: size.height / 2 - 1.8, width: 3.6, height: 3.6)), with: .color(Theme.Fitness.restSign))
                }
            }
        }
    }
}
