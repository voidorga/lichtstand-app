import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

struct EnergieView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DetailPage(title: "Energie", look: .glow(Theme.energy), about: [
            "Stell dir einen Vorrat vor: Schlaf und ruhige Phasen füllen ihn, Bewegung und Anspannung leeren ihn.",
            "Die durchgezogene Kurve beruht auf deinen Messungen. Der gestrichelte Teil schätzt, wie der Tag ohne weiteres Training ausklingt.",
            "Geladen und verbraucht zählen ab Mitternacht.",
            "Es ist eine Rechengröße für deine Tagesplanung, keine gemessene Energie in Kalorien.",
        ]) {
            if let energy = model.selected?.energy {
                hero(energy)
                EnergyCurve(energy: energy, day: model.selectedDay)
                balance(energy)
            } else {
                EmptyNote(symbol: "bolt", title: "Keine Energiekurve", text: "Sie beginnt mit einer aufgezeichneten Nacht. Trage deine Apple Watch im Schlaf und am Tag.")
            }
            TwoWeekSection(title: "Beim Aufwachen, 14 Tage", ramp: .energy, metric: .energy) { $0.energy?.atWake }
        }
    }

    private func hero(_ energy: EnergyReport) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text.ganz(Format.number(energy.current)).scaledFigure(44, relativeTo: .largeTitle).foregroundStyle(Theme.text).contentTransition(.numericText())
                Text("von 100").font(.headline).foregroundStyle(Theme.text)
            }
            TickBar(energy.current / 100, height: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Theme.Space.s)
        .accessibilityElement(children: .combine)
    }

    /// Ganze Punkte, die sich nachrechnen lassen: Start + geladen − verbraucht = Stand.
    private func balance(_ energy: EnergyReport) -> some View {
        let balance = energy.balance
        return CardSection(title: "So setzt sich der Wert zusammen") {
            TileGrid {
                StatTile("Um Mitternacht", value: "\(balance.start)")
                StatTile("Geladen", value: Self.change(balance.charged, sign: "+"))
                StatTile("Verbraucht", value: Self.change(balance.drained, sign: "−"))
                StatTile(model.selectedDay == .today ? "Jetzt" : "Am Tagesende", value: "\(balance.current)")
            }
        }
    }

    private static func change(_ points: Int, sign: String) -> String { points == 0 ? "0" : "\(sign)\(points)" }
}

private struct EnergyCurve: View {
    let energy: EnergyReport, day: DayKey
    @State private var selection: Date?

    private var isForecast: Bool {
        guard let selection, let last = energy.curve.last, !energy.forecast.isEmpty else { return false }
        return selection > last.date
    }

    var body: some View {
        CardSection(title: "Verlauf des Tages") {
            if energy.curve.count < 2 {
                Text.ganz("Die Kurve erscheint, sobald nach dem Aufwachen etwas Zeit vergangen ist.").font(.subheadline).foregroundStyle(Theme.textSoft)
            } else {
                chart.padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
            }
        }
    }

    private var point: ScrubPoint? {
        guard let selection, let sample = (isForecast ? energy.forecast : energy.curve).nearest(to: selection) else { return nil }
        guard abs(sample.date.timeIntervalSince(selection)) <= 1800 else { return .missing(at: selection, caption: Format.clock(selection), value: "Kein Wert") }
        return ScrubPoint(x: sample.date, y: sample.value, value: Format.number(sample.value), caption: "\(isForecast ? "Schätzung, " : "")\(Format.clock(sample.date))", color: Theme.energy)
    }

    private var chart: some View {
        Chart { EnergyMarks(report: energy, lineWidth: 3) }
        .chartYScale(domain: 0...100)
        .hourAxis(day.interval).valueAxis([0, 50, 100])
        .frame(height: 210)
        .scrub($selection, at: point, asPicture: true)
        #if DEBUG
        .onAppear { if Pruefansicht.showsScrub { selection = energy.curve[energy.curve.count / 2].date } }
        #endif
        .chartSummary("Energie im Tagesverlauf, beim Aufwachen \(Format.number(energy.atWake)), zuletzt \(Format.number(energy.current))")
    }
}
