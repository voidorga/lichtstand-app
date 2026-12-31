import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

struct StressView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DetailPage(title: "Stress", look: .peaks(tone), about: [
            "Gemeint ist körperliche Anspannung, abgelesen an Puls und Herzfrequenzvariabilität. Über deine Gefühle sagt der Wert nichts aus.",
            "Auch Kaffee, Hitze, eine Mahlzeit oder Vorfreude können ihn heben.",
            "Die Kurve läuft auch durch Schlaf, Training und Zeiten mit viel Bewegung, dort farbig markiert. In den Zahlen unter „Im Alltag“ zählen diese Zeiten nicht mit, weil der Puls dort aus anderen Gründen anders ist.",
            "Gestrichelt ist die Kurve, wo deine Uhr nicht gemessen hat. Dort gibt es keinen Wert. Null dagegen ist ein echter Wert: Dein Körper war ganz ruhig.",
            "Wichtiger als einzelne Spitzen ist, ob dein Körper zwischendurch wieder zur Ruhe kommt.",
        ]) {
            if let stress = model.selected?.stress {
                hero(stress)
                StressNumbers(stress: stress)
                if let course = model.selected?.stressCourse { StressCurve(course: course, day: model.selectedDay) }
                StressZones(stress: stress)
            } else {
                EmptyNote(symbol: "waveform.path.ecg", title: "Kein Stresswert", text: waitsForToday ? "Für heute gibt es noch keine ruhige Pulsmessung. Der Wert erscheint, sobald deine Apple Watch im Alltag gemessen hat." : "Dafür braucht Lichtstand Pulsmessungen über den Tag sowie zwei Nächte und zwei Tage zum Vergleich. Trage deine Apple Watch auch im Alltag.")
                if let course = model.selected?.stressCourse { StressCurve(course: course, day: model.selectedDay) }
            }
            TwoWeekSection(title: "Tagesmittel, 14 Tage", ramp: .stress, metric: .stress, grows: true) { $0.stress?.average }
        }
    }

    /// Die Seite trägt die Farbe des Werts, von oben bis unten.
    private var tone: Color { model.selected?.stress.map { Ramp.stress.color(at: $0.shown / 100) } ?? Ramp.stress.color(at: 0) }

    /// Ohne frische Messung steht hier das Tagesmittel statt eines veralteten Werts.
    private func hero(_ stress: StressReport) -> some View {
        let value = stress.shown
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
        CardSection(title: "Im Alltag") { numbers }
    }

    private var numbers: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.l)) : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Space.m))
        return layout {
            number("Höchster", stress.highest, time(of: stress.curve.max { $0.value < $1.value }))
            number("Tiefster", stress.lowest, time(of: stress.curve.min { $0.value < $1.value }))
            number("Schnitt", stress.average, nil)
        }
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

private extension StressCourse.Event {
    var name: String {
        switch kind { case .sleep: "Schlaf"; case .nap: "Nickerchen"; case .workout(let sport): sport.name; case .walking: "Viel Bewegung" }
    }
    var symbol: String {
        switch kind { case .sleep, .nap: "moon.fill"; case .workout(let sport): sport.trainingSymbol; case .walking: "figure.walk" }
    }
    var color: Color {
        switch kind { case .sleep, .nap: Theme.sleep; case .workout: Theme.load; case .walking: Theme.textSoft }
    }
    var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// Verlauf des ganzen Tages in den Farben der Höhe. Schlaf, Training und Bewegung liegen farbig dahinter, Zeiten ohne Messung sind nur gestrichelt verbunden.
private struct StressCurve: View {
    let course: StressCourse, day: DayKey
    @Environment(AppModel.self) private var model
    @State private var selection: Date?

    private struct Run: Identifiable { let id: Int, samples: [Sample] }
    private struct Placed: Identifiable { let id: StressCourse.Event, x: CGFloat }

    var body: some View {
        CardSection(title: "Verlauf des Tages") {
            chart.padding(.top, ScrubPoint.labelRoom - Theme.Space.l)
        }
    }

