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
        case .meal: Theme.food
        case .training: Theme.accent
        case .weight: Theme.today
        case .mood: Theme.neutral
        }
    }
}

/// Das gewählte Eintragsblatt mit seinem Tag. Er bleibt, auch über Mitternacht.
struct SchnellZiel: Identifiable {
    let sheet: SchnellBlatt, day: DayKey
    var id: String { "\(sheet.rawValue) \(day)" }
}

/// Menü hinter dem Plus, von jeder Seite aus. Ein niedriges Blatt ohne eigenen Grund, so zeichnet iOS es als schwebendes Glas.
/// Ein runder Knopf öffnet sein Eintragsblatt, eine Kapsel trägt sofort ein. Beides schließt das Menü.
struct SchnellEintragSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var circle = 58.0
    /// Tag, an dem das Menü aufging.
    @State private var opened: DayKey?
    /// Höhe des Inhalts. Der Anfangswert passt zur normalen Schrift, damit das Blatt beim Aufgehen nicht springt.
    @State private var height: CGFloat = 300
    /// Erst dann nehmen Knöpfe und Kapseln Tipps an, siehe `body`.
    @State private var isReady = false

    /// In sehr großer Schrift wäre der Inhalt höher als ein kleiner Bildschirm.
    private var isFull: Bool { typeSize.isAccessibilitySize }
    private var day: DayKey { opened ?? model.day }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.l) {
                TagebuchTagHinweis(day: day)
                buttons
                quick
            }
            .padding(.horizontal, Theme.Space.l).padding(.top, 28).padding(.bottom, Theme.Space.s)
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height = $0 }
            .allowsHitTesting(isReady)
        }
        .scrollBounceBehavior(.basedOnSize)
        .umbruchwache()
        .accessibilityAction(.escape) { router.sheet = nil }
        .sheetGlass(isFull: isFull)
        .blattHoehe(isFull ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
        // Die Kapsel „Kaffee“ liegt genau über dem Plus: Der zweite Tipp eines Doppeltipps darauf trüge sonst Koffein ein.
        // So lange gilt ein zweiter Tipp höchstens als Doppeltipp, und so lange fährt das Blatt noch hoch.
        .task { try? await Task.sleep(for: .milliseconds(350)); isReady = true }
        .onAppear { if opened == nil { opened = model.day } }
    }

    /// `Grid` statt `LazyVGrid`: Die Höhe des Blatts folgt dem Inhalt, deshalb müssen alle Zeilen gleich da sein.
    private var buttons: some View {
        let items = SchnellBlatt.allCases, columns = isFull ? 2 : 3
        return Grid(horizontalSpacing: Theme.Space.s, verticalSpacing: Theme.Space.l) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { first in
                GridRow(alignment: .top) {
                    ForEach(items[first..<min(first + columns, items.count)]) { item in button(item) }
                }
            }
        }
        .buttonStyle(.card)
    }

    private func button(_ item: SchnellBlatt) -> some View {
        Button { open(item) } label: {
            VStack(spacing: Theme.Space.s) {
                Image(systemName: item.symbol).font(.system(size: circle * 0.4, weight: .semibold)).foregroundStyle(item.color)
                    .frame(width: circle, height: circle).background(Theme.cardStrong, in: .circle)
                    .overlay { Circle().strokeBorder(Theme.line, lineWidth: 1) }
                    .accessibilityHidden(true)
                Text.ganz(item.title, isNarrow: true).font(.subheadline.weight(.medium)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).contentShape(.rect)
        }
    }

    /// Übliche Mengen, die ein Tipp sofort einträgt.
    private var quick: some View {
        let layout = isFull ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout {
            ForEach(TagebuchSchnellwahl.all) { choice in
                Button { add(choice) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: choice.item.symbol).font(.footnote.weight(.semibold)).foregroundStyle(TagebuchGetraenk.color(choice.drink)).accessibilityHidden(true)
                        Text(choice.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, Theme.Space.m).tapArea(maxWidth: .infinity).background(Theme.cardStrong, in: .capsule)
                    .overlay { Capsule().strokeBorder(Theme.line, lineWidth: 1) }
                }
                // Die Haptik spielt die Meldung nach dem Eintragen.
                .buttonStyle(.card(nil))
                .accessibilityLabel(choice.spoken)
            }
        }
    }

    /// Schließt das Menü schon, zählt ein weiterer Tipp nicht. Sonst trüge ein Doppeltipp zweimal ein.
    private func open(_ item: SchnellBlatt) {
        guard router.isEntryMenuOpen else { return }
        router.show(.eintrag(SchnellZiel(sheet: item, day: day)))
    }

    private func add(_ choice: TagebuchSchnellwahl) {
        guard router.isEntryMenuOpen else { return }
        let entered = day
        router.sheet = nil
        Task { router.entryHint = await model.addDrink(choice.drink, choice.item.amount, on: entered) }
    }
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
        case .meal: EssenEintragenView(slot: TagebuchDatum.currentSlot(), day: day)
        // Ohne Vorgabe beginnt das Training jetzt. War das Menü über Mitternacht offen, gehört es zum alten Tag.
        case .training: TrainingEintragenView(vorgabe: day == model.day ? nil : TrainingEintragVorgabe(day: day))
        case .weight: SchnellGewichtView(day: day) { addWeight($0, on: day) }
        case .mood: TagebuchSkalaBlatt(name: "Stimmung", day: day, selected: mood(on: day), isMood: true) { saveMood($0, on: day) }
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
        TagebuchBlatt(title: "Gewicht") {
            Text.ganz(TagebuchDatum.title(day, today: model.day)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).padding(.top, Theme.Space.l)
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
            if weight == nil {
                Text.ganz("Gib ein Gewicht zwischen 20 und 350 kg ein.").font(.footnote).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
            } else {
                Text.ganz("Tippe auf die Zahl, um sie direkt einzugeben.").font(.footnote).foregroundStyle(Theme.textFaint).multilineTextAlignment(.center)
            }
        } actions: {
            Button("Eintragen") {
                if let weight { save(weight) }
                dismiss()
            }
            .buttonStyle(.main).disabled(weight == nil)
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
