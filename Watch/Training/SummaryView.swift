import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

/// Nach dem Training: zuerst die Anstrengung, dann das Ergebnis. Gesichert ist es da schon.
struct SummaryView: View {
    let summary: TrainingRunner.Summary
    var body: some View {
        if summary.asksEffort { Anstrengung() } else { Abschluss(summary: summary) }
    }
}

/// Gefühlte Anstrengung von 1 bis 10 mit der Krone. Gewählt ist erst etwas, wenn sich die Krone bewegt hat: Niemand sichert einen Wert, den er nicht
/// gewählt hat. Bis dahin heißt der Knopf „Überspringen“, wie auf dem iPhone.
private struct Anstrengung: View {
    @Environment(TrainingRunner.self) private var runner
    @FocusState private var hasCrown: Bool
    /// Die Krone beginnt in der Mitte der Skala, wie der Bogen auf dem iPhone.
    @State private var value = 6.0
    @State private var isChosen = Anstrengung.startsChosen
    private var level: Int { min(max(Int(value.rounded()), 1), 10) }

    private static var startsChosen: Bool {
        #if DEBUG
        return Pruefansicht.training == .anstrengung
        #else
        return false
        #endif
    }

    var body: some View {
        UhrSeite(head: .word("Geschafft", Theme.Fitness.tintText), tone: Theme.strength) {
            VStack(spacing: 2) {
                Text.ganz("Wie anstrengend war es?").font(.footnote).foregroundStyle(Theme.Fitness.bright).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 2) {
                    Text(verbatim: isChosen ? "\(level)" : "–").font(.figure(58)).foregroundStyle(isChosen ? Theme.Fitness.workSign : Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(minHeight: 40, idealHeight: 40, maxHeight: 70)
                    // Ohne Wahl hält die Zeile nur ihren Platz, sonst spränge die Zahl beim ersten Drehen.
                    Text.ganz(WatchText.effort(level)).font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true).opacity(isChosen ? 1 : 0)
                }
                .layoutPriority(1)
                .contentShape(.rect)
                .onTapGesture { if !isChosen { WKInterfaceDevice.current().play(.click); isChosen = true } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Anstrengung").accessibilityValue(isChosen ? "\(level) von 10, \(WatchText.effort(level))" : "Keine Angabe")
                .accessibilityAdjustableAction { value = min(max(Double(level) + ($0 == .increment ? 1 : -1), 1), 10); isChosen = true }
                HStack(spacing: 4) {
                    ForEach(1..<11, id: \.self) { step in Capsule().fill(isChosen && step <= level ? Theme.strength : Theme.Uhr.open).frame(height: 7) }
                }.padding(.horizontal, 6).padding(.top, 4).accessibilityHidden(true)
                UhrKnopf(isChosen ? "Sichern" : "Überspringen", role: isChosen ? .main : .plain) { runner.rate(isChosen ? Double(level) : nil) }.handGestureShortcut(.primaryAction)
                    .padding(.top, 5).frame(maxHeight: .infinity, alignment: .bottom)
            }
            .padding(.horizontal, 6)
            .focusable()
            .focused($hasCrown)
            .digitalCrownRotation($value, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: value) { isChosen = true }
            .onAppear { hasCrown = true }
            .belowClock()
        }
    }
}

