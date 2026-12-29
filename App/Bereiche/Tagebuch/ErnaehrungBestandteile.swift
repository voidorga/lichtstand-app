import LichtstandKit
import LichtstandUI
import SwiftUI

// Bestandteile des Essen-Scores: auf der Seite für den Tag, im Blatt eines Eintrags und einzeln erklärt.

/// Kurzer Balken mit Knopf am Stand. Hell liegt darin, was schon vorher da war.
struct BestandteilBalken: View {
    let factor: FoodFactor, before: Double, fraction: Double
    /// Ende des unbedenklichen Bereichs, 0…1.
    let harmless: Double
    private var isActive: Bool { fraction > max(harmless, 0.001) }
    private var color: Color { factor.isGood ? Theme.good : Theme.attention }
    private var knob: Color { isActive ? color : Theme.textFaint }
    /// Was noch nichts kostet, bleibt grau wie in der Legende.
    private var fill: Color { isActive ? color : Theme.textSoft }

    var body: some View {
        GeometryReader { geo in
            let knobSize = 12.0, width = geo.size.width, place = min(max(fraction, 0), 1), old = min(max(before, 0), place)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track).frame(height: 6)
                if harmless > 0 { UnbedenklichMarke().offset(x: width * harmless - 1) }
                Capsule().fill(fill).frame(width: width * place, height: 6)
                if old > 0 { Capsule().fill(Theme.card).overlay { Capsule().fill(fill.opacity(0.45)) }.frame(width: width * old, height: 6) }
                Circle().fill(Theme.card).overlay { Circle().strokeBorder(knob, lineWidth: 3) }
                    .frame(width: knobSize, height: knobSize).offset(x: (width - knobSize) * place)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 16).accessibilityHidden(true)
    }
}

/// Senkrechter Strich am Ende des unbedenklichen Bereichs.
private struct UnbedenklichMarke: View {
    var body: some View { Capsule().fill(Theme.textSoft).frame(width: 2, height: 14) }
}

/// Emoji, Name, Balken und Punkte. In den Bedienungshilfe-Größen untereinander.
struct BestandteilZeile: View {
    let factor: FoodFactor, note: String?, points: Double, balken: BestandteilBalken
    var hasArrow = false, isFull = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var figureWidth = 42.0

    init(_ part: FoodScorePart) {
        factor = part.factor; points = part.points; hasArrow = true
        note = part.isPartial ? (part.amount > 0 ? "nicht überall angegeben" : "keine Angabe") : nil
        balken = BestandteilBalken(factor: part.factor, before: 0, fraction: part.fraction, harmless: part.factor.harmlessFraction)
    }
    init(_ part: FoodEntryPart, isToday: Bool) {
        factor = part.factor; points = part.change; isFull = part.wasFull
        let full = part.wasFull ? (isToday ? "für heute voll" : "schon voll") : nil
        let notes = [full, part.isEstimated ? "geschätzt" : nil].compactMap { $0 }
        note = notes.isEmpty ? nil : notes.joined(separator: ", ")
        balken = BestandteilBalken(factor: part.factor, before: part.fractionBefore, fraction: part.fraction, harmless: part.factor.harmlessFraction)
    }

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.m))
        layout {
            ZeichenReihe(alignment: .center) { Text(factor.emoji).font(.title3).lineLimit(1) } content: {
                VStack(alignment: .leading, spacing: 1) {
                    Text.ganz(factor.name, isNarrow: true).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    if let note { Text.ganz(note).font(.footnote).foregroundStyle(Theme.textSoft) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.Space.s) {
                balken.frame(width: isLarge ? 110 : 64)
                BestandteilPunkte(factor: factor, points: points).frame(minWidth: isLarge ? nil : figureWidth, alignment: .trailing)
                if hasArrow { Image(systemName: "arrow.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textFaint) }
            }
        }
        .padding(.vertical, isLarge ? Theme.Space.s : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["\(factor.name): \(factor.spoken(points: points, isFull: isFull))", note].compactMap { $0 }.joined(separator: ", "))
    }
}

/// „+5,5“, „−0,4“, „+0“ oder „−0“.
struct BestandteilPunkte: View {
    let factor: FoodFactor, points: Double
    var isFull = false
    private var color: Color { points >= 0.05 ? Theme.good : points <= -0.05 ? Theme.attention : Theme.textSoft }
    var body: some View {
        Text.ganz(factor.text(points: points), spoken: factor.spoken(points: points, isFull: isFull))
            .font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(color).fixedSize()
    }
}

/// „Was zum Score zählt“: sechs Zeilen, die übrigen zum Aufklappen.
struct ErnaehrungBestandteile: View {
    let parts: [FoodScorePart]
    let open: (FoodScorePart) -> Void
    private static let few = 6
    @State private var isExpanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shown: [FoodScorePart] { isExpanded ? parts : Array(parts.prefix(Self.few)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            ForEach(shown) { part in
                Button { open(part) } label: { BestandteilZeile(part).rowCard() }.buttonStyle(.card).accessibilityHint("Zeigt Menge und Einträge")
            }
            if parts.count > Self.few {
                Button {
                    withAnimation(reduceMotion ? nil : .smooth) { isExpanded.toggle() }
                } label: {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.body.weight(.semibold)).foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity).rowCard()
                }
                .buttonStyle(.card).accessibilityLabel(isExpanded ? "Weniger Bestandteile" : "Alle Bestandteile")
            }
            if shown.contains(where: { $0.factor.harmlessFraction > 0 }) { BestandteilLegende(showsBefore: false) }
        }
    }
}

