import LichtstandKit
import LichtstandUI
import SwiftUI

// Karten der Ernährungsseite: Ziele, Nährwerte, Energiebilanz und was den Essen-Score ausmacht.

/// Protein, Kohlenhydrate oder Fett mit Menge, Ziel und Anteil an den Kalorien.
struct ErnaehrungMakro: Identifiable {
    let name: String, grams: Double, goal: Double, share: Double?, color: Color
    var id: String { name }

    /// Dieselbe Reihenfolge wie auf der Prüfseite. Anteile gerechnet mit 9 kcal je Gramm Fett und 4 kcal je Gramm Kohlenhydrate und Protein.
    static func all(_ report: NutritionReport) -> [ErnaehrungMakro] {
        let eaten = report.totals, goal = report.goal
        let energy = eaten.fat * 9 + eaten.carbs * 4 + eaten.protein * 4
        func share(_ kcal: Double) -> Double? { energy > 0 ? kcal / energy : nil }
        return [
            ErnaehrungMakro(name: "Protein", grams: eaten.protein, goal: goal.protein, share: share(eaten.protein * 4), color: Theme.protein),
            ErnaehrungMakro(name: "Kohlenhydrate", grams: eaten.carbs, goal: goal.carbs, share: share(eaten.carbs * 4), color: Theme.carbs),
            ErnaehrungMakro(name: "Fett", grams: eaten.fat, goal: goal.fat, share: share(eaten.fat * 9), color: Theme.fat)
        ]
    }
    var progress: Double { goal > 0 ? grams / goal : 0 }
}

/// Was heute noch offen ist, als Zahl, Ring und je Makro.
struct ErnaehrungUebersicht: View {
    let report: NutritionReport
    @ScaledMetric private var ringSize = 72.0
    @Environment(\.dynamicTypeSize) private var typeSize

    private var eaten: Double { report.totals.kcal }
    private var goal: Double { report.goal.kcal }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: Theme.Space.m) {
                calories
                Spacer(minLength: 0)
                MiniRing(goal > 0 ? eaten / goal : 0, color: Theme.nutrition, lineWidth: 9).frame(width: min(ringSize, 110), height: min(ringSize, 110))
            }
            tiles
        }
        .glassCard()
    }

    private var calories: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Kalorien").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text.ganz(eaten <= goal ? "noch" : "über Ziel").font(.body.weight(.medium)).foregroundStyle(Theme.textSoft)
                Text.ganz(Format.number(abs(goal - eaten))).scaledFigure(32).foregroundStyle(Theme.text)
                Text("kcal").font(.body.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            .lineLimit(1).minimumScaleFactor(0.5)
            Text.ganz("\(Format.number(eaten)) von \(Format.number(goal)) kcal gegessen").font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft)
        }
        .accessibilityElement(children: .combine)
    }

    private var tiles: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.s))
        return layout { ForEach(ErnaehrungMakro.all(report)) { macro in tile(macro) } }
    }

    private func tile(_ macro: ErnaehrungMakro) -> some View {
        let left = macro.goal - macro.grams
        return VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(macro.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7)
            HStack(spacing: Theme.Space.xs) {
                Text("\(Format.number(abs(left))) g").font(.headline.monospacedDigit()).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                MiniRing(macro.progress, color: macro.color, lineWidth: 4).frame(width: 20, height: 20)
            }
            Text.ganz(left >= 0 ? "übrig" : "über Ziel").font(.caption).foregroundStyle(Theme.textSoft)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardStrong, in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Makros als Punktmatrix. In Gramm zeigt sie den Stand zum Tagesziel, in Prozent den Anteil an den Kalorien.
struct ErnaehrungNaehrwerte: View {
    private enum Unit: String, CaseIterable { case gram = "g", percent = "%" }

    let report: NutritionReport
    let open: () -> Void
    @State private var unit = Unit.percent
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header
            columns
        }
        .glassCard()
        .haptic(.select, trigger: unit)
    }

    private var header: some View {
        HStack(spacing: Theme.Space.s) {
            Text("Nährwerte").font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            InfoButton("Nährwerte", "„%“ zeigt, welchen Anteil Protein, Kohlenhydrate und Fett an deinen Kalorien haben.", "„g“ zeigt den Stand zu deinem Tagesziel.", "Ein Punkt entspricht 1 %.").padding(.leading, -Theme.Space.m)
            Spacer(minLength: 0)
            // Der Umschalter von iOS wächst nicht mit der Schrift, das Menü schon.
            if typeSize.isAccessibilitySize { unitPicker.pickerStyle(.menu).tint(Theme.text) } else { unitPicker.pickerStyle(.segmented).frame(width: 92) }
            Button(action: open) {
                Image(systemName: "arrow.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.textSoft).tapSquare()
            }
            .buttonStyle(.card).padding(.trailing, -Theme.Space.m).accessibilityLabel("Alle Nährwerte")
        }
        .padding(.vertical, -Theme.Space.s)
    }

    private var unitPicker: some View {
        Picker("Einheit", selection: $unit) {
            Text("g").tag(Unit.gram).accessibilityLabel("Gramm")
            Text("%").tag(Unit.percent).accessibilityLabel("Prozent")
        }
        .labelsHidden()
    }

    private var columns: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        return layout { ForEach(ErnaehrungMakro.all(report)) { macro in column(macro) } }
    }

    private func column(_ macro: ErnaehrungMakro) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Punktmatrix(fraction: unit == .percent ? macro.share ?? 0 : macro.progress, color: macro.color)
                .frame(maxWidth: 130).padding(.bottom, Theme.Space.s)
            Text.ganz(value(macro)).font(.headline.monospacedDigit()).foregroundStyle(Theme.text)
            if unit == .gram { Text.ganz("von \(Format.number(macro.goal)) g").font(.caption.monospacedDigit()).foregroundStyle(Theme.textSoft) }
            Text.ganz(macro.name).font(.footnote.weight(.semibold)).foregroundStyle(macro.color)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func value(_ macro: ErnaehrungMakro) -> String {
        unit == .gram ? "\(Format.number(macro.grams)) g" : macro.share.map(Format.percent) ?? "–"
    }
}

