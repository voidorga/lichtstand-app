import LichtstandKit
import LichtstandUI
import SwiftUI

/// Übliche Menge zum schnellen Eintragen.
struct TagebuchGetraenk: Identifiable {
    let name: String, amount: Double, symbol: String
    /// Beschriftung als Kapsel im Menü hinter dem Plus. Ohne sie steht die Menge dort nicht.
    var quick: String?
    var id: String { name }

    /// Koffein: Schwarzer Tee (220 ml) und Filterkaffee (200 ml) nach der Europäischen Behörde für Lebensmittelsicherheit.
    static func choices(_ drink: Drink) -> [TagebuchGetraenk] {
        switch drink {
        case .water: [
            TagebuchGetraenk(name: "Kleines Glas", amount: 150, symbol: "drop"),
            TagebuchGetraenk(name: "Glas", amount: 250, symbol: "drop.halffull", quick: "250 ml"),
            TagebuchGetraenk(name: "Flasche", amount: 500, symbol: "waterbottle.fill", quick: "500 ml")
        ]
        case .caffeine: [
            TagebuchGetraenk(name: "Espresso", amount: 60, symbol: "cup.and.saucer.fill"),
            TagebuchGetraenk(name: "Filterkaffee", amount: 90, symbol: "mug.fill", quick: "Kaffee"),
            TagebuchGetraenk(name: "Schwarz\u{AD}tee", amount: 50, symbol: "leaf.fill"),
            TagebuchGetraenk(name: "Energydrink", amount: 80, symbol: "bolt.fill")
        ]
        }
    }
    /// Orientierungswert für Erwachsene, kein persönliches Ziel.
    static let caffeineReference = 400.0

    static func unit(_ drink: Drink) -> String { drink == .water ? "ml" : "mg" }
    static func color(_ drink: Drink) -> Color { drink == .water ? Theme.water : Theme.goldEdge }
    static func emoji(_ drink: Drink) -> String { drink == .water ? "💧" : "☕️" }
}

/// Eine übliche Menge, die das Menü hinter dem Plus mit einem Tipp einträgt.
struct TagebuchSchnellwahl: Identifiable {
    let drink: Drink, item: TagebuchGetraenk, title: String
    var id: String { item.id }
    /// Für VoiceOver: was der Tipp einträgt.
    var spoken: String {
        let amount = "\(Format.number(item.amount)) \(TagebuchGetraenk.unit(drink))"
        return drink == .water ? "\(amount) \(drink.title) eintragen" : "\(item.name) mit \(amount) \(drink.title) eintragen"
    }

    static let all: [TagebuchSchnellwahl] = [Drink.water, .caffeine].flatMap { drink in
        TagebuchGetraenk.choices(drink).compactMap { item in item.quick.map { TagebuchSchnellwahl(drink: drink, item: item, title: $0) } }
    }
}

extension AppModel {
    /// Bisher getrunkene Menge in ml oder mg, mit dem gerade Eingetragenen.
    func drunk(_ drink: Drink, on day: DayKey) -> Double {
        let record = entered(day)
        return switch drink {
        case .water: record?.waterMl ?? 0
        case .caffeine: record?.caffeineMg ?? record?.caffeineSamples?.reduce(0) { $0 + $1.value } ?? 0
        }
    }

    /// Trägt eine Menge ein und liefert die Rückmeldung dazu.
    func addDrink(_ drink: Drink, _ amount: Double, on day: DayKey) async -> TagebuchHinweis {
        let value = LocalValue(kind: drink == .water ? .water : .caffeine, amount: amount, date: TagebuchDatum.moment(on: day))
        await enter(value); recalculate()
        // Auch nach einer Fehlermeldung steht der Eintrag in der App und lässt sich zurücknehmen.
        if let message = takeNotice() { return TagebuchHinweis(text: message, isError: true, entry: value) }
        return TagebuchHinweis(text: "\(Format.number(amount)) \(TagebuchGetraenk.unit(drink)) \(drink.title) eingetragen", entry: value)
    }

