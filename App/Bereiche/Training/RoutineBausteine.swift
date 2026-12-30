import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Teile von Routinen und Übungen: Zeichen je Gerät, Kapseln, Umschalter, Knöpfe, leere Zustände.

// MARK: Zeichen

/// Strichzeichen je Gerät auf einem Feld von 24 × 24. Übungsbilder gibt es noch nicht.
struct GeraetForm: Shape {
    let equipment: Equipment

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func line(_ points: (CGFloat, CGFloat)..., closed: Bool = false) {
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
        }
        switch equipment {
        case .barbell, .dumbbell, .other:
            line((3, 10), (3, 14)); line((6, 7), (6, 17)); line((18, 7), (18, 17)); line((21, 10), (21, 14)); line((6, 12), (18, 12))
        case .machine:
            line((4, 4), (20, 4)); line((12, 4), (12, 8)); line((5, 21), (19, 21))
            for top in [8, 11.5, 15] as [CGFloat] { path.addRect(CGRect(x: 7, y: top, width: 10, height: 3.5)) }
        case .cable:
            line((19, 21), (19, 3), (9, 3)); line((15.5, 21), (21, 21))
            path.addEllipse(in: CGRect(x: 6.5, y: 3, width: 5, height: 5))
            line((6.5, 5.5), (6.5, 14)); line((3.5, 18.5), (9.5, 18.5), (6.5, 14), closed: true)
        case .kettlebell:
            path.addEllipse(in: CGRect(x: 5.5, y: 8.5, width: 13, height: 12))
            path.move(to: CGPoint(x: 8.5, y: 9.5))
            path.addCurve(to: CGPoint(x: 15.5, y: 9.5), control1: CGPoint(x: 6.5, y: 2), control2: CGPoint(x: 17.5, y: 2))
        case .bodyweight:
            path.addEllipse(in: CGRect(x: 9, y: 3, width: 6, height: 6))
            path.move(to: CGPoint(x: 5, y: 20))
            path.addCurve(to: CGPoint(x: 12, y: 11.5), control1: CGPoint(x: 5, y: 15), control2: CGPoint(x: 7.5, y: 11.5))
            path.addCurve(to: CGPoint(x: 19, y: 20), control1: CGPoint(x: 16.5, y: 11.5), control2: CGPoint(x: 19, y: 15))
        case .band:
            path.addEllipse(in: CGRect(x: 3.5, y: 8, width: 17, height: 8))
            line((3.5, 9), (3.5, 15)); line((20.5, 9), (20.5, 15))
        }
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}

struct GeraetZeichen: View {
    let equipment: Equipment, size: CGFloat
    var body: some View {
        GeraetForm(equipment: equipment).stroke(style: StrokeStyle(lineWidth: size / 24 * (isBar ? 2.4 : 2), lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size).accessibilityHidden(true)
    }
    private var isBar: Bool { [.barbell, .dumbbell, .other].contains(equipment) }
}

/// Bild einer Übung: das Zeichen ihres Geräts auf dunklem Grund.
struct UebungsBild: View {
    let exercise: Exercise?, size: CGFloat, radius: CGFloat
    init(_ exercise: Exercise?, size: CGFloat = 41, radius: CGFloat = 11) { self.exercise = exercise; self.size = size; self.radius = radius }
    var body: some View {
        GeraetZeichen(equipment: exercise?.equipment ?? .other, size: size * 0.58).foregroundStyle(Theme.Fitness.pictureSign)
            .frame(width: size, height: size).background(Theme.Fitness.picture, in: .rect(cornerRadius: radius, style: .continuous)).accessibilityHidden(true)
    }
}

/// Oranges Zeichen einer Routine. Übt sie überwiegend ohne Gerät, steht dort eine Person.
struct RoutineBild: View {
    @Environment(AppModel.self) private var model
    let routine: Routine?, size: CGFloat
    var body: some View {
        GeraetZeichen(equipment: equipment, size: size * 0.6).foregroundStyle(Theme.Fitness.sign)
            .frame(width: size, height: size).background(Theme.Fitness.sign.opacity(0.15), in: .circle).accessibilityHidden(true)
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
        .font(.system(.subheadline, weight: .semibold)).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
        .padding(.horizontal, 15).padding(.vertical, 6).frame(minHeight: 36)
        .background(isOn ? Theme.selected : Theme.Fitness.line, in: .rect(cornerRadius: 18, style: .continuous))
        .tapArea(isWide: true)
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
            if !row.items.isEmpty, row.width + spacing + size.width > width { rows.append(row); row = Row() }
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
            Text(title).lineLimit(1).minimumScaleFactor(0.75).font(.system(.subheadline, weight: .semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.soft)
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
        .frame(minHeight: 38)
    }
}

/// Dunklerer Knopf links neben dem Hauptknopf.
struct FitnessNebenStil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.Fitness.side, in: MainButtonStyle.shape).overlay { MainButtonStyle.shape.strokeBorder(Theme.Fitness.barRim) }.contentShape(MainButtonStyle.shape)
            .opacity(configuration.isPressed ? 0.75 : 1).pressHaptic(isPressed: configuration.isPressed)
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
    /// Karte im Bereich Routinen und Übungen.
    func fitnessKarte(horizontal: CGFloat = Theme.Space.l, vertical: CGFloat = Theme.Space.l, radius: CGFloat = 27) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return padding(.horizontal, horizontal).padding(.vertical, vertical).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: shape).overlay { shape.strokeBorder(Theme.Fitness.card, lineWidth: 1) }
    }
    /// Eingabekasten mit einer Zeile. Danach `tippKasten`.
    func fitnessFeld() -> some View {
        font(.headline).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.l).padding(.vertical, Theme.Space.s).frame(minHeight: 52)
            .background(Theme.Fitness.picture, in: .rect(cornerRadius: 18, style: .continuous))
    }
}

/// Leerer Zustand: Zeichen im Kreis, Titel, ein Satz und was man tun kann.
struct FitnessLeer<Sign: View, Actions: View>: View {
    let title: String, text: String, isDashed: Bool
    @ViewBuilder let sign: () -> Sign
    @ViewBuilder let actions: () -> Actions
    init(_ title: String, _ text: String, isDashed: Bool = false, @ViewBuilder sign: @escaping () -> Sign, @ViewBuilder actions: @escaping () -> Actions) {
        self.title = title; self.text = text; self.isDashed = isDashed; self.sign = sign; self.actions = actions
    }

    var body: some View {
        VStack(spacing: 0) {
            sign().foregroundStyle(Theme.text).frame(width: 72, height: 72).background(isDashed ? .clear : Theme.Fitness.line, in: .circle)
                .overlay { if isDashed { Circle().strokeBorder(Theme.Fitness.current, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])) } }
                .accessibilityHidden(true)
            Text.ganz(title).font(.system(.title3, weight: .semibold)).foregroundStyle(Theme.text).padding(.top, 18).accessibilityAddTraits(.isHeader)
            Text.ganz(text).font(.callout).foregroundStyle(Theme.Fitness.soft).padding(.top, 6).frame(maxWidth: 270)
            VStack(spacing: Theme.Space.s) { actions() }.padding(.top, 22)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).padding(.top, 44)
    }
}
