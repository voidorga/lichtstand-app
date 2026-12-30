import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

// MARK: Knöpfe

/// Haupthandlung einer Seite. Im Bereich Fitness grau statt weiß, so hat es der Nutzer entschieden.
struct TrainingHauptknopf: View {
    let title: String, symbol: String?, action: () -> Void
    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title; self.symbol = symbol; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text.ganz(title)
            }
        }
        .buttonStyle(.fitness)
    }
}

/// Ruhige Kapsel für Nebenhandlungen auf Karten und Seiten.
struct TrainingNebenStil: ButtonStyle {
    let isWide: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Space.l).padding(.vertical, 6)
            .tapArea(maxWidth: isWide ? .infinity : nil)
            .background(Theme.cardStrong, in: .capsule).contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4).pressHaptic(isPressed: configuration.isPressed)
    }
}

extension ButtonStyle where Self == TrainingNebenStil {
    static var trainingNeben: TrainingNebenStil { TrainingNebenStil(isWide: false) }
    static var trainingNebenBreit: TrainingNebenStil { TrainingNebenStil(isWide: true) }
}

/// Rundes Plus neben einer Überschrift, mit voller Trefferfläche.
struct TrainingPlus: View {
    var body: some View {
        Image(systemName: "plus").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
            .frame(width: 33, height: 33).background(Theme.card, in: .circle).tapSquare()
    }
}

// MARK: Aufbau

/// Abschnitt mit Überschrift und Karten in den festen Abständen des Entwurfs.
struct TrainingAbschnitt<Trailing: View, Content: View>: View {
    let title: String, trailing: Trailing, content: Content
    init(_ title: String, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title; self.trailing = trailing(); self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(title) { trailing }
            VStack(alignment: .leading, spacing: 10) { content }
        }
    }
}

extension TrainingAbschnitt where Trailing == EmptyView {
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; trailing = EmptyView(); self.content = content() }
}

/// Seite mit Abschnitten: 26 Punkt zwischen den Abschnitten, 8 davon bringt die Überschrift mit.
struct TrainingSeite<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content() }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden()
    }
}

/// Rundes Symbol mit leichter Füllung.
struct TrainingSymbol: View {
    let symbol: String, color: Color, size: CGFloat
    init(_ symbol: String, color: Color, size: CGFloat = 40) { self.symbol = symbol; self.color = color; self.size = size }
    var body: some View { ActivityDot(.done(symbol: symbol, color: color), size: size) }
}

/// Zeile mit rundem Symbol, Titel und Unterzeile; Grundform aller Listen im Bereich.
struct TrainingZeile<Trailing: View>: View {
    let symbol: String, title: String, detail: String, color: Color, trailing: Trailing
    init(symbol: String, title: String, detail: String, color: Color = Theme.accent, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.symbol = symbol; self.title = title; self.detail = detail; self.color = color; self.trailing = trailing()
    }
    var body: some View {
        HStack(spacing: 14) {
            TrainingSymbol(symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                if !detail.isEmpty { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textSoft) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            // Ein Spacer daneben nähme dem Text die halbe Breite weg.
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .tapArea()
    }
}

struct TrainingPfeil: View {
    var body: some View { Image(systemName: "arrow.right").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft).accessibilityHidden(true) }
}

/// Zwei bis drei Kennzahlen nebeneinander mit feinen Trennern, bei großer Schrift untereinander.
struct TrainingWerte: View {
    struct Wert: Identifiable {
        let label: String, value: String, unit: String?
        var id: String { label }
        init(_ label: String, _ value: String, unit: String? = nil) { self.label = label; self.value = value; self.unit = unit }
    }
    let values: [Wert]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Theme.Space.m) { ForEach(values) { item in cell(item) } }
        } else {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                ForEach(values) { item in
                    if item.id != values.first?.id { Rectangle().fill(Theme.line).frame(width: 1, height: 34).accessibilityHidden(true) }
                    cell(item)
                }
            }
        }
    }

    private func cell(_ item: Wert) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.label).font(.footnote).foregroundStyle(Theme.textSoft).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text.ganz(item.value).scaledFigure(19, relativeTo: .headline).foregroundStyle(Theme.text)
                if let unit = item.unit { Text.ganz(unit).font(.footnote).foregroundStyle(Theme.textFaint) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// Kacheln in zwei Spalten, jede eine eigene Karte. Bei großer Schrift untereinander.
struct TrainingKacheln<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let column = GridItem(.flexible(), spacing: 10, alignment: .top)
        LazyVGrid(columns: typeSize.isAccessibilitySize ? [column] : [column, column], spacing: 10) { content() }
    }
}