    /// Nimmt genau diesen Eintrag zurück, auch wenn danach etwas dazukam.
    func undoDrink(_ value: LocalValue) async -> TagebuchHinweis {
        guard let drink = value.drink else { return TagebuchHinweis(text: "Der Eintrag ließ sich nicht löschen.", isError: true) }
        do { try await remove(value) } catch { return TagebuchHinweis(text: "Der Eintrag ließ sich nicht löschen: \(error.localizedDescription)", isError: true, entry: value) }
        recalculate()
        return TagebuchHinweis(text: "\(Format.number(value.amount)) \(TagebuchGetraenk.unit(drink)) \(drink.title) gelöscht")
    }

    func undoDrink(_ drink: Drink, on day: DayKey) async -> TagebuchHinweis {
        let amount = await removeLast(drink, on: day)
        if let message = takeNotice() { return TagebuchHinweis(text: message, isError: true) }
        return TagebuchHinweis(text: "\(Format.number(amount ?? 0)) \(TagebuchGetraenk.unit(drink)) \(drink.title) gelöscht")
    }
}

/// Getränk und Tag, deren Blatt offen ist. Der Tag bleibt, auch über Mitternacht.
private struct TrinkZiel: Identifiable {
    let drink: Drink, day: DayKey
    var id: String { "\(drink.rawValue) \(day)" }
}

/// Wasser und Koffein eines Tages als zwei Zeilen. Ein Tipp öffnet das Blatt mit den Mengen.
struct TagebuchTrinken: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    @Binding var hint: TagebuchHinweis?
    @State private var open: TrinkZiel?

    var body: some View {
        VStack(spacing: 10) {
            row(.water)
            row(.caffeine)
        }
        .sheet(item: $open) { target in TagebuchTrinkBlatt(drink: target.drink, day: target.day) }
    }

    private func row(_ drink: Drink) -> some View {
        let amount = model.drunk(drink, on: day), goal = model.data.profile.waterGoalMl
        return Button { open = TrinkZiel(drink: drink, day: day) } label: {
            TagebuchReihe(emoji: TagebuchGetraenk.emoji(drink), title: drink.title) {
                TagebuchWert(amount > 0 ? "\(Format.number(amount)) \(TagebuchGetraenk.unit(drink))" : "–")
                if drink == .water {
                    MiniRing(goal > 0 ? amount / goal : 0, color: Theme.water, lineWidth: 6, track: Theme.cardStrong).frame(width: 23, height: 23)
                }
                ArrowBox()
            }
        }
        .buttonStyle(.card)
        .accessibilityHint("Menge eintragen")
    }
}