/// Hundert Punkte, von unten gefüllt.
private struct Punktmatrix: View {
    let fraction: Double, color: Color

    var body: some View {
        let filled = Int((min(max(fraction, 0), 1) * 100).rounded())
        Canvas { context, size in
            let step = size.width / 10, dot = step * 0.66
            for index in 0..<100 {
                let x = CGFloat(index % 10) * step + (step - dot) / 2, y = size.height - CGFloat(index / 10 + 1) * step + (step - dot) / 2
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: dot, height: dot)), with: .color(index < filled ? color : color.opacity(0.13)))
            }
        }
        .aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}

/// Gegessen minus verbraucht auf einer Skala von −500 bis 500 kcal.
struct ErnaehrungBilanz: View {
    let eaten: Double, burned: Double, isToday: Bool

    private var net: Double { eaten - burned }
    private var word: String { net < 0 ? "Defizit" : net > 0 ? "Überschuss" : "Ausgeglichen" }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .bottom) { balance; Spacer(minLength: Theme.Space.m); sources }
                VStack(alignment: .leading, spacing: Theme.Space.s) { balance; sources }
            }
            RampBar(place: (net + 500) / 1000, ramp: .balance)
            scale
        }
        .glassCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Energiebilanz\(isToday ? " bisher" : "")")
        .accessibilityValue("\(Format.signed(net, digits: 0)) kcal, \(word). Verbraucht \(Format.number(burned)), gegessen \(Format.number(eaten)) kcal")
    }

    private var balance: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text.ganz(Format.signed(net, digits: 0)).scaledFigure(23).foregroundStyle(Theme.text)
                Text("kcal").font(.body.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            Text.ganz("\(word)\(isToday ? " bisher" : "")").font(.footnote).foregroundStyle(Theme.textSoft)
        }
    }

    private var sources: some View {
        HStack(spacing: Theme.Space.m) {
            source("flame.fill", burned, Theme.load)
            source("fork.knife", eaten, Theme.nutrition)
        }
    }
    private func source(_ symbol: String, _ value: Double, _ color: Color) -> some View {
        HStack(spacing: 4) { Image(systemName: symbol).imageScale(.small); Text.ganz(Format.number(value)).monospacedDigit() }
            .font(.subheadline.weight(.semibold)).foregroundStyle(color).fixedSize()
    }

    private var scale: some View {
        HStack(spacing: 0) {
            ForEach(["−500", "−250", "0", "250", "500"], id: \.self) { mark in
                Text(mark).font(.caption2.monospacedDigit()).foregroundStyle(Theme.textFaint).lineLimit(1).minimumScaleFactor(0.6)
                if mark != "500" { Spacer(minLength: 0) }
            }
        }
    }
}

