import LichtstandKit
import LichtstandUI
import SwiftUI

/// Grund der Trainingsseite: oben neutral, unten blau vor dem Satz und in der Pause, braun im Satz.
struct KraftGrund: View {
    let isWorking: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            tone(Theme.Fitness.restGround)
            tone(Theme.Fitness.workGround).opacity(isWorking ? 1 : 0)
        }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.7), value: isWorking)
        .ignoresSafeArea().accessibilityHidden(true)
    }
    private func tone(_ color: Color) -> some View {
        LinearGradient(stops: [.init(color: Theme.page, location: 0.45), .init(color: color, location: 1)], startPoint: .top, endPoint: .bottom)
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
            if control.notificationsDenied, control.stage == .resting { note("Es kommt keine Mitteilung, das Pausenende siehst du nur hier. Sind Mitteilungen erlaubt?") }
            HStack(spacing: Theme.Space.s) { bar; button }
        }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.7), value: isWorking)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var stage: KraftSteuerung.Stage { control.stage }
    private var isWorking: Bool { stage == .working }
    private var tint: Color { isWorking ? Theme.Fitness.workBar : Theme.Fitness.restBar }

    private func note(_ text: String) -> some View { KraftHinweis(text: text) }

    // MARK: Leiste

    /// Der Takt umschließt den ganzen Knopf, damit auch VoiceOver die aktuelle Zeit liest.
    private var bar: some View { KraftTakt(start: control.clockStart) { now in bar(at: now) } }
    private func bar(at now: Date) -> some View {
        Button(action: show) {
            HStack(spacing: Theme.Space.s) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: Theme.Space.s) {
                        KraftBalken(isWorking: isWorking)
                        KraftEineZeile(text: name).font(.subheadline.weight(.bold))
                    }
                    Text(time(at: now)).lineLimit(1).font(.subheadline.weight(.semibold).monospacedDigit())
                }
                if let pulse {
                    HStack(spacing: Theme.Space.xs) {
                        Text(pulse, format: .number).lineLimit(1).font(.body.weight(.medium).monospacedDigit())
                        Image(systemName: "heart.fill").font(.body).foregroundStyle(Theme.Fitness.heart)
                    }
                    .fixedSize()
                }
            }
            .foregroundStyle(Theme.text).padding(.horizontal, 21).frame(maxWidth: .infinity, minHeight: 61).contentShape(.capsule)
            .glassEffect(.regular.tint(tint.opacity(0.8)), in: .capsule)
            .overlay { Capsule().strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }
        }
        .buttonStyle(.card)
        .accessibilityLabel(spokenName).accessibilityValue(spokenValue(at: now)).accessibilityHint("Zeigt den Satz auf der Seite").accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("trainingsleiste")
    }

    private var button: some View {
        Button(action: press) {
            Image(systemName: symbol).font(.system(size: 24, weight: .semibold)).foregroundStyle(Theme.text)
                .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
                .frame(width: 61, height: 61).contentShape(.circle)
                .glassEffect(.regular.tint(tint.opacity(0.8)), in: .circle)
                .overlay { Circle().strokeBorder(Theme.Fitness.barRim, lineWidth: 1) }
        }
        .buttonStyle(.card).accessibilityLabel(action)
    }

    // MARK: Inhalt

    private var name: String {
        switch stage {
        case .paused: "Training pausiert"
        case .allDone: "Alle Sätze erledigt"
        case .ready, .working, .resting: control.current.flatMap { control.session.blocks.block(containing: $0.id) }.map { model.exerciseName($0.exerciseID) } ?? control.session.title
        }
    }
    private var setTitle: String {
        guard let set = control.current, let block = control.session.blocks.block(containing: set.id) else { return "" }
        return block.sets.title(of: set)
    }

    private func time(at now: Date) -> String {
        switch stage {
        case .allDone: return TrainingText.count(control.doneSets, "Satz", "Sätze")
        case .working: return working(at: now)
        case .paused where control.session.runningSet != nil: return working(at: now)
        case .ready, .resting, .paused: return TrainingText.running(Int(control.session.restLeft(at: now).rounded(.up)))
        }
    }
    /// Bei Halteübungen läuft die Vorgabe herunter und zählt danach mit „+“ weiter, beendet wird von Hand.
    private func working(at now: Date) -> String {
        let seconds = control.workingSeconds(at: now)
        guard let set = control.current, let goal = set.seconds, goal > 0, let block = control.session.blocks.block(containing: set.id),
              TrainingSets.isTimed(block, model.exercise(block.exerciseID)) else { return TrainingText.running(seconds) }
        return seconds <= goal ? TrainingText.running(goal - seconds) : "+" + TrainingText.running(seconds - goal)
    }

    private var symbol: String {
        switch stage { case .working: "checkmark"; case .allDone: "flag.checkered"; case .ready, .resting, .paused: "play.fill" }
    }
    private var action: String {
        switch stage {
        case .working: "Satz abhaken"
        case .ready, .resting: "Nächsten Satz starten"
        case .paused: "Training fortsetzen"
        case .allDone: "Zum Abschluss"
        }
    }
    private var spokenName: String {
        switch stage {
        case .working: "\(name), \(setTitle) läuft"
        case .resting: "Pause, danach \(name), \(setTitle)"
        case .ready: "Als Nächstes \(name), \(setTitle)"
        case .paused, .allDone: name
        }
    }
    private func spokenValue(at now: Date) -> String {
        switch stage {
        case .working: TrainingText.spokenTime(control.workingSeconds(at: now))
        case .resting: "Noch \(TrainingText.spokenTime(Int(control.session.restLeft(at: now).rounded(.up))))"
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
            .glassEffect(.regular.tint(Theme.raised), in: .rect(cornerRadius: 20))
    }
}

/// Kleine Säulen neben dem Namen: im Satz bewegt, sonst eine flache Reihe.
private struct KraftBalken: View {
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
        .frame(width: 17, height: 10)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in savesPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .accessibilityHidden(true)
    }

    /// Fünf Säulen aus bis zu drei Klötzchen, die Höhen wandern.
    private static let heights = [1, 2, 3, 2, 3, 1, 2, 3]
    private func columns(at step: Int) -> some View {
        Canvas { context, size in
            let width = (size.width - 4) / 5, height = (size.height - 2) / 3, color = isWorking ? Theme.Fitness.workSign : Theme.Fitness.restSign
            for column in 0..<5 {
                let blocks = isWorking ? Self.heights[(column * 3 + step) % Self.heights.count] : 1
                for block in 0..<blocks {
                    let place = CGRect(x: CGFloat(column) * (width + 1), y: size.height - CGFloat(block + 1) * height - CGFloat(block), width: width, height: height)
                    context.fill(Path(roundedRect: place, cornerRadius: 0.8), with: .color(color))
                }
            }
        }
    }
}
