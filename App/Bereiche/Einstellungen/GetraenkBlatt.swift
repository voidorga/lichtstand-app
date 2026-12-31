import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Standardgetränk ändern oder anlegen. Beim Tippen steht nur das Feld da, damit nichts unter der Tastatur liegt.
struct GetraenkBlatt: View {
    let drink: Drink, target: GetraenkZiel
    /// Alle Getränke dieser Art, auch dieses.
    let others: [StandardDrink]
    let save: (StandardDrink) -> Void, remove: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var item: StandardDrink
    /// Die Menge, wie sie im Feld steht.
    @State private var text: String
    @FocusState private var isNaming: Bool
    @FocusState private var isCounting: Bool

    init(drink: Drink, target: GetraenkZiel, others: [StandardDrink], save: @escaping (StandardDrink) -> Void, remove: @escaping () -> Void) {
        self.drink = drink; self.target = target; self.others = others; self.save = save; self.remove = remove
        _item = State(initialValue: target.item)
        _text = State(initialValue: Format.number(target.item.amount))
    }

    private var unit: String { TagebuchGetraenk.unit(drink) }
    private var color: Color { TagebuchGetraenk.color(drink) }
    private var isTyping: Bool { isNaming || isCounting }
    /// „1.000“ steht mit Punkt da, getippt wird ohne.
    private var amount: Double? { Int(text.replacingOccurrences(of: ".", with: "")).map(Double.init) }
    private var isAllowed: Bool { amount.map { drink.amounts.contains($0) } ?? false }
    private var name: String? { StandardDrink.cleanName(item.name) }
    private var quickNote: String {
        if item.isQuick, let gone = others.displaced(by: item.id, drink) { return "Ersetzt dort „\(gone.name)“. Platz ist für " + (drink == .water ? "zwei Größen." : "ein Koffeingetränk.") }
        return "Dort ist Platz für " + (drink == .water ? "zwei Größen." : "ein Koffeingetränk.")
    }

    var body: some View {
        CompactSheet(target.isNew ? "Neues Getränk" : "Getränk ändern", discards: true) {
            VStack(spacing: Theme.Space.l) {
                if !isCounting { field("Name") { nameBox } }
                if !isTyping { field("Symbol") { symbols } }
                if !isNaming { field("Menge") { amountCard; if !isAllowed, !isCounting { warning } } }
                if !isTyping { quick }
            }
        } actions: {
            if isTyping {
                Button(ganz: "Fertig") { isNaming = false; isCounting = false }.buttonStyle(.main)
            } else {
                Button(ganz: target.isNew ? "Hinzufügen" : "Übernehmen", action: finish).buttonStyle(.main).disabled(name == nil || !isAllowed)
                if !target.isNew {
                    Button(ganz: "Entfernen") { remove(); dismiss() }.buttonStyle(TextButtonStyle()).font(.callout.weight(.semibold)).foregroundStyle(Theme.alert)
                }
            }
        }
        .onChange(of: item.name) { if item.name.count > StandardDrink.longestName { item.name = String(item.name.prefix(StandardDrink.longestName)) } }
        .onChange(of: isCounting) { if let amount { text = isCounting ? String(Int(amount)) : Format.number(amount) } }
    }

    private func finish() {
        guard let name, let amount, isAllowed else { return }
        var new = item
        new.name = name; new.amount = amount
        save(new); dismiss()
    }

