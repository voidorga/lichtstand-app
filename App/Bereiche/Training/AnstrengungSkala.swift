import LichtstandKit
import LichtstandUI
import SwiftUI

/// Anstrengung von 1 bis 10 nebeneinander, gefüllt bis zur Auswahl. Ohne Auswahl bleibt alles leer.
struct AnstrengungSkala: View {
    @Binding var value: Double?
    @Environment(\.dynamicTypeSize) private var typeSize
    private var selected: Int { value.map { TrainingEffort.index($0) + 1 } ?? 0 }

    var body: some View {
        VStack(spacing: Theme.Space.s) {
            if typeSize.isAccessibilitySize { row(1...5); row(6...10) } else { row(1...10) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Anstrengung")
    }

    private func row(_ steps: ClosedRange<Int>) -> some View {
        HStack(spacing: 0) { ForEach(Array(steps), id: \.self) { step in tile(step) } }
    }

    private func tile(_ step: Int) -> some View {
        let isLarge = typeSize.isAccessibilitySize, isOn = step <= selected
        return Button { value = Double(step) } label: {
            Text("\(step)").lineLimit(1).minimumScaleFactor(0.5).font(.headline.monospacedDigit()).foregroundStyle(isOn ? Theme.Fitness.onSign : Theme.Fitness.mid)
                .frame(width: isLarge ? 48 : 32, height: isLarge ? 60 : 46).background(isOn ? Theme.Fitness.workSign : Theme.Fitness.line, in: .rect(cornerRadius: 12, style: .continuous))
                .frame(minWidth: 44, minHeight: 52).contentShape(.rect)
        }
        .buttonStyle(.tap(.select))
        // Zehn volle Tippflächen passen nicht nebeneinander, sie dürfen sich am Rand überlappen.
        .frame(minWidth: 0, maxWidth: .infinity)
        .accessibilityLabel("Anstrengung \(step) von 10, \(TrainingEffort.words[step - 1])").accessibilityAddTraits(step == selected ? .isSelected : [])
    }
}

/// Die Anstrengung eines Trainings nachträglich ändern.
struct AnstrengungBlatt: View {
    @Environment(\.dismiss) private var dismiss
    /// Nach einem Krafttraining passen andere Worte als nach einem Lauf.
    let isStrength: Bool, save: (Double) -> Void
    @State private var value: Double?
    init(value: Double?, isStrength: Bool, save: @escaping (Double) -> Void) { self.isStrength = isStrength; self.save = save; _value = State(initialValue: value) }

    var body: some View {
        CompactSheet("Wie anstrengend war es?", look: .fitness) {
            VStack(spacing: Theme.Space.l) {
                if let value {
                    VStack(spacing: Theme.Space.xs) {
                        Text.ganz(TrainingEffort.word(value)).scaledFigure(23, relativeTo: .title2).foregroundStyle(Theme.text)
                        Text.ganz(isStrength ? TrainingEffort.strengthDetail(value) : TrainingEffort.detail(value)).font(.callout.weight(.medium)).foregroundStyle(Theme.Fitness.mid)
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
                AnstrengungSkala(value: $value)
            }
        } actions: {
            Button(ganz: "Fertig") { if let value { save(value) }; dismiss() }.buttonStyle(.fitness).disabled(value == nil)
        }
    }
}