// MARK: Eingaben

/// Anstrengung 1–10 mit Worten. Ohne Auswahl bleibt der Wert offen.
struct TrainingAnstrengung: View {
    @Binding var value: Double?
    /// Zählt die Tipps: Ein nachgeladener Wert spielt keine Haptik.
    @State private var taps = 0
    private var selected: Int? { value.map { TrainingEffort.index($0) + 1 } }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text.ganz(value.map { TrainingEffort.word($0) } ?? "Noch nicht eingeschätzt").font(.headline).foregroundStyle(value == nil ? Theme.textSoft : Theme.text)
                Text.ganz(value.map { TrainingEffort.detail($0) } ?? "Wie hart hat es sich insgesamt angefühlt?").font(.subheadline).foregroundStyle(Theme.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityHidden(true)
            row(1...5)
            row(6...10)
        }
        .haptic(.select, trigger: taps)
    }

    private func row(_ range: ClosedRange<Int>) -> some View {
        HStack(spacing: Theme.Space.s) { ForEach(Array(range), id: \.self) { step in button(step) } }
    }

    private func button(_ step: Int) -> some View {
        let isOn = selected == step
        return Button { value = Double(step); taps += 1 } label: {
            Text.ganz("\(step)").font(.figure(19)).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(isOn ? Ramp.load.color(at: Double(step - 1) / 9) : Theme.cardStrong, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Anstrengung \(step) von 10, \(TrainingEffort.words[step - 1])")
        .accessibilityHint(TrainingEffort.details[step - 1])
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Knopf zum An- und Abwählen in einem Raster, z. B. Dauer, Scheiben, Muskeln.
struct TrainingWahl: View {
    let title: String, isOn: Bool, action: () -> Void
    init(_ title: String, isOn: Bool, action: @escaping () -> Void) { self.title = title; self.isOn = isOn; self.action = action }
    var body: some View {
        Button(action: action) {
            Text.ganz(title).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(isOn ? Theme.onAccent : Theme.text)
                .padding(.horizontal, Theme.Space.s).tapArea(maxWidth: .infinity)
                .background(isOn ? Theme.selected : Theme.cardStrong, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.tap(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Zahlenfeld im eigenen Kasten.
struct TrainingZahlenfeld: View {
    @Binding var value: Double
    let decimals: Bool, maximum: Double, label: String
    let focus: FocusState<SatzFeld?>.Binding, field: SatzFeld

    var body: some View {
        TrainingZahl(value: $value, decimals: decimals, maximum: maximum, label: label, empty: "0", focus: focus, field: field)
            .font(.system(.title2, weight: .semibold).monospacedDigit())
            .multilineTextAlignment(.center)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).fill(Theme.track))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous).strokeBorder(isFocused ? Theme.strength : Color.clear, lineWidth: 1.5))
            .contentShape(.rect).onTapGesture { focus.wrappedValue = field }
    }

    private var isFocused: Bool { focus.wrappedValue == field }
}

/// Zahl zum Tippen mit deutschem Komma, ohne Kasten und eigene Schrift. Hält den getippten Text, solange er zum Wert passt.
struct TrainingZahl: View {
    @Binding var value: Double
    /// `empty`: was ohne Wert dasteht.
    let decimals: Bool, maximum: Double, label: String, empty: String
    let focus: FocusState<SatzFeld?>.Binding, field: SatzFeld
    @State private var text = ""

    var body: some View {
        TextField(leise: empty, text: $text)
            .keyboardType(decimals ? .decimalPad : .numberPad)
            .focused(focus, equals: field)
            .accessibilityLabel(label)
            .onAppear { text = shown(value) }
            .onChange(of: text) { _, new in read(new) }
            .onChange(of: value) { _, new in if TrainingText.parse(text) ?? 0 != new { text = shown(new) } }
            .onChange(of: isFocused) { _, focused in
                if focused { selectAll() } else { text = shown(value) }
            }
    }

    private var isFocused: Bool { focus.wrappedValue == field }
    private func shown(_ v: Double) -> String { v == 0 ? "" : TrainingText.weight(v) }

    private func read(_ new: String) {
        let typed = new.isEmpty ? 0 : TrainingText.parse(new)
        guard let typed else { return }
        let next = min(decimals ? typed : typed.rounded(), maximum)
        if next != value { value = next }
        if next != typed { text = shown(next) }
    }

    /// Beim Antippen ist der alte Wert markiert und wird direkt überschrieben.
    private func selectAll() {
        Task { @MainActor in
            UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        }
    }
}

/// Leiste über der Tastatur: bei Wiederholungen der Umschalter auf Dauer, Schritte, Scheiben, dann weiter zum nächsten Feld oder fertig.
struct TrainingTastatur: ToolbarContent {
    /// `timed`: nach Zeit oder nach Wiederholungen. Ohne Angabe gibt es den Umschalter nicht. `isLast`: danach kommt kein Feld mehr.
    let field: SatzFeld?, stepText: String, showsPlates: Bool, isLast: Bool
    var timed: Binding<Bool>?
    let step: (Bool) -> Void, plates: () -> Void, next: () -> Void, done: () -> Void
    @State private var steps = 0

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            if field != nil { keys } else {
                Spacer()
                Button("Fertig", action: done).fontWeight(.semibold)
            }
        }
        .sharedBackgroundVisibility(field == nil ? .automatic : .hidden)
    }

    private var keys: some View {
        HStack(spacing: 7) {
            if let timed { unit(timed) }
            Button { step(false); steps += 1 } label: { key("−\(stepText)") }.accessibilityLabel("\(stepText) weniger").haptic(.select, trigger: steps)
            Button { step(true); steps += 1 } label: { key("+\(stepText)") }.accessibilityLabel("\(stepText) mehr")
            if showsPlates { Button(action: plates) { key("Scheiben") }.accessibilityLabel("Scheiben berechnen") }
            if !isLast { Button(action: next) { key("Weiter", isMain: true) }.accessibilityLabel("Nächstes Feld") }
            Button(action: done) {
                if isLast { key("Fertig", isMain: true) } else {
                    Image(systemName: "keyboard.chevron.compact.down").font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.text).frame(width: 40).tapArea()
                }
            }
            .accessibilityLabel("Fertig")
        }
        .buttonStyle(.tap(nil)).frame(maxWidth: .infinity)
        // iOS zeichnet die Tastatur darunter immer gleich groß.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private func key(_ text: String, isMain: Bool = false) -> some View {
        Text(text).lineLimit(1).fixedSize().font(.system(.subheadline, weight: .semibold).monospacedDigit()).foregroundStyle(isMain ? Theme.onAccent : Theme.text)
            .padding(.horizontal, 10).tapArea(isWide: true, maxWidth: .infinity)
            .background(isMain ? Theme.selected : Theme.Fitness.glass, in: .capsule).contentShape(.capsule)
    }

    private func unit(_ timed: Binding<Bool>) -> some View {
        HStack(spacing: 0) {
            half("Wdh.", spoken: "Wiederholungen", isOn: !timed.wrappedValue) { timed.wrappedValue = false }
            half("Dauer", spoken: "Dauer", isOn: timed.wrappedValue) { timed.wrappedValue = true }
        }
        .background(Theme.Fitness.segment, in: .capsule)
        .haptic(.select, trigger: timed.wrappedValue)
        .accessibilityElement(children: .contain).accessibilityLabel("Zählt in")
    }
    private func half(_ text: String, spoken: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).lineLimit(1).fixedSize().font(.system(.subheadline, weight: .semibold)).foregroundStyle(isOn ? Theme.text : Theme.Fitness.soft)
                .padding(.horizontal, 9).tapArea(isWide: true).background(isOn ? Theme.Fitness.button : .clear, in: .capsule).contentShape(.capsule)
        }
        .accessibilityLabel(spoken).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Reihenfolge der Übungen ändern: festhalten und ziehen. Gesichert wird erst mit „Fertig“.
struct TrainingReihenfolge: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var blocks: [ExerciseBlock]
    private let name: String, save: ([ExerciseBlock]) -> Void

    init(blocks: [ExerciseBlock], name: String = "", save: @escaping ([ExerciseBlock]) -> Void) { _blocks = State(initialValue: blocks); self.name = name; self.save = save }

    var body: some View {
        NavigationStack {
            List {
                Text.ganz("Halte eine Übung fest und zieh sie an ihren Platz.").font(.subheadline).foregroundStyle(Theme.Fitness.soft).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity).modifier(FreieZeile(bottom: Theme.Space.s))
                ForEach(blocks) { block in row(block) }.onMove { from, to in move { $0.move(fromOffsets: from, toOffset: to) } }
            }
            .listStyle(.plain).scrollContentBackground(.hidden)
            .unterLeisteAusblenden().pageBackground()
            .fitnessUnten { FitnessKnopf("Fertig") { save(blocks); dismiss() } }
            .navigationTitle("Reihenfolge").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Reihenfolge").lineLimit(1).font(.headline).foregroundStyle(Theme.text)
                        if !name.isEmpty { Text(name).lineLimit(1).font(.footnote).foregroundStyle(Theme.textSoft) }
                    }
                    .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                }
            }
        }
        .haptic(.select, trigger: blocks.map(\.id))
    }

    private func move(_ change: (inout [ExerciseBlock]) -> Void) { change(&blocks); blocks.normalizeSupersets() }

    private func row(_ block: ExerciseBlock) -> some View {
        let exercise = model.exercise(block.exerciseID), index = blocks.firstIndex { $0.id == block.id } ?? 0
        return HStack(spacing: Theme.Space.m) {
            ZeichenReihe(alignment: .center) { UebungsBild(exercise, size: 40) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(model.exerciseName(block.exerciseID)).font(.callout.weight(.semibold)).foregroundStyle(Theme.text)
                    Text.ganz(detail(block, exercise)).font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            Image(systemName: "equal").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.Fitness.quiet).accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 60)
        .background(Theme.card, in: .rect(cornerRadius: 22, style: .continuous))
        .contentShape(.dragPreview, .rect(cornerRadius: 22, style: .continuous))
        .modifier(FreieZeile(bottom: 9))
        .accessibilityElement(children: .combine)
        // Ohne Ziehen, etwa mit VoiceOver.
        .accessibilityActions {
            if index > 0 { Button("Nach oben") { move { $0.shift(block.id, by: -1) } } }
            if index + 1 < blocks.count { Button("Nach unten") { move { $0.shift(block.id, by: 1) } } }
        }
    }

    private func detail(_ block: ExerciseBlock, _ exercise: Exercise?) -> String {
        TrainingText.joined([exercise?.equipment.name, TrainingText.count(block.sets.count, "Satz", "Sätze"), blocks.groupName(of: block)].compactMap { $0 })
    }
}

/// Zeile einer Liste ohne deren Grund, Linien und Ränder.
private struct FreieZeile: ViewModifier {
    let bottom: CGFloat
    func body(content: Content) -> some View {
        content.listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets(top: 0, leading: Theme.Space.l, bottom: bottom, trailing: Theme.Space.l))
    }
}

// MARK: Diagramme

extension View {
    /// Werteachse rechts mit wenigen Marken. Die Zeitachse kommt aus `Diagrammachsen`.
    func trainingValueAxis() -> some View {
        chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { (_: AxisValue) in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel().foregroundStyle(Theme.textFaint)
            }
        }
    }
}