/// Alles zu einem Getränk: Stand im Ring, übliche Mengen, eigene Menge, letzten Eintrag löschen.
struct TagebuchTrinkBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let drink: Drink
    let day: DayKey
    @State private var own: Double
    @State private var hint: TagebuchHinweis?
    @ScaledMetric(relativeTo: .largeTitle) private var ringSize = 176.0

    init(drink: Drink, day: DayKey) {
        self.drink = drink
        self.day = day
        _own = State(initialValue: drink == .water ? 330 : 100)
    }

    private var amount: Double { model.drunk(drink, on: day) }
    private var goal: Double { drink == .water ? model.data.profile.waterGoalMl : TagebuchGetraenk.caffeineReference }
    private var unit: String { TagebuchGetraenk.unit(drink) }
    private var color: Color { TagebuchGetraenk.color(drink) }
    private var range: ClosedRange<Double> { drink == .water ? 10...3000 : 5...600 }
    private var step: Double { drink == .water ? 10 : 5 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.xl) {
                    ring
                    TagebuchSchnellmengen(drink: drink, add: add)
                    ownAmount
                    if amount > 0 { undo }
                }
                .padding(Theme.Space.l)
            }
            .pageBackground(color)
            .navigationTitle(drink.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .tagebuchHinweis($hint)
    }

    private var ring: some View {
        let size = min(ringSize, 240)
        return VStack(spacing: Theme.Space.m) {
            ZStack {
                GlassDisc()
                MiniRing(goal > 0 ? amount / goal : 0, color: color, lineWidth: size * 0.08).padding(size * 0.076)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: amount)
                VStack(spacing: 0) {
                    Text.ganz(Format.number(amount)).font(.figure(size * 0.2)).foregroundStyle(Theme.text).contentTransition(.numericText())
                    Text.ganz(unit).font(.system(size: size * 0.09, weight: .medium)).foregroundStyle(Theme.textSoft)
                }
                .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, size * 0.2)
            }
            .frame(width: size, height: size)
            Text.ganz(note).font(.subheadline).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        if drink == .caffeine { return "\(TagebuchDatum.title(day, today: model.day)) · Orientierung für Erwachsene: höchstens \(Format.number(goal)) mg" }
        let left = goal - amount
        return "\(TagebuchDatum.title(day, today: model.day)) · " + (left > 0 ? "noch \(Format.number(left)) von \(Format.number(goal)) ml" : "Ziel von \(Format.number(goal)) ml erreicht")
    }

    private var ownAmount: some View {
        VStack(spacing: Theme.Space.m) {
            Text.ganz("Andere Menge").font(.headline).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
            TagebuchMengenwahl(unit: unit, range: range, step: step, value: $own)
            Slider(value: $own, in: range, step: step).tint(color)
                .accessibilityLabel("\(drink.title) in \(unit)").accessibilityValue("\(Format.number(own)) \(unit)")
            Button(ganz: "Menge eintragen") { add(own) }.buttonStyle(.main(color))
        }
        .glassCard()
    }

    private var undo: some View {
        Button(ganz: "Letzten Eintrag löschen", systemImage: "arrow.uturn.backward") {
            Task { hint = await model.undoDrink(drink, on: day) }
        }
        .buttonStyle(TextButtonStyle()).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
    }

    private func add(_ amount: Double) {
        Task { hint = await model.addDrink(drink, amount, on: day) }
    }
}

/// Übliche Mengen eines Getränks nebeneinander.
struct TagebuchSchnellmengen: View {
    let drink: Drink
    let add: (Double) -> Void

    var body: some View {
        let choices = TagebuchGetraenk.choices(drink)
        TagebuchRaster(columns: choices.count) {
            ForEach(choices) { item in
                Button { add(item.amount) } label: { tile(item) }
            }
        }
    }

    private func tile(_ item: TagebuchGetraenk) -> some View {
        let amount = "\(Format.number(item.amount)) \(TagebuchGetraenk.unit(drink))"
        return TagebuchKachel(drink == .water ? amount : item.name, note: drink == .water ? item.name : amount, symbol: item.symbol, color: TagebuchGetraenk.color(drink), alignment: .top)
    }
}

/// Gewicht des gewählten Tages mit der Möglichkeit, es nachzutragen.
struct TagebuchGewicht: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    @Binding var hint: TagebuchHinweis?
    /// Tag des offenen Blatts. Er bleibt, auch über Mitternacht.
    @State private var entered: DayKey?

    private var value: String { model.entered(day)?.weightKg.map { "\(Format.number($0, digits: 1)) kg" } ?? "–" }

    var body: some View {
        Button { entered = day } label: {
            TagebuchReihe(emoji: "⚖️", title: "Gewicht") { TagebuchWert(value); ArrowBox() }
        }
        .buttonStyle(.card)
        .accessibilityHint("Gewicht eintragen")
        .sheet(item: $entered) { day in SchnellGewichtView(day: day) { add($0, on: day) } }
    }

    private func add(_ kg: Double, on day: DayKey) {
        let date = TagebuchDatum.moment(on: day, hour: 8)
        Task {
            await model.addWeight(kg, at: date)
            if let message = model.takeNotice() { hint = TagebuchHinweis(text: message, isError: true) }
            else { hint = TagebuchHinweis(text: "\(Format.number(kg, digits: 1)) kg eingetragen") }
        }
    }
}
