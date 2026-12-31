import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

/// Gewicht und Menge nebeneinander. Das helle Feld gehört der Krone, ein Tipp wechselt.
struct Wertfelder: View {
    enum Field: Hashable { case weight, amount }
    @Binding var set: StrengthSet
    @Binding var field: Field
    let exercise: Exercise?, isShown: Bool
    @Environment(\.isTight) private var isTight
    @State private var crown = 0.0
    @FocusState private var hasCrown: Bool

    /// „Nur Wdh.“: Ein Gewicht gibt es bei dieser Übung nicht.
    private var showsWeight: Bool { exercise?.countsRepsOnly != true }
    private var active: Field { showsWeight ? field : .amount }

    var body: some View {
        HStack(spacing: 7) {
            if showsWeight { value(.weight, "Gewicht", WatchText.weight(set.weightKg), "kg") }
            value(.amount, set.isTimed ? "Dauer" : "Wiederholungen", "\(set.seconds ?? set.reps)", set.isTimed ? "Sek." : "Wdh.")
        }
        .focusable()
        .focused($hasCrown)
        // Eine Raste ist ein Schritt, egal wie schnell gedreht wird. Den Schritt selbst kennt die Übung.
        .digitalCrownRotation($crown, from: -10_000, through: 10_000, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: Int(crown.rounded())) { old, new in turn(active, by: new - old) }
        .onAppear { hasCrown = isShown }
        .onChange(of: isShown) { _, isShown in if isShown { hasCrown = true } }
    }

    private func turn(_ field: Field, by turns: Int) {
        if field == .weight { set.turn(weight: turns, step: exercise?.trainingWeightStep ?? 1) } else { set.turn(amount: turns) }
    }

    private func value(_ kind: Field, _ name: String, _ value: String, _ unit: String) -> some View {
        let isActive = active == kind && isShown
        return VStack(spacing: -1) {
            Text(verbatim: value).font(.figure(26)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(verbatim: unit).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.Uhr.soft)
        }
        // Zahl und Einheit brauchen 46 Punkt, dazu Luft zum Rand. Nur unter einem sehr langen Namen fehlt sie.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: isTight ? 47 : 54, maxHeight: 64)
        .background(isActive ? Theme.Uhr.chosen : Theme.Uhr.field, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(isActive ? Theme.strength : Theme.Uhr.fieldRim, lineWidth: isActive ? 2 : 1) }
        .contentShape(.rect)
        .onTapGesture { if active != kind { WKInterfaceDevice.current().play(.click) }; field = kind; hasCrown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name).accessibilityValue("\(value) \(unit)")
        .accessibilityAdjustableAction { turn(kind, by: $0 == .increment ? 1 : -1) }
    }
}

/// Gewicht und Menge des nächsten, laufenden oder eines erledigten Satzes, während daneben die Zeit weiterläuft.
struct Werteseite: View {
    /// `isDone`: ein schon erledigter Satz, geöffnet aus der Übungsliste. Ändert sich das nebenbei am iPhone, schließt sich die Seite.
    struct Goal: Hashable { let setID: UUID, field: Wertfelder.Field; var isDone = false }
    let training: StrengthSession, block: ExerciseBlock, set: StrengthSet, onClose: () -> Void
    @Environment(TrainingRunner.self) private var runner
    @State private var draft: StrengthSet
    @State private var field: Wertfelder.Field

    init(training: StrengthSession, block: ExerciseBlock, set: StrengthSet, field: Wertfelder.Field, onClose: @escaping () -> Void) {
        self.training = training; self.block = block; self.set = set; self.onClose = onClose
        _draft = State(initialValue: set); _field = State(initialValue: field)
    }

    private var exercise: Exercise? { runner.exercise(block.exerciseID) }
    private var stepText: String {
        if field == .weight, exercise?.countsRepsOnly != true { return "\(WatchText.weight(exercise?.trainingWeightStep ?? 1)) kg je Raste" }
        return set.isTimed ? "5 Sekunden je Raste" : "Eine je Raste"
    }

    var body: some View {
        UhrSeite(head: training.rest == nil ? .whole : .rest, tone: training.rest == nil ? Theme.strength : Theme.Fitness.restSign, training: training) {
            UhrStapel(spacing: 4, tight: 2) {
                SatzKopf(training: training, block: block, set: set, showsPulse: false)
                Wertfelder(set: $draft, field: $field, exercise: exercise, isShown: true).layoutPriority(1)
                UhrDanach(text: stepText, alignment: .center)
                UhrKnopf("Übernehmen", role: .take) {
                    WKInterfaceDevice.current().play(.click)
                    runner.change(draft); onClose()
                }.handGestureShortcut(.primaryAction).frame(maxHeight: .infinity, alignment: .bottom)
            }.padding(.horizontal, 6).belowClock()
        }
    }
}
