import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

struct StressView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DetailPage(title: "Stress", look: .lake, about: [
            "Gemeint ist körperliche Anspannung, abgelesen an Puls und Herzfrequenzvariabilität. Über deine Gefühle sagt der Wert nichts aus.",
            "Auch Kaffee, Hitze, eine Mahlzeit oder Vorfreude können ihn heben. Schlaf, Training und Zeiten mit viel Bewegung sind ausgelassen, weil der Puls dort aus anderen Gründen anders ist.",
            "Unterbrochen ist die Kurve, wo es keinen Wert gibt. Null dagegen ist ein echter Wert: Dein Körper war ganz ruhig.",
            "Wichtiger als einzelne Spitzen ist, ob dein Körper zwischendurch wieder zur Ruhe kommt.",
        ]) {
            if let stress = model.selected?.stress {
                hero(stress)
                StressNumbers(stress: stress)
                StressCurve(stress: stress, day: model.selectedDay)
                StressZones(stress: stress)
            } else {
                EmptyNote(symbol: "waveform.path.ecg", title: "Kein Stresswert", text: waitsForToday ? "Für heute gibt es noch keine ruhige Pulsmessung. Der Wert erscheint, sobald deine Apple Watch im Alltag gemessen hat." : "Dafür braucht Lichtstand Pulsmessungen über den Tag sowie zwei Nächte und zwei Tage zum Vergleich. Trage deine Apple Watch auch im Alltag.")
            }
            TwoWeekSection(title: "Tagesmittel, 14 Tage", ramp: .stress, metric: .stress, grows: true) { $0.stress?.average }
        }
    }

    /// Ohne frische Messung steht hier das Tagesmittel statt eines veralteten Werts.
    private func hero(_ stress: StressReport) -> some View {
        let value = stress.shown, tone = Ramp.stress.color(at: value / 100)
        return VStack(spacing: Theme.Space.l) {
            TickGauge(value: value, word: StressZone(value).name).frame(width: 190, height: 190)
                .background { Circle().fill(tone.opacity(0.55)).blur(radius: 34).accessibilityHidden(true) }
                .accessibilityLabel(stress.showsAverage ? "Stress, Tagesmittel" : "Stress, jetzt")
            Text.ganz(stamp(stress)).font(.footnote.weight(.medium)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
    private func stamp(_ stress: StressReport) -> String {
        guard !stress.showsAverage, let updated = stress.updated else { return "Mittel des Tages" }
        return "Stand \(Format.clock(updated))"
    }

    /// Heute fehlt nur die Messung, zum Vergleich ist schon genug da.
    private var waitsForToday: Bool {
        model.selectedDay == .today && model.output.days[model.selectedDay.adding(-1)]?.stress != nil
    }
}

extension StressZone {
    var name: String {
        switch self { case .calm: "Sehr niedrig"; case .low: "Niedrig"; case .medium: "Mittel"; case .raised: "Erhöht"; case .high: "Hoch" }
    }
    var color: Color { Ramp.stress.color(at: center / 100) }
}

/// Höchster, tiefster und mittlerer Wert, jeder in der Farbe seiner Höhe. Null steht als „0“ da.
private struct StressNumbers: View {
    let stress: StressReport
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.m))
        layout {
            number("Höchster", stress.highest, time(of: stress.curve.max { $0.value < $1.value }))
            number("Tiefster", stress.lowest, time(of: stress.curve.min { $0.value < $1.value }))
            number("Schnitt", stress.average, nil)
        }
        .glassCard()
    }

    private func time(of sample: Sample?) -> String? { sample.map { Format.clock($0.date) } }

    private func number(_ label: String, _ value: Double, _ time: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text.ganz(label).font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
            Text.ganz(Format.number(value)).scaledFigure(34, relativeTo: .largeTitle).foregroundStyle(Ramp.stress.color(at: value / 100))
            Text.ganz(time ?? "des Tages").font(.footnote.monospacedDigit()).foregroundStyle(Theme.textFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Verlauf des Tages in den Farben der Höhe. Jede Lücke bleibt eine Lücke, Null liegt sichtbar über dem unteren Rand.
private struct StressCurve: View {
    let stress: StressReport, day: DayKey
    @Environment(AppModel.self) private var model
    @State private var selection: Date?

    private struct Run: Identifiable { let id: Int, samples: [Sample] }

    var body: some View {
        CardSection(title: "Verlauf des Tages") {
            chart.padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
        }
    }

    private var chart: some View {
        let runs = stress.runs.enumerated().map { Run(id: $0.offset, samples: $0.element) }
        return Chart {
            gaps
            ForEach(runs) { (run: Run) in area(run) }
            ForEach(runs) { (run: Run) in line(run) }
        }
        .chartYScale(domain: -4...100)
        .hourAxis(day.interval).valueAxis([0, 25, 50, 75, 100])
        .frame(height: 230)
        .scrub($selection, at: point)
        #if DEBUG
        .onAppear { if Pruefansicht.showsScrub { selection = stress.curve.max { $0.value < $1.value }?.date } }
        #endif
        .chartSummary("Stress im Tagesverlauf, höchster Wert \(Format.number(stress.highest)), tiefster \(Format.number(stress.lowest)), im Schnitt \(Format.number(stress.average))")
    }

    @ChartContentBuilder private var gaps: some ChartContent {
        let start = day.interval.lowerBound, end = max(start, min(day.interval.upperBound, model.clock))
        ForEach(stress.gaps(in: start...end), id: \.lowerBound) { (gap: ClosedRange<Date>) in
            RectangleMark(xStart: .value("Von", gap.lowerBound), xEnd: .value("Bis", gap.upperBound), yStart: .value("Unten", -4.0), yEnd: .value("Oben", 100.0))
                .foregroundStyle(Theme.text.opacity(0.035))
        }
    }

    @ChartContentBuilder private func area(_ run: Run) -> some ChartContent {
        ForEach(run.samples, id: \.date) { (s: Sample) in
            AreaMark(x: .value("Zeit", s.date), yStart: .value("Unten", -4.0), yEnd: .value("Stress", s.value), series: .value("Stück", run.id))
                .foregroundStyle(Self.fill).alignsMarkStylesWithPlotArea().interpolationMethod(.monotone)
        }
    }

    @ChartContentBuilder private func line(_ run: Run) -> some ChartContent {
        if run.samples.count == 1, let only = run.samples.first {
            PointMark(x: .value("Zeit", only.date), y: .value("Stress", only.value)).foregroundStyle(Ramp.stress.color(at: only.value / 100)).symbolSize(26)
        } else {
            ForEach(run.samples, id: \.date) { (s: Sample) in
                LineMark(x: .value("Zeit", s.date), y: .value("Stress", s.value), series: .value("Stück", run.id))
                    .foregroundStyle(Ramp.stress.gradient(startPoint: .bottom, endPoint: .top)).alignsMarkStylesWithPlotArea()
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).interpolationMethod(.monotone)
            }
        }
    }

    /// Dieselben Farben wie die Linie, nach unten auslaufend.
    private static let fill = LinearGradient(stops: Ramp.stress.stops.map { Gradient.Stop(color: $0.color.opacity(0.06 + 0.34 * $0.place), location: $0.place) },
                                             startPoint: .bottom, endPoint: .top)

    private var point: ScrubPoint? {
        guard let selection else { return nil }
        guard let sample = stress.sample(at: selection) else { return .missing(at: selection, caption: Format.clock(selection), value: gapText(selection)) }
        return ScrubPoint(x: sample.date, y: sample.value, value: "\(Format.number(sample.value)), \(StressZone(sample.value).name.lowercased())", caption: Format.clock(sample.date),
                          color: Ramp.stress.color(at: sample.value / 100))
    }
    private func gapText(_ date: Date) -> String {
        let nights = [day, day.adding(1)].compactMap { model.record($0)?.sleep } + (model.record(day)?.naps ?? [])
        let days = [day.adding(-1), day], workouts = days.flatMap { model.record($0)?.workouts ?? [] }
        let sessions = model.data.sessions.filter { (session: StrengthSession) in
            session.end != nil && days.contains(DayKey(session.start)) && session.blocks.contains { $0.sets.contains(where: \.done) }
        }
        return switch StressGap(at: date, now: model.clock, sleeps: nights, workouts: workouts, sessions: sessions) {
        case .later: "Kommt noch"
        case .sleep: "Schlaf"
        case .workout: "Training"
        case .unknown: "Kein ruhiger Wert"
        }
    }
}

/// Wie lange der Körper in welcher Stufe war.
private struct StressZones: View {
    let stress: StressReport
    var body: some View {
        CardSection(title: "Zeit je Stufe") {
            SplitRows(items: StressZone.allCases.reversed().map { (zone: StressZone) in
                let minutes = stress.minutes(in: zone)
                return SplitRows.Item(id: zone.name, amount: minutes, color: zone.color, detail: HeuteText.compactDuration(minutes))
            }, isReversed: true)
        }
    }
}
