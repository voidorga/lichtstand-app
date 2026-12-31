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
                Text.ganz("Wie anstrengend war es?").font(.footnote).foregroundStyle(Theme.Fitness.bright).lineLimit(1).minimumScaleFactor(0.7)
                VStack(spacing: 2) {
                    Text(verbatim: isChosen ? "\(level)" : "–").font(.figure(58)).foregroundStyle(isChosen ? Theme.Fitness.workSign : Theme.Uhr.soft).lineLimit(1).minimumScaleFactor(0.5)
                    // Ohne Wahl hält die Zeile nur ihren Platz, sonst spränge die Zahl beim ersten Drehen.
                    Text.ganz(WatchText.effort(level)).font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7).opacity(isChosen ? 1 : 0)
                }
                .contentShape(.rect)
                .onTapGesture { if !isChosen { WKInterfaceDevice.current().play(.click); isChosen = true } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Anstrengung").accessibilityValue(isChosen ? "\(level) von 10, \(WatchText.effort(level))" : "Keine Angabe")
                .accessibilityAdjustableAction { value = min(max(Double(level) + ($0 == .increment ? 1 : -1), 1), 10); isChosen = true }
                HStack(spacing: 4) {
                    ForEach(1..<11, id: \.self) { step in Capsule().fill(isChosen && step <= level ? Theme.strength : Theme.Uhr.open).frame(height: 9) }
                }.padding(.horizontal, 10).padding(.top, 6).accessibilityHidden(true)
                Spacer(minLength: 4)
                UhrKnopf(isChosen ? "Sichern" : "Überspringen", role: isChosen ? .main : .plain) { runner.rate(isChosen ? Double(level) : nil) }.handGestureShortcut(.primaryAction)
            }
            .padding(.horizontal, 6)
            .focusable()
            .focused($hasCrown)
            .digitalCrownRotation($value, from: 1, through: 10, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
            .onChange(of: value) { isChosen = true }
            .onAppear { hasCrown = true }
        }
    }
}

private struct Abschluss: View {
    let summary: TrainingRunner.Summary
    @Environment(TrainingRunner.self) private var runner

    var body: some View {
        UhrSeite(head: .word(summary.waitsForUnlock ? "Geschafft" : "Gesichert", Theme.Fitness.doneText), tone: Theme.good) {
            VStack(alignment: .leading, spacing: 5) {
                VStack(alignment: .leading, spacing: 0) {
                    Text.ganz(summary.title).font(.system(.headline)).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    if summary.waitsForUnlock {
                        line("lock", "Gesichert nach dem Entsperren", Theme.Fitness.bright)
                    } else if summary.hasRecord {
                        line("trophy", "Neuer Rekord", Theme.Fitness.tintText)
                    }
                }.padding(.horizontal, 6)
                Grid(horizontalSpacing: 6, verticalSpacing: 5) {
                    ForEach(rows, id: \.first?.name) { row in
                        GridRow { ForEach(row, id: \.name) { $0.gridCellColumns(row.count == 1 ? 2 : 1) } }
                    }
                }
                Spacer(minLength: 0)
                UhrKnopf("Fertig") { WKInterfaceDevice.current().play(.click); runner.close() }.handGestureShortcut(.primaryAction)
            }.padding(.horizontal, 6)
        }
    }

    private func line(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            Text.ganz(text).font(.system(.footnote, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }.foregroundStyle(color)
    }

    private var rows: [[Kachel]] { stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) } }

    /// Höchstens vier, und nur, was gemessen oder abgehakt ist.
    private var tiles: [Kachel] {
        let reading = summary.reading
        var result = [Kachel(name: "Dauer", value: summary.seconds < 60 ? "\(Int(summary.seconds)) s" : Format.duration(summary.seconds / 60))]
        if let session = summary.strength {
            result.append(Kachel(name: "Sätze", value: "\(session.doneSets)"))
            if session.volumeKg > 0 { result.append(Kachel(name: "Bewegt", value: "\(Format.number(session.volumeKg)) kg")) }
        } else if summary.measuresDistance, let meters = reading.meters {
            result.append(Kachel(name: "Strecke", value: "\(Format.number(meters / 1000, digits: 2)) km"))
        }
        if let average = reading.average { result.append(Kachel(name: "Ø Puls", value: Format.number(average))) }
        if result.count < 4, let kcal = reading.kcal { result.append(Kachel(name: "Aktiv", value: "\(Format.number(kcal)) kcal")) }
        return result
    }
}

private struct Kachel: View {
    let name: String, value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: name).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.Uhr.soft)
            Text(verbatim: value).font(.figure(18)).foregroundStyle(Theme.text)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .padding(.horizontal, 12).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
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
