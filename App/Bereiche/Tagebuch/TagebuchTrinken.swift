import LichtstandKit
import LichtstandUI
import SwiftUI

/// Einheit, Farbe und Worte zu Wasser und Koffein. Die Getränke selbst stehen in `StandardDrinks`.
enum TagebuchGetraenk {
    /// Orientierungswert für Erwachsene, kein persönliches Ziel.
    static let caffeineReference = 400.0
    static let caffeineInfo = ["Bis \(Format.number(caffeineReference)) mg am Tag gelten laut EFSA für gesunde Erwachsene als unbedenklich, in Schwangerschaft und Stillzeit bis 200 mg. Ein eigenes Ziel ist das nicht.",
                               "Wie viel in deiner Tasse steckt, schwankt. Steht die Menge auf der Packung, nimm diese."]

    static func unit(_ drink: Drink) -> String { drink == .water ? "ml" : "mg" }
    static func color(_ drink: Drink) -> Color { drink == .water ? Theme.water : Theme.goldEdge }
    static func emoji(_ drink: Drink) -> String { drink == .water ? "💧" : "☕️" }
    static func amount(_ item: StandardDrink, _ drink: Drink) -> String { "\(Format.number(item.amount)) \(unit(drink))" }
}

/// Ein eigenes Getränk, das das Menü hinter dem Plus mit einem Tipp einträgt.
struct TagebuchSchnellwahl: Identifiable {
    let drink: Drink, item: StandardDrink
    var id: String { "\(drink.rawValue) \(item.id)" }

    /// Neben zwei anderen Kapseln passt ein längerer Name nicht, dann steht die Menge da.
    private static let longestTitle = 12
    var title: String {
        let amount = TagebuchGetraenk.amount(item, drink)
        guard drink == .caffeine else { return amount }
        return item.name == "Filterkaffee" ? "Kaffee" : item.name.count <= Self.longestTitle ? item.name : amount
    }
    /// Für VoiceOver: was der Tipp einträgt.
    var spoken: String {
        let amount = TagebuchGetraenk.amount(item, drink)
        return drink == .water ? "\(amount) \(drink.title) eintragen" : "\(item.name) mit \(amount) \(drink.title) eintragen"
    }

    static func all(_ drinks: StandardDrinks) -> [TagebuchSchnellwahl] {
        [Drink.water, .caffeine].flatMap { drink in drinks[drink].filter(\.isQuick).map { TagebuchSchnellwahl(drink: drink, item: $0) } }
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

/// Alles zu einem Getränk: Stand im Ring, eigene Getränke, andere Menge, letzten Eintrag löschen.
struct TagebuchTrinkBlatt: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let drink: Drink
    let day: DayKey
    @State private var own: Double
    @State private var hint: TagebuchHinweis?
    @State private var showsPage = false
    @ScaledMetric(relativeTo: .largeTitle) private var ringSize = 160.0
    /// Neben mehr als drei Kacheln bleibt weniger Platz.
    @ScaledMetric(relativeTo: .largeTitle) private var smallRingSize = 132.0

    init(drink: Drink, day: DayKey) {
        self.drink = drink
        self.day = day
        _own = State(initialValue: drink == .water ? 330 : 100)
    }

    private var amount: Double { model.drunk(drink, on: day) }
    private var goal: Double { drink == .water ? model.data.profile.waterGoalMl : TagebuchGetraenk.caffeineReference }
    private var unit: String { TagebuchGetraenk.unit(drink) }
    private var color: Color { TagebuchGetraenk.color(drink) }
    private var items: [StandardDrink] { model.data.standardDrinks[drink] }

    var body: some View {
        CompactSheet(drink.title, info: drink == .caffeine ? TagebuchGetraenk.caffeineInfo : []) {
            ring
            TagebuchSchnellmengen(drink: drink, items: items, add: add) { showsPage = true }
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text.ganz("Andere Menge").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
                GetraenkMenge(drink: drink, amount: Binding(get: { own }, set: { own = $0 ?? own })) { ZielZahl(value: Format.number(own), unit: unit) }
            }
            .glassCard()
        } actions: {
            Button(ganz: "Eintragen") { add(own) }.buttonStyle(.main)
            if amount > 0 { undo }
        }
        .tagebuchHinweis($hint, coversTitle: true)     // unten läge die Meldung auf „Letzten Eintrag löschen“
        .sheet(isPresented: $showsPage) { if drink == .water { WasserSeite() } else { KoffeinSeite() } }
    }