/// Ein Bestandteil des Essen-Scores als Kachel: Ring, Punkte und was dahintersteht. Beim Essen gibt es keine Warnfarben.
struct ErnaehrungBeitrag: View {
    let part: ScorePart, points: Int
    private var most: String { Format.number(part.weight * 100) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                IconRing(Self.symbol(part.id), color: Theme.nutrition, fraction: min(max(part.points / 100, 0), 1)).frame(width: 46, height: 46)
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text.ganz("\(points)").scaledFigure(26).foregroundStyle(Theme.text)
                    Text.ganz("von \(most)").font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text.ganz(part.name, isNarrow: true).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                Text.ganz(part.valueText, isNarrow: true).font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 14, radius: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(part.name): \(points) von \(most) Punkten, \(part.valueText)")
    }

    private static func symbol(_ id: String) -> String {
        switch id { case "protein": "fish.fill"; case "fiber": "leaf.fill"; case "sugar": "cube.fill"; case "saturatedFat": "drop.fill"; case "salt": "circle.grid.3x3.fill"; default: "fork.knife" }
    }
}

/// Alle Nährwerte des Tages mit ihren Zielen.
struct ErnaehrungWerteBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let report: NutritionReport

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    more("Protein", \.protein, Theme.protein)
                    more("Kohlenhydrate", \.carbs, Theme.carbs)
                    more("Fett", \.fat, Theme.fat)
                    more("Ballaststoffe", \.fiber, Theme.good)
                    Divider().overlay(Theme.line)
                    more("Zucker", \.sugar, Theme.carbs, isLimit: true)
                    more("Gesättigte Fette", \.saturatedFat, Theme.fat, isLimit: true)
                    more("Salz", \.salt, Theme.textSoft, isLimit: true)
                }
                .glassCard()
                .padding(Theme.Space.l)
            }
            .pageBackground(Theme.nutrition)
            .navigationTitle("Nährwerte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { InfoButton("Nährwerte", "„–“ heißt, dass kein Eintrag diesen Wert angibt.", "„mindestens“ heißt, dass er bei einem Eintrag fehlt.", isInBar: true) }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
    }

    private func more(_ name: String, _ path: KeyPath<Nutrients, Double>, _ color: Color, isLimit: Bool = false) -> some View {
        let value = report.totals.known(path), goal = report.goal[keyPath: path], digits = path == \Nutrients.salt ? 1 : 0
        return VStack(alignment: .leading, spacing: 6) {
            ValueLine(name, "\(report.totals.amount(path, digits: digits)) \(isLimit ? "von höchstens" : "von") \(Format.number(goal, digits: digits)) g")
            LevelBar(value: goal > 0 ? (value ?? 0) / goal : 0, color: color)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Woraus sich der Essen-Score zusammensetzt.
struct ErnaehrungScoreBlatt: View {
    @Environment(\.dismiss) private var dismiss
    let report: NutritionReport

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Space.xl) {
                    ScoreRing(value: report.qualityScore, ramp: .nutrition).frame(width: 150, height: 150).accessibilityLabel("Essen-Score")
                    VStack(alignment: .leading, spacing: Theme.Space.l) {
                        ForEach(report.parts) { part in ScorePartRow(Self.neutral(part), color: Theme.nutrition) }
                    }
                    .glassCard()
                    VStack(alignment: .leading, spacing: Theme.Space.m) {
                        ForEach(Self.about, id: \.self) { (text: String) in Text.ganz(text).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Theme.Space.l)
            }
            .pageBackground(Theme.nutrition)
            .navigationTitle("Essen-Score")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
    }

    static let about = [
        "Jeder Tag bekommt seinen eigenen Score, sobald etwa ein Drittel deines Kalorienziels eingetragen ist.",
        "Er beginnt bei \(NutritionReport.scoreBase) Punkten. Am Eintrag steht, um wie viel er ihn verändert hat, der Uhrzeit nach.",
        "Protein und Ballaststoffe heben ihn. Viel Zucker, gesättigte Fette und Salz senken ihn.",
        "Die Punkte vergleichen immer mit dem, was du davor gegessen hast. Nach einem sehr guten Frühstück kann auch Obst den Score leicht senken.",
        "Weniger vom Gleichen macht ihn nicht besser. Ob es genug war, zählt mit.",
        "Fehlt bei einem Eintrag eine Angabe, zählt sie nicht als 0.",
    ]

    /// Beim Essen keine Warnfarben.
    private static func neutral(_ part: ScorePart) -> ScorePart {
        var copy = part
        if copy.standing == .attention { copy.standing = .okay }
        return copy
    }
}
