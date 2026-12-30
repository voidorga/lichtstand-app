import LichtstandKit
import LichtstandUI
import SwiftUI

/// Was sich über das Plus eintragen lässt.
enum SchnellBlatt: String, CaseIterable, Identifiable {
    case water, caffeine, meal, training, weight, mood
    var id: String { rawValue }

    var title: String {
        switch self {
        case .water: "Wasser"
        case .caffeine: "Koffein"
        case .meal: "Mahlzeit"
        case .training: "Training"
        case .weight: "Gewicht"
        case .mood: "Stimmung"
        }
    }
    var symbol: String {
        switch self {
        case .water: "drop.fill"
        case .caffeine: "cup.and.saucer.fill"
        case .meal: "fork.knife"
        case .training: "figure.run"
        case .weight: "scalemass.fill"
        case .mood: "face.smiling.inverse"
        }
    }
    var color: Color {
        switch self {
        case .water: Theme.water
        case .caffeine: Theme.goldEdge
        case .meal: Theme.nutrition
        case .training: Theme.accent
        case .weight: Theme.today
        case .mood: Theme.neutral
        }
    }
    /// Zeigt gleich beim Öffnen Werte aus Apple Health: die Summe des Tages oder das letzte Gewicht.
    var showsHealth: Bool { switch self { case .water, .caffeine, .weight: true; case .meal, .training, .mood: false } }
}

/// Das gewählte Eintragsblatt mit seinem Tag. Er bleibt, auch über Mitternacht.
struct SchnellZiel: Identifiable {
    let sheet: SchnellBlatt, day: DayKey
    var id: String { "\(sheet.rawValue) \(day)" }
}

/// Das Eintragsblatt hinter einem Knopf des Menüs. Was sich beim Eintragen schließt, meldet sich danach über der Seite.
struct SchnellEintragBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    let target: SchnellZiel

    var body: some View {
        let day = target.day
        switch target.sheet {
        case .water: TagebuchTrinkBlatt(drink: .water, day: day)
        case .caffeine: TagebuchTrinkBlatt(drink: .caffeine, day: day)
        case .meal: EssenEintragenView(day: day)
        // Ohne Vorgabe beginnt das Training jetzt. War das Menü über Mitternacht offen, gehört es zum alten Tag.
        case .training: TrainingEintragenView(vorgabe: day == model.day ? nil : TrainingEintragVorgabe(day: day))
        case .weight: SchnellGewichtView(day: day) { addWeight($0, on: day) }
        case .mood: TagebuchSkalaBlatt(name: "Stimmung", day: day, selected: mood(on: day), isMood: true, haptic: nil) { saveMood($0, on: day) }
        }
    }

    private func mood(on day: DayKey) -> Int? { model.moodTag.flatMap { model.entry($0.id, on: day) }.map { Int($0.value) } }

    private func saveMood(_ value: Int?, on day: DayKey) {
        if let value {
            model.saveMood(value, on: day)
        } else if let tag = model.moodTag {
            model.setEntry(tag.id, on: day, value: nil)
        }
        router.entryHint = TagebuchHinweis(text: value == nil ? "Stimmung gelöscht" : "Stimmung eingetragen")
    }

    private func addWeight(_ kg: Double, on day: DayKey) {
        Task {
            await model.addWeight(kg, at: TagebuchDatum.moment(on: day, hour: 8))
            if let message = model.takeNotice() { router.entryHint = TagebuchHinweis(text: message, isError: true) }
            else { router.entryHint = TagebuchHinweis(text: "\(Format.number(kg, digits: 1)) kg eingetragen") }
        }
    }
}

/// Gewicht eines Tages. Schlägt den letzten bis dahin bekannten Wert vor.
struct SchnellGewichtView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let day: DayKey
    let save: (Double) -> Void
    @State private var text = ""

    private var weight: Double? { TagebuchZahl.parse(text).flatMap { $0 >= 20 && $0 <= 350 ? $0 : nil } }

    var body: some View {
        CompactSheet("Gewicht", discards: true) {
            Text.ganz(TagebuchDatum.title(day, today: model.day)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
            HStack(spacing: Theme.Space.m) {
                TagebuchRundknopf(label: "Weniger", symbol: "minus") { change(-0.1) }.disabled(weight == nil)
                VStack(spacing: 0) {
                    TextField(leise: "–", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.center)
                        .scaledFigure(44, relativeTo: .largeTitle).foregroundStyle(Theme.text).minimumScaleFactor(0.5)
                        .accessibilityLabel("Gewicht in kg")
                    Text("kg").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
                TagebuchRundknopf(label: "Mehr", symbol: "plus") { change(0.1) }.disabled(weight == nil)
            }
            // Der Platz bleibt frei, sonst spränge das Blatt beim Tippen: „8“ ist noch kein gültiges Gewicht, „82“ schon.
            Text.ganz("Gib ein Gewicht zwischen 20 und 350 kg ein.").font(.footnote).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).opacity(weight == nil ? 1 : 0).accessibilityHidden(weight != nil)
        } actions: {
            Button(ganz: "Eintragen") {
                if let weight { save(weight) }
                dismiss()
            }
            .buttonStyle(.main(nil)).disabled(weight == nil)     // die Meldung danach spielt
        }
        .onAppear {
            let last = model.records.values.filter { $0.weightKg != nil && $0.day <= day }.max { $0.day < $1.day }?.weightKg
            if let last { text = TagebuchZahl.input((last * 10).rounded() / 10) }
        }
    }

    private func change(_ amount: Double) {
        guard let weight else { return }
        text = TagebuchZahl.input(min(max(((weight + amount) * 10).rounded() / 10, 20), 350))
    }
}