    private var ring: some View {
        let isSmall = items.count > 3, size = min(isSmall ? smallRingSize : ringSize, 240)
        return VStack(spacing: Theme.Space.m) {
            ZStack {
                GlassDisc()
                MiniRing(goal > 0 ? amount / goal : 0, color: color, lineWidth: size * 0.08).padding(size * 0.076)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: amount)
                VStack(spacing: 0) {
                    Text.ganz(Format.number(amount)).font(.figure(size * (isSmall ? 0.24 : 0.2))).foregroundStyle(Theme.text).contentTransition(.numericText())
                    Text.ganz(unit).font(.system(size: size * 0.09, weight: .medium)).foregroundStyle(Theme.textSoft)
                }
                .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, size * 0.17)
            }
            .frame(width: size, height: size)
            Text.ganz(note).font(.subheadline).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        if drink == .caffeine { return "\(TagebuchDatum.title(day, today: model.day)) · höchstens \(Format.number(goal)) mg" }
        let left = goal - amount
        return "\(TagebuchDatum.title(day, today: model.day)) · " + (left > 0 ? "noch \(Format.number(left)) von \(Format.number(goal)) ml" : "Ziel von \(Format.number(goal)) ml erreicht")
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

/// Die eigenen Getränke als Kacheln: bis drei nebeneinander, vier in zwei Reihen, darüber dreispaltig ohne Symbol.
struct TagebuchSchnellmengen: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let drink: Drink, items: [StandardDrink]
    let add: (Double) -> Void
    /// Öffnet die Seite, auf der die Getränke stehen.
    let adjust: () -> Void

    var body: some View {
        if items.isEmpty {
            Button(action: adjust) {
                Label(ganz: "Standardgetränke anlegen", systemImage: "plus").labelStyle(ZeichenUeberText()).font(.headline).foregroundStyle(Theme.accent).multilineTextAlignment(.center)
                    .padding(Theme.Space.m).frame(maxWidth: .infinity, minHeight: 56).contentShape(.rect(cornerRadius: 22))
                    .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.textFaint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])) }
            }
            .buttonStyle(.card)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                TitelMitKnopf("Standardgetränke", button: "Anpassen", action: adjust)
                TagebuchRaster(columns: items.count == 4 ? 2 : min(items.count, 3)) {
                    ForEach(items) { item in
                        Button { add(item.amount) } label: { tile(item) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func tile(_ item: StandardDrink) -> some View {
        let amount = TagebuchGetraenk.amount(item, drink), color = TagebuchGetraenk.color(drink)
        if items.count < 4 || items.count == 4 && typeSize.isAccessibilitySize {
            TagebuchKachel(amount, note: item.name, symbol: item.symbol, color: color, alignment: .top)
        } else {
            FlacheKachel(title: amount, note: item.name, symbol: items.count == 4 ? item.symbol : nil, color: color)
        }
    }
}

/// Niedrige Kachel, das Symbol steht links oder fehlt.
private struct FlacheKachel: View {
    let title: String, note: String, symbol: String?, color: Color

    var body: some View {
        HStack(spacing: 10) {
            if let symbol { GetraenkSymbol(symbol: symbol, color: color) }
            VStack(alignment: symbol == nil ? .center : .leading, spacing: 1) {
                Text.ganz(title, isNarrow: true).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(note, isNarrow: true).font(.caption).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(symbol == nil ? .center : .leading).lineLimit(2).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, symbol == nil ? 6 : 10).padding(.vertical, Theme.Space.s)
        .frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity, alignment: symbol == nil ? .center : .leading)
        .background(Theme.card, in: .rect(cornerRadius: 20, style: .continuous)).glassRim(radius: 20)
        .contentShape(.rect(cornerRadius: 20)).accessibilityElement(children: .combine)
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
