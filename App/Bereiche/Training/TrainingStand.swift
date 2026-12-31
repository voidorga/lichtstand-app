import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Fitness gegen Ermüdung und Verteilung der Intensität, unten in der Trainingsbelastung.
struct TrainingStandKarte: View {
    let report: TrainingStatusReport
    @State private var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 0) {
                Text.ganz("Trainingsstand").massSchrift(17, .semibold).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                InfoButton("Trainingsstand", "Fitness ist deine Last der letzten 42 Tage, Ermüdung die der letzten 7. Ein Verhältnis von 1 heißt: so viel wie gewohnt. Liegt es deutlich darüber, steigerst du dich schneller, als dein Körper es kennt.")
                Spacer(minLength: 0)
            }
            .padding(.leading, 4)
            curves(report).fitnessCard()
            if report.focusLow + report.focusHigh + report.focusAnaerobic > 0 {
                NavigationLink { TrainingAusdauerView() } label: { focus(report).fitnessCard() }.buttonStyle(.card)
            }
        }
    }

    private func curves(_ report: TrainingStatusReport) -> some View {
        let isTooMuch = report.phase == .overreaching, ratio = report.ratio.map { Format.number($0, digits: 2) } ?? "–"
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: 14) {
                TrainingSymbol(report.phase.trainingSymbol, color: isTooMuch ? Theme.attention : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz(report.phase.trainingName).font(.headline).foregroundStyle(isTooMuch ? Theme.attention : Theme.text)
                    Text.ganz(report.headline).font(.footnote).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            TrainingWerte(values: [TrainingWerte.Wert("Fitness", Format.number(report.fitness), unit: "Pkt."), TrainingWerte.Wert("Ermüdung", Format.number(report.fatigue), unit: "Pkt."),
                                   TrainingWerte.Wert("Verhältnis", ratio)])
                .accessibilityElement(children: .combine)
            chart(report).padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
            legends { legend("Fitness", Theme.accent); legend("Ermüdung", Theme.load) }.accessibilityHidden(true)
        }
    }

    /// Nebeneinander, in sehr großer Schrift untereinander.
    private var legends: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(spacing: Theme.Space.l))
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 6) { Circle().fill(color).frame(width: 9, height: 9); Text.ganz(name).font(.footnote).foregroundStyle(Theme.textSoft) }
    }

    /// Beide Kurven haben dieselben Tage. Die Namen stehen in der Legende, sonst wäre der Wert in großer Schrift breiter als das Diagramm.
    private func point(_ fitness: [Sample], _ fatigue: [Sample]) -> ScrubPoint? {
        guard let fit = fitness.nearest(to: selection), let tired = fatigue.nearest(to: fit.date) else { return nil }
        return ScrubPoint(x: fit.date, y: fit.value, lower: tired.value, value: "\(Format.number(fit.value)) / \(Format.number(tired.value)) Pkt.",
                          caption: TrainingText.shortDate(fit.date), color: Theme.accent, lowerColor: Theme.load)
    }

    private func chart(_ report: TrainingStatusReport) -> some View {
        let from = DayKey.today.adding(-90).start(), until = max(report.fitnessCurve.last?.date ?? from, DayKey.today.start())
        let fitness = report.fitnessCurve.filter { $0.date >= from }, fatigue = report.fatigueCurve.filter { $0.date >= from }
        return Chart {
            ForEach(fitness, id: \.date) { sample in line(sample, series: "Fitness") }
            ForEach(fatigue, id: \.date) { sample in line(sample, series: "Ermüdung") }
        }
        .chartForegroundStyleScale(["Fitness": Theme.accent, "Ermüdung": Theme.load])
        .chartLegend(.hidden)
        .dateAxis(from...until).trainingValueAxis()
        .frame(height: 190)
        .scrub($selection, at: point(fitness, fatigue), asPicture: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fitness und Ermüdung der letzten 90 Tage")
        .accessibilityValue("Fitness von \(Int(fitness.first?.value ?? 0)) auf \(Int(report.fitness)), Ermüdung zuletzt \(Int(report.fatigue))")
    }

    private func line(_ sample: Sample, series: String) -> some ChartContent {
        LineMark(x: .value("Tag", sample.date), y: .value("Punkte", sample.value), series: .value("Reihe", series))
            .foregroundStyle(by: .value("Reihe", series)).interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
    }

    // MARK: Intensität

    private struct Share: Identifiable {
        let name: String, note: String, value: Double, color: Color
        var id: String { name }
    }

    private func focus(_ report: TrainingStatusReport) -> some View {
        let shares = [Share(name: "Locker", note: "bis Zone 2", value: report.focusLow, color: Theme.zone(1)), Share(name: "Zügig bis hart", note: "Zone 3 und 4", value: report.focusHigh, color: Theme.zone(2)),
                      Share(name: "Maximal", note: "Zone 5", value: report.focusAnaerobic, color: Theme.zone(4))]
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text.ganz("Ausdauer nach Intensität").font(.headline).foregroundStyle(Theme.text)
                    Text.ganz("Letzte 28 Tage").font(.footnote).foregroundStyle(Theme.textSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                TrainingPfeil()
            }
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(shares.filter { $0.value > 0.005 }) { share in Capsule().fill(share.color).frame(width: max(8, (geo.size.width - 6) * share.value)) }
                }
            }
            .frame(height: 12).clipShape(.capsule).accessibilityHidden(true)
            ForEach(shares) { share in
                HStack(spacing: Theme.Space.s) {
                    Circle().fill(share.color).frame(width: 9, height: 9).accessibilityHidden(true)
                    Text.ganz(share.name).foregroundStyle(Theme.text)
                    Text.ganz(share.note).font(.footnote).foregroundStyle(Theme.textFaint)
                    Spacer(minLength: Theme.Space.s)
                    Text.ganz(Format.percent(share.value)).fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.text)
                }
                .font(.subheadline).accessibilityElement(children: .combine)
            }
        }
    }
}