/// Was die Zeichen im Balken bedeuten.
struct BestandteilLegende: View {
    let showsBefore: Bool
    var showsHarmless = true

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            if showsBefore { line("schon davor gegessen") { Capsule().fill(Theme.textSoft.opacity(0.45)).frame(width: 20, height: 6) } }
            if showsHarmless { line("bis hierhin unbedenklich") { HStack(spacing: 0) { Capsule().fill(Theme.textSoft).frame(width: 18, height: 6); UnbedenklichMarke() } } }
        }
        .padding(.horizontal, Theme.Space.s)
    }

    private func line(_ text: String, @ViewBuilder sign: () -> some View) -> some View {
        ZeichenReihe(alignment: .center, spacing: Theme.Space.s, icon: sign) { Text.ganz(text).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) }
            .accessibilityHidden(true)
    }
}

/// Ein Bestandteil einzeln: Menge, Regel und welche Einträge beigetragen haben.
struct ErnaehrungBestandteilBlatt: View {
    let part: FoodScorePart, meals: [MealEntry], entries: [UUID: FoodEntryScore]

    private var sources: [(meal: MealEntry, part: FoodEntryPart)] {
        meals.compactMap { meal in entries[meal.id]?.parts.first { $0.factor == part.factor }.map { (meal: meal, part: $0) } }
    }

    var body: some View {
        CompactSheet(part.name) {
            VStack(alignment: .leading, spacing: Theme.Space.l) {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    HStack(alignment: .firstTextBaseline) {
                        Text.ganz(part.amountText).scaledFigure(26).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: Theme.Space.s)
                        BestandteilPunkte(factor: part.factor, points: part.points)
                    }
                    BestandteilBalken(factor: part.factor, before: 0, fraction: part.fraction, harmless: part.factor.harmlessFraction)
                    if part.factor.harmlessFraction > 0 { BestandteilLegende(showsBefore: false).padding(.horizontal, -Theme.Space.s) }
                }
                .glassCard()
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    paragraph(part.rule).frame(maxWidth: .infinity, alignment: .leading)
                    InfoButton(part.name, paragraphs: part.factor.background)
                }
                if part.isEstimated { paragraph("Ein Teil davon ist geschätzt, etwa am Namen erkannt oder aus dem Gesamtzucker abgeleitet.") }
                if part.isPartial { paragraph("Bei mindestens einem Eintrag fehlt die Angabe. Sie zählt nicht als 0 und bringt keine Punkte.") }
                if !sources.isEmpty { list }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text.ganz(text).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.s)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ForEach(sources, id: \.meal.id) { source in
                HStack(spacing: Theme.Space.m) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text.ganz(source.meal.food.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                        Text.ganz("\(Format.clock(source.meal.date)) · \(part.factor.text(amount: source.part.amount))\(source.part.isEstimated ? ", geschätzt" : "")")
                            .font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft)
                    }
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    BestandteilPunkte(factor: part.factor, points: source.part.change, isFull: source.part.wasFull)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .glassCard()
    }
}

/// Im Blatt eines Eintrags: was er verändert hat, Bestandteil für Bestandteil, und was dazu fehlt.
struct ErnaehrungEintragPunkte: View {
    let entry: FoodEntryScore, isToday: Bool

    var body: some View {
        Section {
            HStack { Text.ganz("Punkte").foregroundStyle(Theme.textSoft); Spacer(); ErnaehrungPunkte(value: entry.points, sign: entry.sign) }
            ForEach(entry.shownParts) { part in BestandteilZeile(part, isToday: isToday) }
            if entry.shownParts.contains(where: { $0.fractionBefore > 0 }) || hasFreeRange {
                BestandteilLegende(showsBefore: entry.shownParts.contains { $0.fractionBefore > 0 }, showsHarmless: hasFreeRange).padding(.horizontal, -Theme.Space.s)
            }
            ForEach(notes, id: \.self) { (note: String) in Text.ganz(note).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) }
        } header: { Text("Essen-Score").lineLimit(1) }
    }

    private var hasFreeRange: Bool { entry.shownParts.contains { $0.factor.harmlessFraction > 0 } }

    private var notes: [String] {
        var notes: [String] = []
        if let reason = entry.reason { notes.append("\(reason.text(isToday: isToday)).") }
        if entry.lacksGroup, entry.reason != .noGroup { notes.append("Zu den übrigen Bestandteilen gibt es keine Angabe.") }
        if entry.lacksGroup { notes.append("Du kannst unter „Zählt als“ selbst wählen, was es ist.") }
        // Was der Grund oder die fehlende Gruppe schon sagt, steht nicht noch einmal da.
        let missing = FoodFactor.allCases.filter { entry.missing.contains($0) && entry.reason != .missing($0) && (entry.basis != .unknown || [.salt, .saturatedFat].contains($0)) }
        if !missing.isEmpty { notes.append("Keine Angabe zu: \(missing.map(\.name).joined(separator: ", ")).") }
        switch entry.basis {
        case .name: notes.append("Was darin steckt, ist am Namen erkannt.")
        case .category: notes.append("Was darin steckt, stammt aus der Kategorie bei Open Food Facts.")
        case .manual: notes.append("Wofür es zählt, hast du selbst gewählt.")
        case .ingredients: notes.append("Aus den Zutaten berechnet.")
        case .table, .unknown: break
        }
        return notes
    }
}
