import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Teile von Routinen und Übungen: Zeichen je Gerät, Kapseln, Umschalter, Knöpfe, leere Zustände.

// MARK: Zeichen

/// Oranges Zeichen einer Routine. Übt sie überwiegend ohne Gerät, steht dort eine Person.
struct RoutineBild: View {
    @Environment(AppModel.self) private var model
    let routine: Routine?, size: CGFloat
    var body: some View {
        GeraetZeichen(equipment, size: size * 0.6).foregroundStyle(Theme.Fitness.tint)
            .frame(width: size, height: size).background(Theme.Fitness.tint.opacity(0.15), in: .circle).accessibilityHidden(true)
    }
    private var equipment: Equipment {
        let used: [Equipment] = (routine?.blocks ?? []).compactMap { model.exercise($0.exerciseID)?.equipment }
        return used.filter { $0 == .bodyweight }.count * 2 > used.count ? .bodyweight : .barbell
    }
}

// MARK: Kapseln und Umschalter

/// Aussehen einer Auswahlkapsel: 36 Punkt hoch zu sehen, die Tippfläche ist größer.
struct FitnessKapsel: View {
    let title: String, isOn: Bool, hasArrow: Bool
    init(_ title: String, isOn: Bool, hasArrow: Bool = false) { self.title = title; self.isOn = isOn; self.hasArrow = hasArrow }
    var body: some View {
        HStack(spacing: 6) {
            Text.ganz(title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if hasArrow { Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).accessibilityHidden(true) }
        }
        .font(.system(.subheadline, weight: .semibold)).foregroundStyle(isOn ? Theme.onAccent : Theme.Fitness.bright)
        .padding(.horizontal, 15).padding(.vertical, 6).frame(minHeight: 36)
        .background(isOn ? Theme.selected : Theme.Fitness.line, in: .rect(cornerRadius: 18, style: .continuous))
        // In großer Schrift ist die Kapsel selbst höher als die Tippfläche und klebte sonst an der nächsten Zeile.
        .padding(.vertical, 4).tapArea(isWide: true)
    }
}

