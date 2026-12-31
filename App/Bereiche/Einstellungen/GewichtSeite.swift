import LichtstandKit
import LichtstandUI
import SwiftUI

/// Gewichtsziel und was es an den Kalorien ändert. Der Rechenweg kommt aus `EnergyGoal`.
struct GewichtSeite: View {
    /// Meldet der Seite darunter, dass gesichert ist.
    var done: () -> Void = {}
    @Environment(AppModel.self) private var model
    /// `nil`: noch nicht verstellt, dann gilt der gesicherte Stand.
    @State private var isOn: Bool?
    @State private var typed: String?
    @State private var entered: DayKey?
    @State private var hint: TagebuchHinweis?
    @FocusState private var isTyping: Bool

    private var saved: UserProfile { model.data.profile }
    private var hasGoal: Bool { isOn ?? (saved.weightGoalKg != nil) }

    var body: some View {
        let last = GoalSuggestion(profile: saved, records: model.records).weight
        // Ohne Ziel beginnt es beim letzten Gewicht. Solange niemand tippt, gilt das gesicherte Ziel genau so, wie es ist.
        let start = saved.weightGoalKg ?? last.map { ($0 * 10).rounded() / 10 }, startText = start.map(ZielText.decimal) ?? "", text = typed ?? startText
        let goal = text == startText ? start : TagebuchZahl.parse(text), isValid = goal.map { GoalRange.weight.allows($0) || $0 == saved.weightGoalKg } ?? false
        ZielSeite(title: "Gewicht", isChanged: hasGoal != (saved.weightGoalKg != nil) || hasGoal && goal != saved.weightGoalKg, isValid: !hasGoal || isValid, typing: $isTyping, save: { save(goal) }) {
            Section {
                Toggle(ganz: "Gewichtsziel", isOn: Binding(get: { hasGoal }, set: { isTyping = false; isOn = $0 })).toggleStyle(SchalterStil(isShort: true))
                if hasGoal { goalRow(text: text, goal: goal, isValid: isValid, last: last) }
            } footer: { if !hasGoal { Text.ganz(offNote(knowsWeight: last != nil)) } }
            .listRowBackground(Theme.card)
            if hasGoal, !model.awaitsFirstValues {
                if last == nil { unknown } else if isValid, let goal { effect(goal) }
            }
        }
        .tagebuchHinweis($hint, coversTitle: true)
        .sheet(item: $entered) { day in SchnellGewichtView(day: day) { add($0, on: day) } }
    }

    private func goalRow(text: String, goal: Double?, isValid: Bool, last: Double?) -> some View {
        // Leer ist noch kein Fehler, dort steht nur, was fehlt. Beim Tippen auch „6“ nicht, daraus wird vielleicht „62“.
        let isTooHigh = goal.map { $0 > GoalRange.weight.limits.upperBound } ?? false, isWrong = !isValid && !text.isEmpty && (!isTyping || isTooHigh)
        return VStack(spacing: Theme.Space.s) {
            ZielStufen(name: "Gewicht", range: .weight, value: Binding(get: { goal }, set: { typed = $0.map(ZielText.decimal) })) { field(text, isWrong: isWrong) }
            ZielSatz(model.awaitsFirstValues ? ZielText.reading : last.map { "Zuletzt gewogen: \(Format.number($0, digits: 1)) kg" } ?? "Noch kein Gewicht bekannt")
            if !isValid {
                Text.ganz("Gib ein Ziel zwischen 20 und 350 kg ein.").font(.subheadline).foregroundStyle(isWrong ? Theme.attention : Theme.textSoft)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            } else if let goal, !GoalRange.weight.allows(goal) {
                ZielSatz("Dein bisheriges Ziel liegt außerhalb von 20 bis 350 kg. Es bleibt, bis du es änderst.")
            }
        }
        .zielKarte()
    }

    private func field(_ text: String, isWrong: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            TextField(leise: "–", text: Binding(get: { text }, set: { typed = $0 })).keyboardType(.decimalPad).focused($isTyping).multilineTextAlignment(.center)
                .scaledFigure(44, relativeTo: .largeTitle).foregroundStyle(Theme.text).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel("Zielgewicht in kg")
            Text.ganz("kg").font(.title3.weight(.semibold)).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.xs)
        .overlay { if isWrong { RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).stroke(Theme.attention, lineWidth: 1.5) } }
        .tippKasten($isTyping)
    }

    private var unknown: some View {
        Section {
            Button(ganz: "Gewicht eintragen") { isTyping = false; entered = model.day }.buttonStyle(GleicherKnopf())
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        } footer: { Text.ganz("Auf die Kalorien wirkt dein Ziel erst, wenn dein Gewicht bekannt ist.") }
    }

    private func effect(_ goal: Double) -> some View {
        var profile = saved
        profile.weightGoalKg = goal
        let energy = GoalSuggestion(profile: profile, records: model.records).energy
        return Section {
            ForEach(energy.steps, id: \.label) { step in
                LabeledContent { Text.ganz(step.value).foregroundStyle(Theme.text) } label: { Text.ganz(step.label).foregroundStyle(Theme.textSoft) }
            }
        } header: { FormTitel("Wirkung auf die Kalorien", topic: "Kalorien", info: KalorienSeite.energyInfo) } footer: { if let note = energy.stepsNote { Text.ganz(note) } }
        .listRowBackground(Theme.card)
    }

    private func offNote(knowsWeight: Bool) -> String {
        guard let goal = saved.weightGoalKg else { return "Mit einem Ziel passt Lichtstand deine Kalorien an, solange sie auf „Automatisch“ stehen." }
        return "Beim Sichern wird dein Ziel von \(ZielText.kg(goal)) gelöscht." + (knowsWeight ? " Deine Messwerte bleiben." : "")
    }

    private func add(_ kg: Double, on day: DayKey) {
        Task {
            await model.addWeight(kg, at: TagebuchDatum.moment(on: day, hour: 8))
            if let message = model.takeNotice() { hint = TagebuchHinweis(text: message, isError: true) } else { hint = TagebuchHinweis(text: "\(Format.number(kg, digits: 1)) kg eingetragen") }
        }
    }

    private func save(_ goal: Double?) {
        let target = hasGoal ? goal : nil
        model.update(\.profile) { $0.weightGoalKg = target }
        done()
    }
}