    private var chart: some View {
        let runs = course.runs.enumerated().map { Run(id: $0.offset, samples: $0.element) }
        let bridges = course.bridges.enumerated().map { Run(id: $0.offset, samples: $0.element) }
        return Chart {
            ForEach(course.events) { (event: StressCourse.Event) in band(event) }
            ForEach(runs) { (run: Run) in area(run) }
            ForEach(bridges) { (run: Run) in bridge(run) }
            ForEach(runs) { (run: Run) in line(run) }
        }
        .chartYScale(domain: -4...100)
        .hourAxis(day.interval).valueAxis([0, 25, 50, 75, 100])
        .frame(height: 230)
        .chartOverlay { (proxy: ChartProxy) in
            GeometryReader { (geo: GeometryProxy) in
                if let anchor = proxy.plotFrame { symbols(proxy, plot: geo[anchor]).opacity(selection == nil ? 1 : 0) }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        }
        .scrub($selection, at: point, asPicture: true)
        #if DEBUG
        .onAppear { if Pruefansicht.showsScrub { selection = course.points.max { $0.value < $1.value }?.date } }
        #endif
        .chartSummary(summary)
    }

    private var summary: String {
        let highest = course.points.map(\.value).max() ?? 0, lowest = course.points.map(\.value).min() ?? 0
        var events = course.events.map { "\($0.name) ab \(Format.clock($0.start))" }
        events += course.bridges.compactMap { $0.first }.map { "nicht gemessen ab \(Format.clock($0.date.addingTimeInterval(StressReport.step)))" }
        return "Stress im Tagesverlauf, höchster Wert \(Format.number(highest)), tiefster \(Format.number(lowest))" + (events.isEmpty ? "" : ". Dabei: " + events.joined(separator: ", "))
    }

    /// Farbiger Bereich mit einem Balken an der oberen Kante.
    @ChartContentBuilder private func band(_ event: StressCourse.Event) -> some ChartContent {
        RectangleMark(xStart: .value("Von", event.start), xEnd: .value("Bis", event.end), yStart: .value("Unten", -4.0), yEnd: .value("Oben", 100.0))
            .foregroundStyle(event.color.opacity(0.15))
        RectangleMark(xStart: .value("Von", event.start), xEnd: .value("Bis", event.end), yStart: .value("Unten", 98.6), yEnd: .value("Oben", 100.0))
            .foregroundStyle(event.color)
    }

    /// Zeichen über den Bereichen. Wird es eng, gehen Schlaf und Training vor.
    private func symbols(_ proxy: ChartProxy, plot: CGRect) -> some View {
        let ranked = course.events.filter { $0.kind != .walking } + course.events.filter { $0.kind == .walking }
        var placed: [Placed] = []
        for event in ranked {
            guard let place = proxy.position(forX: event.middle) else { continue }
            let x = min(max(place, 10), plot.width - 10)
            guard !placed.contains(where: { abs($0.x - x) < 20 }) else { continue }
            placed.append(Placed(id: event, x: x))
        }
        return ZStack(alignment: .topLeading) {
            ForEach(placed) { (item: Placed) in
                Image(systemName: item.id.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(item.id.color)
                    .frame(width: 20, height: 20).position(x: plot.minX + item.x, y: plot.minY - 13)
            }
        }
    }

    @ChartContentBuilder private func area(_ run: Run) -> some ChartContent {
        ForEach(run.samples, id: \.date) { (s: Sample) in
            AreaMark(x: .value("Zeit", s.date), yStart: .value("Unten", -4.0), yEnd: .value("Stress", s.value), series: .value("Stück", "\(run.id)"))
                .foregroundStyle(Self.fill).alignsMarkStylesWithPlotArea().interpolationMethod(.monotone)
        }
    }

    /// Hier fehlt die Messung: blass gestrichelt vom letzten Wert zum nächsten.
    @ChartContentBuilder private func bridge(_ run: Run) -> some ChartContent {
        ForEach(run.samples, id: \.date) { (s: Sample) in
            LineMark(x: .value("Zeit", s.date), y: .value("Stress", s.value), series: .value("Stück", "ohne Messung \(run.id)"))
                .foregroundStyle(Theme.textFaint).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
        }
    }

    @ChartContentBuilder private func line(_ run: Run) -> some ChartContent {
        if run.samples.count == 1, let only = run.samples.first {
            PointMark(x: .value("Zeit", only.date), y: .value("Stress", only.value)).foregroundStyle(Ramp.stress.color(at: only.value / 100)).symbolSize(26)
        } else {
            ForEach(run.samples, id: \.date) { (s: Sample) in
                LineMark(x: .value("Zeit", s.date), y: .value("Stress", s.value), series: .value("Stück", "\(run.id)"))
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
        // Uhrzeit und Ereignis gehören zum gezeigten Wert, nicht zur Fingerstelle.
        func caption(_ date: Date, _ event: StressCourse.Event?) -> String { [Format.clock(date), event?.name].compactMap { $0 }.joined(separator: " · ") }
        guard let sample = course.point(at: selection) else {
            return .missing(at: selection, caption: caption(selection, course.event(at: selection)), value: selection > model.clock ? "Kommt noch" : "Nicht gemessen")
        }
        return ScrubPoint(x: sample.date, y: sample.value, value: "\(Format.number(sample.value)), \(StressZone(sample.value).name.lowercased())", caption: caption(sample.date, course.event(of: sample, touchedAt: selection)),
                          color: Ramp.stress.color(at: sample.value / 100))
    }
}

/// Wie lange der Körper in welcher Stufe war.
private struct StressZones: View {
    let stress: StressReport
    var body: some View {
        CardSection(title: "Zeit je Stufe im Alltag") {
            SplitRows(items: StressZone.allCases.reversed().map { (zone: StressZone) in
                let minutes = stress.minutes(in: zone)
                return SplitRows.Item(id: zone.name, amount: minutes, color: zone.color, detail: HeuteText.compactDuration(minutes))
            }, isReversed: true)
        }
    }
}
