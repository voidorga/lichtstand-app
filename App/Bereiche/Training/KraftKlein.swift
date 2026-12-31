import LichtstandKit
import LichtstandUI
import SwiftUI

/// Das weggezogene Training über den Bereichen: was dran ist, die Zeit dazu und der nächste Schritt. Ein Tipp öffnet es wieder.
struct KraftKlein: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    let control: KraftSteuerung

    /// Zustand und Knopf wechseln nur mit dem Training, die Zeit kommt aus dem Takt.
    private var bar: StrengthSession.SmallBar { control.session.smallBar(at: Date()) }
    private var words: KraftWorte { KraftWorte(control: control, model: model) }

    var body: some View {
        let bar = self.bar
        HStack(spacing: 0) {
            KraftTakt(start: control.clockStart) { now in opener(control.session.smallBar(at: now)) }
            // Der Stil und die Haptik stehen außen: Nach dem letzten Haken fehlt der Knopf, und mit ihm wäre auch seine Haptik weg.
            HStack(spacing: 0) { if let step = bar.step { button(step) } }.buttonStyle(.tap(nil)).haptic(at: .small, of: control)
        }
        .foregroundStyle(Theme.text).padding(.trailing, bar.step == nil ? 0 : 5).frame(maxHeight: .infinity)
        .background(tint(bar.stage), in: .capsule).overlay { Capsule().strokeBorder(Theme.Fitness.barRim, lineWidth: 1).allowsHitTesting(false) }
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.4), value: bar.stage)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        // „Ohne Pause weiter“ und „Dropsatz“ stehen nur auf der Trainingsseite. Ist sie offen, sagt sie es selbst an.
        .onChange(of: control.hint) { _, hint in if let hint, router.sheet?.isTraining != true { AccessibilityNotification.Announcement(hint).post() } }
    }

    private func opener(_ bar: StrengthSession.SmallBar) -> some View {
        Button { TrainingAblauf.shared.open() } label: {
            HStack(spacing: 9) {
                // In sehr großer Schrift braucht der Name den Platz.
                if !typeSize.isAccessibilitySize { KraftBalken(isWorking: bar.stage == .working) }
                KraftEineZeile(text: name(bar)).font(.subheadline.weight(.semibold))
                Text(time(bar.clock)).lineLimit(1).fixedSize().font(.headline.monospacedDigit())
            }
            .padding(.leading, Theme.Space.l).padding(.trailing, bar.step == nil ? 18 : 0).frame(maxHeight: .infinity).contentShape(.rect)
        }
        .buttonStyle(.tap)
        .accessibilityLabel("Zum Training").accessibilityValue(spoken(bar)).accessibilityAddTraits(.updatesFrequently).accessibilityIdentifier("training-klein")
    }

    private func button(_ step: StrengthSession.SmallBar.Step) -> some View {
        // Haptik: der Stil und `haptic(at:of:)` stehen in `body`
        Button(action: press) {
            Image(systemName: step == .finish ? "checkmark" : "play.fill").font(.system(size: 20, weight: .semibold))
                .contentTransition(reducesMotion ? .identity : .symbolEffect(.replace))
                .frame(maxHeight: .infinity).tapArea(isWide: true)
        }
        .accessibilityLabel(action(step)).accessibilityIdentifier("training-klein-schritt")
    }

    /// Wie auf der Trainingsseite zählt der zweite Tipp eines Doppeltipps nicht. Play öffnet das Training, der Haken lässt es klein.
    private func press() {
        guard control.accepts(.bar), let step = bar.step else { return }
        switch step {
        case .start(let id): control.start(id, at: .small); TrainingAblauf.shared.open()
        case .resume: control.resume(at: .small); TrainingAblauf.shared.open()
        case .finish:
            // Ohne Wiederholungen bleibt der Satz offen, das Feld dafür steht nur auf der Seite.
            guard let field = control.finishSet(at: .small) else { return }
            control.missingField = field
            TrainingAblauf.shared.open()
        }
    }

    // MARK: Inhalt

    private func tint(_ stage: StrengthSession.Stage) -> Color {
        switch stage { case .working: Theme.Fitness.workBar; case .paused: Theme.Fitness.second; case .ready, .resting, .allDone: Theme.Fitness.restBar }
    }
    private func name(_ bar: StrengthSession.SmallBar) -> String { bar.stage == .paused ? "Pausiert · \(control.session.title)" : words.name }
    private func time(_ clock: StrengthSession.Clock) -> String {
        switch clock {
        case .whole(let seconds), .set(let seconds), .hold(let seconds), .rest(let seconds): TrainingText.running(seconds)
        case .over(let seconds): "+\(TrainingText.running(seconds))"
        }
    }
    private func action(_ step: StrengthSession.SmallBar.Step) -> String {
        switch step { case .start: "\(words.setTitle) starten"; case .finish: "\(words.setTitle) abhaken"; case .resume: "Weiter trainieren" }
    }
    private func spoken(_ bar: StrengthSession.SmallBar) -> String {
        // Ohne Sätze gibt es kein „Als Nächstes“.
        let what = bar.stage == .paused ? "\(control.session.title), pausiert" : bar.stage == .ready && bar.setID == nil ? control.session.title : words.spokenName
        return "\(what). \(spoken(bar.clock))"
    }
    private func spoken(_ clock: StrengthSession.Clock) -> String {
        switch clock {
        case .whole(let seconds): "Dauer \(TrainingText.spokenTime(seconds))"
        case .set(let seconds): TrainingText.spokenTime(seconds)
        case .hold(let seconds), .rest(let seconds): "Noch \(TrainingText.spokenTime(seconds))"
        case .over(let seconds): "\(TrainingText.spokenTime(seconds)) länger als geplant"
        }
    }
}