/// Kapsel zum An- und Abwählen.
struct FitnessWahl: View {
    let title: String, isOn: Bool, action: () -> Void
    init(_ title: String, isOn: Bool, action: @escaping () -> Void) { self.title = title; self.isOn = isOn; self.action = action }
    var body: some View {
        Button(action: action) { FitnessKapsel(title, isOn: isOn) }.buttonStyle(.tap(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Kapseln in einer Reihe zum Wischen, bis an den Rand der Seite. `margin`: Abstand der Seite.
struct FitnessReihe<Content: View>: View {
    var margin: CGFloat = Theme.Space.l
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        // In sehr großer Schrift passt oft nur eine Kapsel ins Bild, dann stehen sie besser untereinander.
        if typeSize.isAccessibilitySize {
            KapselFluss(spacing: Theme.Space.s, rowSpacing: 0) { content() }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, margin)
        } else {
            ScrollView(.horizontal) { HStack(spacing: Theme.Space.s) { content() }.padding(.horizontal, margin) }.scrollIndicators(.hidden)
        }
    }
}

/// Setzt Kapseln nebeneinander und bricht in die nächste Zeile um.
struct KapselFluss: Layout {
    var spacing: CGFloat = 7, rowSpacing: CGFloat = 0

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arranged(width: proposal.width ?? .infinity, subviews)
        let height: CGFloat = rows.map(\.height).reduce(0, +) + rowSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arranged(width: bounds.width, subviews) {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct Row { var items: [(index: Int, size: CGSize)] = [], width: CGFloat = 0, height: CGFloat = 0 }
    private func arranged(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [], row = Row()
        for index in subviews.indices {
            // Was allein zu breit ist, bekommt die ganze Zeile und bricht darin um.
            let ideal: CGSize = subviews[index].sizeThatFits(.unspecified)
            let size: CGSize = ideal.width > width ? subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            // Ein halber Punkt Spiel: Gerundete Breiten sollen keine Zeile umbrechen.
            if !row.items.isEmpty, row.width + spacing + size.width > width + 0.5 { rows.append(row); row = Row() }
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append((index, size))
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}

/// Umschalter zwischen zwei bis drei Ansichten.
struct FitnessSegment<Value: Hashable>: View {
    let name: String, options: [(value: Value, name: String)]
    @Binding var selection: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout { ForEach(options, id: \.value) { option in field(option.value, option.name) } }
            .padding(4).background(Theme.Fitness.segment, in: .rect(cornerRadius: 26, style: .continuous))
            .haptic(.select, trigger: selection)
            .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    private func field(_ value: Value, _ title: String) -> some View {
        let isOn = selection == value
        return Button { selection = value } label: {
            Text(title).lineLimit(1).minimumScaleFactor(0.75).font(.system(.subheadline, weight: .semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.mid)
                .padding(.horizontal, Theme.Space.xs).tapArea(maxWidth: .infinity)
                .background(isOn ? Theme.Fitness.button : .clear, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.tap(nil)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: Knöpfe

/// Der eine graue Hauptknopf unten, 54 Punkt hoch.
struct FitnessKnopf: View {
    let title: String, symbol: String?, action: () -> Void
    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) { self.title = title; self.symbol = symbol; self.action = action }
    var body: some View { Button(action: action) { FitnessKnopfText(title, symbol: symbol) }.buttonStyle(.fitness) }
}

struct FitnessKnopfText: View {
    let title: String, symbol: String?
    init(_ title: String, symbol: String? = nil) { self.title = title; self.symbol = symbol }
    var body: some View {
        HStack(spacing: 9) {
            if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).accessibilityHidden(true) }
            Text.ganz(title)
        }
    }
}

/// Blauer Textlink unter einem Knopf.
struct FitnessLink: View {
    let title: String, action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View { Button(ganz: title, action: action).buttonStyle(TextButtonStyle()).font(.system(.subheadline, weight: .semibold)).foregroundStyle(Theme.Fitness.link) }
}

// MARK: Flächen

extension View {
    /// Die Handlungen einer Seite, unten fest. Ohne Inhalt, etwa solange die Tastatur offen ist, steht dort nichts.
    func fitnessUnten(@ViewBuilder _ actions: () -> some View) -> some View {
        untenFest(actions(), margins: EdgeInsets(top: Theme.Space.s, leading: 20, bottom: Theme.Space.s, trailing: 20)) { _ in }
    }
    /// Karte mit eigenem Abstand je Richtung.
    func fitnessKarte(horizontal: CGFloat = Theme.Space.l, vertical: CGFloat = Theme.Space.l) -> some View {
        padding(.horizontal, horizontal).padding(.vertical, vertical).fitnessCard(padding: 0)
    }
    /// Eingabekasten mit einer Zeile. Danach `tippKasten`.
    func fitnessFeld() -> some View {
        font(.headline).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 52)
            .background(Theme.Fitness.picture, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

/// Leerer Zustand: Zeichen im Kreis, Titel, ein Satz und was man tun kann. `isDashed`: Hier fehlt etwas, das man anlegen kann.
struct FitnessLeer<Sign: View, Actions: View>: View {
    let title: String, text: String, isDashed: Bool
    @ViewBuilder let sign: () -> Sign
    @ViewBuilder let actions: () -> Actions
    init(_ title: String, _ text: String, isDashed: Bool = false, @ViewBuilder sign: @escaping () -> Sign, @ViewBuilder actions: @escaping () -> Actions) {
        self.title = title; self.text = text; self.isDashed = isDashed; self.sign = sign; self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            sign().foregroundStyle(isDashed ? Theme.Fitness.tint : Theme.text).frame(width: 72, height: 72).background(isDashed ? .clear : Theme.Fitness.line, in: .circle)
                .overlay { if isDashed { Circle().strokeBorder(Theme.Fitness.tint.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 6])) } }
                .accessibilityHidden(true)
            Text.ganz(title).font(.system(.title3, weight: .semibold)).foregroundStyle(Theme.text).padding(.top, isDashed ? 20 : 18).accessibilityAddTraits(.isHeader)
            Text.ganz(text).font(.callout).foregroundStyle(Theme.Fitness.mid).padding(.top, 6).frame(maxWidth: 270)
            VStack(spacing: Theme.Space.s) { actions() }.padding(.top, 22)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, 44)
    }
}

extension TrainingText {
    /// Zur Auswahl für eine Pause in der Routine, dazu der Wert, der gerade gilt.
    static func restChoices(with current: Int) -> [Int] { Set([0, 15, 30, 45, 60, 75, 90, 105, 120, 150, 180, 210, 240, 300, current]).sorted() }
}
