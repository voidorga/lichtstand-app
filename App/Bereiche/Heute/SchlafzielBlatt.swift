import LichtstandKit
import LichtstandUI
import SwiftUI

/// Schlafziel wählen. Empfehlung und Vorschlag sind nur Hilfen, es gilt erst, was mit „Übernehmen“ gespeichert ist.
struct SchlafzielBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Noch nicht verstellt: Dann steht das bisherige Ziel da, sonst der Vorschlag.
    @State private var chosen: Double?
    /// Kein eigenes Ziel mehr: Es gilt wieder die Empfehlung, auch wenn sie sich mit dem Alter ändert.
    @State private var followsAdvice = false

    private var goal: SleepGoal { SleepGoal(age: model.data.profile.age()) }
    private var suggestion: Double? { model.output.suggestedSleepGoal }
    private var value: Double { followsAdvice ? goal.recommended : chosen ?? model.data.profile.ownSleepGoal ?? suggestion ?? goal.recommended }

    var body: some View {
        CompactSheet("Schlafziel", pinsActions: true, discards: true) {
            VStack(spacing: Theme.Space.xl) {
                HStack(spacing: Theme.Space.m) {
                    TagebuchRundknopf(label: "Weniger", symbol: "minus") { step(up: false) }.disabled(value <= SleepGoal.limits.lowerBound)
                    Text.ganz(Format.duration(value)).scaledFigure(34, relativeTo: .largeTitle).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
                    TagebuchRundknopf(label: "Mehr", symbol: "plus") { step(up: true) }.disabled(value >= SleepGoal.limits.upperBound)
                }
                VStack(spacing: Theme.Space.s) {
                    ValueLine(model.data.profile.birthDate == nil ? "Empfohlen für Erwachsene" : "Empfohlen für dein Alter", range)
                    if let suggestion { ValueLine("Vorschlag aus 90 Tagen", Format.duration(suggestion)) }
                }
                .font(.subheadline).glassCard()
                if let suggestion, suggestion != value {
                    Button(ganz: "Vorschlag einsetzen") { chosen = suggestion; followsAdvice = false }.buttonStyle(TextButtonStyle())
                }
                if followsAdvice {
                    Text.ganz("Es gilt wieder die Empfehlung, sobald du sie übernimmst.").font(.subheadline).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                } else if model.data.profile.ownSleepGoal != nil {
                    Button(ganz: "Der Empfehlung folgen") { followsAdvice = true }.buttonStyle(TextButtonStyle())
                }
            }
        } actions: {
            Button(ganz: "Übernehmen") { save() }.buttonStyle(.main)
        }
    }

    private var range: String { "\(Format.number(goal.range.lowerBound / 60)) bis \(Format.number(goal.range.upperBound / 60)) Std." }
    private func step(up: Bool) { chosen = SleepGoal.stepped(value, up: up); followsAdvice = false }

    private func save() {
        let goal: Double? = followsAdvice ? nil : value
        if !model.data.settings.demoMode { model.update(\.profile) { $0.sleepNeedOverride = goal } }
        dismiss()
    }
}
