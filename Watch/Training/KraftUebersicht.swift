import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

// Die beiden Seiten neben dem Satz und die Frage beim Beenden.

/// Links: anhalten, beenden, zur nächsten Übung, Bildschirm sperren. Angehalten stehen hier Dauer und „Weiter“.
struct Steuerung: View {
    let training: StrengthSession, showsTraining: () -> Void, onEnd: () -> Void
    @Environment(TrainingRunner.self) private var runner

    var body: some View {
        if runner.isPaused { paused } else { controls }
    }

    private var controls: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                pill("Pause", "pause.fill", Theme.Fitness.tintText, Theme.Uhr.hold) { runner.togglePause() }
                pill("Beenden", "xmark", Theme.Fitness.finishText, Theme.Uhr.quit) { WKInterfaceDevice.current().play(.click); onEnd() }
            }
            GridRow {
                pill("Nächste", "forward.end.fill", Theme.text, Theme.Uhr.field) { runner.skip(); showsTraining() }.disabled(!runner.canSkip)
                // watchOS sperrt nur, solange die Uhr das Training misst.
                pill("Sperren", "lock.fill", Theme.text, Theme.Uhr.field) { showsTraining(); runner.lock() }.disabled(!runner.isMeasuring)
            }
        }.padding(.horizontal, 6)
    }

    private func pill(_ title: String, _ symbol: String, _ ink: Color, _ ground: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 22, weight: .semibold)).foregroundStyle(ink)
                    .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 58).background(ground, in: .capsule)
                Text(verbatim: title).font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            }.contentShape(.rect)
        }.buttonStyle(UhrPillenStil())
    }

    private var paused: some View {
        VStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                UhrZeit(training: training, size: 52, color: Theme.text, name: "Dauer") { training.wholeSeconds(since: training.start, at: $0) }
                HStack(spacing: 6) {
                    if training.allSets > 0 { Text.ganz("\(training.doneSets) von \(training.allSets) Sätzen").font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7) }
                    Spacer(minLength: 4)
                    UhrPuls()
                }
            }.padding(.horizontal, 6)
            Spacer(minLength: 0)
            UhrKnopf("Weiter", symbol: "play.fill") { runner.togglePause() }.handGestureShortcut(.primaryAction)
            UhrKnopf("Beenden", role: .quit) { WKInterfaceDevice.current().play(.click); onEnd() }
        }.padding(.horizontal, 6)
    }
}

/// Drückt eine Fläche leicht ein, ohne sie zu färben.
struct UhrPillenStil: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.7 : 1).scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

/// „Training beenden?“ als ganze Seite statt als Rückfrage von watchOS: „Verwerfen“ steht dort nie unter dem Daumen von „Sichern“.
struct Beenden: View {
    let training: StrengthSession, onCancel: () -> Void
    @Environment(TrainingRunner.self) private var runner

    private var open: Int { training.allSets - training.doneSets }

    var body: some View {
        UhrSeite(head: runner.isPaused ? .word("Pausiert", Theme.Fitness.bright) : .whole, tone: Theme.Uhr.paused, training: training) {
            VStack(spacing: 5) {
                VStack(spacing: 1) {
                    Text.ganz("Training beenden?").font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    if open > 0 { Text.ganz(open == 1 ? "Noch 1 Satz offen" : "Noch \(open) Sätze offen").font(.footnote).foregroundStyle(Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.7) }
                }
                Spacer(minLength: 0)
                UhrKnopf("Sichern") { runner.finish() }
                UhrKnopf("Verwerfen", role: .quit) { runner.discard() }
                UhrKnopf("Abbrechen", role: .plain) { WKInterfaceDevice.current().play(.click); onCancel() }
            }.padding(.horizontal, 6)
        }
    }
}

/// Rechts: alle Übungen mit einem Strich je Satz. Ein Tipp macht eine zur nächsten. Ist sie das schon oder ganz erledigt, öffnet er ihre erledigten Sätze.
struct Uebungsliste: View {
    let training: StrengthSession, onSelect: () -> Void, showsSets: (UUID) -> Void
    @Environment(TrainingRunner.self) private var runner

    var body: some View {
        UhrRollseite {
            VStack(spacing: 5) {
                ForEach(training.blocks) { block in if !block.sets.isEmpty { row(block) } }
            }.padding(.horizontal, 6)
        }
    }

    private func row(_ block: ExerciseBlock) -> some View {
        let done = block.sets.filter(\.done).count, isCurrent = runner.currentBlock?.id == block.id, name = runner.exercise(block.exerciseID)?.name ?? "Unbekannte Übung"
        let opensSets = done > 0 && (isCurrent || done == block.sets.count)
        return Button {
            if opensSets { WKInterfaceDevice.current().play(.click); showsSets(block.id) } else { runner.choose(block.id); onSelect() }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text.ganz(name).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Text(verbatim: "\(done)/\(block.sets.count)").font(.system(.footnote, weight: .semibold).monospacedDigit()).foregroundStyle(Theme.Fitness.bright).fixedSize()
                }
                HStack(spacing: 3) {
                    ForEach(block.sets) { set in Capsule().fill(set.done ? Theme.strength : Theme.Uhr.open).frame(height: 4) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44)
            .background(isCurrent ? Theme.Uhr.today : Theme.Uhr.field, in: .rect(cornerRadius: 17, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(UhrPillenStil())
        .accessibilityLabel(name).accessibilityValue("\(done) von \(block.sets.count) Sätzen")
        .accessibilityHint(opensSets ? "Erledigte Sätze ändern" : "")
    }
}

/// Die erledigten Sätze einer Übung. Ein Tipp öffnet Gewicht und Menge.
struct Satzliste: View {
    let training: StrengthSession, block: ExerciseBlock, edit: (Werteseite.Goal) -> Void, onClose: () -> Void
    @Environment(TrainingRunner.self) private var runner

    private var exercise: Exercise? { runner.exercise(block.exerciseID) }
    private var showsWeight: Bool { exercise?.countsRepsOnly != true }

    var body: some View {
        UhrSeite(head: runner.isPaused ? .word("Pausiert", Theme.Fitness.bright) : .whole, tone: runner.isPaused ? Theme.Uhr.paused : Theme.strength, training: training) {
            UhrRollseite {
                VStack(spacing: 5) {
                    Text.ganz(exercise?.name ?? "Unbekannte Übung").font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 6).accessibilityAddTraits(.isHeader)
                    ForEach(block.sets) { set in if set.done { row(set) } }
                    Button { WKInterfaceDevice.current().play(.click); onClose() } label: { Text.ganz("Zurück") }.buttonStyle(UhrKnopfStil(role: .plain))
                }.padding(.horizontal, 6)
            }
        }
    }

    private func row(_ set: StrengthSet) -> some View {
        let place = WatchText.place(of: set, in: block).short, amount = WatchText.amount(set, showsWeight: showsWeight) ?? "–"
        return Button { WKInterfaceDevice.current().play(.click); edit(.init(setID: set.id, field: set.weightKg > 0 ? .weight : .amount, isDone: true)) } label: {
            HStack(spacing: 6) {
                Text.ganz(place).font(.footnote).foregroundStyle(Theme.Fitness.bright).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text.ganz(amount).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.Uhr.field, in: .rect(cornerRadius: 17, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(UhrPillenStil())
        .accessibilityLabel(place).accessibilityValue(amount).accessibilityHint("Gewicht und Menge ändern")
    }
}