private struct Abschluss: View {
    let summary: TrainingRunner.Summary
    @Environment(TrainingRunner.self) private var runner
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        UhrSeite(head: .word(summary.waitsForUnlock ? "Geschafft" : "Gesichert", Theme.Fitness.doneText), tone: Theme.good) {
            // Name, Zeile, Kacheln und Knopf brauchen zusammen mehr Höhe, als eine kleine Uhr hat. Dort rücken die Kacheln zusammen, und mit großer Schrift rollt die Seite.
            ViewThatFits(in: .vertical) {
                page(.wide)
                page(.narrow)
                page(.smallest)
                Rollfassung { page(typeSize.isAccessibilitySize ? .wide : .smallest) }
            }.belowClock(isFitted: false)
        }
    }

    private func page(_ density: Kachel.Density) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                UhrName(summary.title).accessibilityAddTraits(.isHeader)
                if summary.waitsForUnlock {
                    line("lock", "Sichert beim Entsperren", Theme.Fitness.bright)
                } else if summary.hasRecord {
                    line("trophy", "Neuer Rekord", Theme.Fitness.tintText)
                }
            }.fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            Grid(horizontalSpacing: 6, verticalSpacing: 4) {
                ForEach(rows, id: \.first?.name) { row in
                    GridRow { ForEach(row, id: \.name) { Kachel(name: $0.name, value: $0.value, density: density).gridCellColumns(row.count == 1 ? 2 : 1) } }
                }
            }.fixedSize(horizontal: false, vertical: true)
            UhrKnopf("Fertig") { WKInterfaceDevice.current().play(.click); runner.close() }.handGestureShortcut(.primaryAction).frame(maxHeight: .infinity, alignment: .bottom)
        }.padding(.horizontal, 6)
    }

    private func line(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            Text.ganz(text).font(.system(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }.foregroundStyle(color)
    }

    private var rows: [[Value]] { stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) } }

    private struct Value { let name: String, value: String }
    /// Höchstens vier, und nur, was gemessen oder abgehakt ist.
    private var tiles: [Value] {
        let reading = summary.reading
        var result = [Value(name: "Dauer", value: summary.seconds < 60 ? "\(Int(summary.seconds)) s" : Format.duration(summary.seconds / 60))]
        if let session = summary.strength {
            result.append(Value(name: "Sätze", value: "\(session.doneSets)"))
            if session.volumeKg > 0 { result.append(Value(name: "Bewegt", value: "\(Format.number(session.volumeKg)) kg")) }
        } else if summary.measuresDistance, let meters = reading.meters {
            result.append(Value(name: "Strecke", value: "\(Format.number(meters / 1000, digits: 2)) km"))
        }
        if let average = reading.average { result.append(Value(name: "Ø Puls", value: Format.number(average))) }
        if result.count < 4, let kcal = reading.kcal { result.append(Value(name: "Aktiv", value: "\(Format.number(kcal)) kcal")) }
        return result
    }
}

private struct Kachel: View {
    /// Schriftgröße der Zahl, Rand oben und unten, Abstand der Zeilen.
    struct Density {
        let figure: CGFloat, inset: CGFloat, gap: CGFloat
        static let wide = Density(figure: 18, inset: 5, gap: 0), narrow = Density(figure: 17, inset: 3, gap: -2), smallest = Density(figure: 15, inset: 2, gap: -2)
    }
    let name: String, value: String, density: Density
    var body: some View {
        VStack(alignment: .leading, spacing: density.gap) {
            Text(verbatim: name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Uhr.soft)
            Text(verbatim: value).font(.figure(density.figure)).foregroundStyle(Theme.text)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 12).padding(.vertical, density.inset).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Uhr.field, in: .rect(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Sichern fehlgeschlagen: noch einmal versuchen oder verwerfen.
struct UnsavedView: View {
    let reason: String
    @Environment(TrainingRunner.self) private var runner
    @State private var isAsking = false

    var body: some View {
        UhrRollseite {
            VStack(spacing: Theme.Space.s) {
                WatchNote(symbol: "exclamationmark.triangle.fill", title: "Noch nicht gesichert", text: "Apple Health hat das Training nicht angenommen: \(reason)", color: Theme.attention)
                Button { Task { await runner.retrySaving() } } label: { Text.ganz("Erneut sichern").frame(maxWidth: .infinity) }
                    .mainButton()
                Button { isAsking = true } label: { Text("Verwerfen").frame(maxWidth: .infinity) }.softButton()
            }.padding(.horizontal, Theme.Space.s)
        }
        .background { NightGlow(color: Theme.attention) }
        .confirmationDialog("Training verwerfen?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Verwerfen", role: .destructive) { runner.discard() }
            Button("Behalten", role: .cancel) { isAsking = false }
        } message: { Text("Puls und Zeit gehen verloren.") }
    }
}