    private func field(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text.ganz(title).font(.footnote).foregroundStyle(Theme.textSoft).padding(.horizontal, Theme.Space.xs).accessibilityHidden(true)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var nameBox: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return TextField(leise: drink == .water ? "Zum Beispiel Trinkflasche" : "Zum Beispiel Matcha", text: $item.name).submitLabel(.done).focused($isNaming).accessibilityLabel("Name")
            .foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.cardStrong, in: shape).overlay { if isNaming { shape.strokeBorder(Theme.textSoft, lineWidth: 1) } }
            .tippKasten($isNaming)
    }

    private var symbols: some View {
        HStack(spacing: 0) {
            ForEach(drink.symbols, id: \.self) { symbol in
                let isOn = symbol == item.symbol
                Button { item.symbol = symbol } label: {
                    Image(systemName: symbol).font(.system(size: 20, weight: .semibold)).foregroundStyle(isOn ? color : Theme.textSoft)
                        .frame(width: 48, height: 48).background(isOn ? color.opacity(0.2) : Theme.card, in: .circle)
                        .overlay { if isOn { Circle().strokeBorder(Theme.text, lineWidth: 2) } }.contentShape(.circle)
                }
                .buttonStyle(.tap(.select)).accessibilityLabel(symbolName(symbol)).accessibilityAddTraits(isOn ? .isSelected : [])
                if symbol != drink.symbols.last { Spacer(minLength: 0) }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Symbol")
    }

    private func symbolName(_ symbol: String) -> String {
        switch symbol {
        case "drop": "Kleiner Tropfen"
        case "drop.halffull": drink == .water ? "Halber Tropfen" : "Tropfen"
        case "drop.fill": "Voller Tropfen"
        case "waterbottle.fill": "Flasche"
        case "mug.fill": "Becher"
        case "leaf.fill": "Teeblatt"
        case "bolt.fill": "Blitz"
        default: "Tasse"
        }
    }

    private var amountCard: some View {
        GetraenkMenge(drink: drink, amount: Binding(get: { amount }, set: { if let new = $0 { text = isCounting ? String(Int(new)) : Format.number(new) } })) {
            let isLarge = typeSize.isAccessibilitySize, shape = RoundedRectangle(cornerRadius: 18, style: .continuous), hasBox = isCounting || !isAllowed
            let layout = isLarge ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 7))
            layout {
                TextField(leise: "–", text: $text).keyboardType(.numberPad).multilineTextAlignment(.center).focused($isCounting).accessibilityLabel("Menge in \(unit)")
                    .scaledFigure(44, relativeTo: .largeTitle).foregroundStyle(Theme.text).minimumScaleFactor(0.5).fixedSize(horizontal: !isLarge, vertical: false)
                Text(unit).font(.title3.weight(.semibold)).foregroundStyle(Theme.textSoft).lineLimit(1).accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Space.m).padding(.vertical, Theme.Space.xs)
            .background { if hasBox { shape.fill(Theme.cardStrong) } }
            .overlay { if hasBox { shape.strokeBorder(isAllowed || isCounting ? Theme.textSoft : Theme.attention, lineWidth: 1) } }
            .tippKasten($isCounting)
        }
        .glassCard(padding: 14, radius: 22)
    }

    private var warning: some View {
        ZeichenReihe(spacing: Theme.Space.s) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.attention).accessibilityHidden(true)
        } content: {
            Text.ganz("Gib \(Format.number(drink.amounts.lowerBound)) bis \(Format.number(drink.amounts.upperBound)) \(unit) ein.").foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote).padding(.horizontal, Theme.Space.m)
    }

    private var quick: some View {
        Toggle(isOn: $item.isQuick) {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz("Im Plus-Menü").foregroundStyle(Theme.text)
                Text.ganz(quickNote).font(.footnote).foregroundStyle(Theme.textSoft)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(SchalterStil()).tint(Theme.accent).glassCard(padding: 14, radius: 22)
    }
}

/// Minus, Zahl, Plus und darunter der Regler. In den Bedienungshilfe-Größen stehen die Knöpfe unter der Zahl.
struct GetraenkMenge<Figure: View>: View {
    let drink: Drink
    /// `nil`: Im Feld steht keine Zahl.
    @Binding var amount: Double?
    @ViewBuilder let figure: Figure
    @Environment(\.dynamicTypeSize) private var typeSize

    private var range: ClosedRange<Double> { drink.amounts }
    private var shown: Double { fitted(amount ?? range.lowerBound) }
    private func fitted(_ value: Double) -> Double { min(max(value, range.lowerBound), range.upperBound) }

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            if typeSize.isAccessibilitySize {
                figure.frame(maxWidth: .infinity)
                HStack { less; Spacer(minLength: Theme.Space.m); more }
            } else {
                HStack(spacing: Theme.Space.s) { less; figure.frame(maxWidth: .infinity); more }
            }
            Slider(value: Binding(get: { shown }, set: { amount = $0 }), in: range, step: drink.step).tint(TagebuchGetraenk.color(drink))
                .accessibilityLabel("\(drink.title) in \(TagebuchGetraenk.unit(drink))").accessibilityValue("\(Format.number(shown)) \(TagebuchGetraenk.unit(drink))")
        }
    }

    private var less: some View { TagebuchRundknopf(label: "Weniger", symbol: "minus") { change(-drink.step) }.disabled(amount.map { $0 <= range.lowerBound } ?? true) }
    private var more: some View { TagebuchRundknopf(label: "Mehr", symbol: "plus") { change(drink.step) }.disabled(amount.map { $0 >= range.upperBound } ?? true) }
    private func change(_ step: Double) { if let amount { self.amount = fitted(amount + step) } }
}

/// Symbol eines Getränks im farbigen Kreis. Nur Zeichen.
struct GetraenkSymbol: View {
    let symbol: String, color: Color
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.45, weight: .semibold)).foregroundStyle(color)
            .frame(width: size, height: size).background(color.opacity(0.18), in: .circle).accessibilityHidden(true)
    }
}

/// Überschrift mit einem Textknopf am Rand. In den Bedienungshilfe-Größen steht er darunter.
struct TitelMitKnopf: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String, button: String, action: () -> Void
    init(_ title: String, button: String, action: @escaping () -> Void) { self.title = title; self.button = button; self.action = action }

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        layout {
            FormTitel(title)
            // Die Trefferfläche ragt über die Zeile hinaus, damit der Abstand zur Karte gleich bleibt.
            Button(ganz: button, action: action).buttonStyle(TextButtonStyle(alignment: isLarge ? .leading : .trailing))
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent).textCase(nil).padding(.vertical, isLarge ? 0 : -Theme.Space.m)
        }
    }
}
