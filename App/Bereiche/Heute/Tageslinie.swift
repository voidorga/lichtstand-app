import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ein Wert je Tag samt persönlichem Bereich, fertig für `DayLine`. Der letzte Punkt ist der gewählte Tag.
struct DaySeries {
    struct Point: Identifiable {
        let day: DayKey, value: Double?, band: ClosedRange<Double>?
        var id: DayKey { day }
        /// Mittag, damit Punkte mittig über ihrem Tag stehen.
        var date: Date { day.start().addingTimeInterval(43_200) }
    }
    struct Known: Identifiable { let day: DayKey, date: Date, value: Double; var id: DayKey { day } }

    let points: [Point]
    /// Mittel der gezeigten Tage. Wächst der Wert über den Tag, zählt der laufende Tag nicht mit.
    let average: Double?

    var known: [Known] { points.compactMap { (p: Point) -> Known? in p.value.map { Known(day: p.day, date: p.date, value: $0) } } }
    var count: Int { points.filter { $0.value != nil }.count }

    func point(at date: Date?) -> Point? {
        guard let date else { return nil }
        // Am rechten Rand des Diagramms beginnt schon der nächste Tag.
        let key = min(DayKey(date), points.last?.day ?? DayKey(date))
        return points.first { $0.day == key }
    }

    /// So viele Tage davor bestimmen den üblichen Bereich, wie bei den Vitalwerten.
    static let window = 60

    /// Üblicher Bereich aus früheren Tagen: Mittel ± 1,5 Streuungen, ab 5 Werten. `limit` ist das Ende der Skala.
    static func usual(_ values: [Double], limit: Double? = nil) -> ClosedRange<Double>? {
        guard values.count >= 5 else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count - 1)
        let spread = 1.5 * variance.squareRoot()
        let low = max(0, mean - spread), high = min(limit ?? .infinity, mean + spread)
        return high > low ? low...high : nil
    }

    /// Passende Skala für Werte ohne feste Grenzen.
    func bounds(fromZero: Bool) -> ClosedRange<Double> {
        let bands = points.compactMap(\.band)
        let all = known.map(\.value) + bands.map(\.lowerBound) + bands.map(\.upperBound)
        guard let low = all.min(), let high = all.max(), high > 0 else { return 0...1 }
        let room = max((high - low) * 0.12, high * 0.02)
        return (fromZero ? 0 : max(0, low - room))...(high + room)
    }

    /// Zwei bis vier glatte Marken.
    static func marks(_ bounds: ClosedRange<Double>) -> [Double] {
        let raw = (bounds.upperBound - bounds.lowerBound) / 3
        guard raw > 0 else { return [] }
        let power = pow(10, floor(log10(raw)))
        let step = [1.0, 2.0, 5.0, 10.0].map { $0 * power }.first { $0 >= raw } ?? raw
        let first = (bounds.lowerBound / step).rounded(.up) * step
        return Array(stride(from: first, through: bounds.upperBound, by: step))
    }
}

extension AppModel {
    /// Die letzten `count` Tage bis zum gewählten. Ohne `band` entsteht der Bereich aus den 60 Tagen davor.
    func series(_ count: Int = 14, grows: Bool = false, value: (DayKey) -> Double?, band: ((DayKey) -> ClosedRange<Double>?)? = nil) -> DaySeries {
        let window = DaySeries.window, history = (0..<(count + (band == nil ? window : 0))).reversed().map { (offset: Int) -> DayValue in
            let day = selectedDay.adding(-offset)
            return DayValue(day: day, value: value(day))
        }
        let points = ((history.count - count)..<history.count).map { (index: Int) -> DaySeries.Point in
            let item = history[index], range: ClosedRange<Double>?
            if let band { range = band(item.day) } else { range = DaySeries.usual(history[(index - window)..<index].compactMap(\.value)) }
            return DaySeries.Point(day: item.day, value: item.value, band: range)
        }
        let settled = points.filter { !(grows && $0.day == .today) }.compactMap(\.value)
        return DaySeries(points: points, average: settled.isEmpty ? nil : settled.reduce(0, +) / Double(settled.count))
    }
}

/// Linie im Farbverlauf mit Punkten, Bereich als Band und gestricheltem Durchschnitt.
struct DayLine: View {
    let name: String, series: DaySeries, ramp: Ramp
    var bounds: ClosedRange<Double> = 0...100
    var marks: [Double] = [0, 50, 100]
    /// Fläche hinter dem Diagramm, füllt die hohlen Punkte.
    var surface = Theme.card
    var height: CGFloat = 170
    /// Nennt den Durchschnitt über dem Diagramm, wenn darin kein Platz ist, und hält dort den Platz für den Wert beim Streichen frei. Nur nötig, wo ihn die Seite nicht ohnehin nennt.
    var namesMean = false
    /// Fläche unter der Linie, größere Punkte, Farbe nach dem Wert auf 0 bis 100 und `scrub` statt der Auswahl von iOS, damit die Karte darunter antippbar bleibt.
    var isRich = false
    /// `false` für Werte ohne Skala von 0 bis 100, etwa Schritte: Dann gehört die Farbe zur Höhe im Diagramm.
    var isPercent = true
    let text: (Double) -> String
    @Binding var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var measure = MeanMeasure()

    private var mean: Double? { series.count > 2 ? series.average : nil }

    private var picked: DaySeries.Known? {
        let known = series.known
        guard let point = series.point(at: selection) else { return known.last }
        return known.first { $0.day == point.day }
    }
    private func tone(_ value: Double) -> Color {
        isRich && isPercent ? ramp.color(at: value / 100) : ramp.color(at: (value - bounds.lowerBound) / max(bounds.upperBound - bounds.lowerBound, 0.001))
    }
    /// Von unten nach oben über die ganze Höhe des Diagramms, `fade` macht ihn unten durchsichtig.
    private func gradient(fade: Bool = false) -> LinearGradient {
        let stops = (0...12).map { (step: Int) -> Gradient.Stop in
            let place = Double(step) / 12, color = tone(bounds.lowerBound + (bounds.upperBound - bounds.lowerBound) * place)
            return Gradient.Stop(color: fade ? color.opacity(0.04 + 0.4 * place) : color, location: place)
        }
        return LinearGradient(stops: stops, startPoint: .bottom, endPoint: .top)
    }
    private var domain: ClosedRange<Date> {
        let first = series.points.first?.day ?? .today, last = series.points.last?.day ?? .today
        return first.start()...last.adding(1).start()
    }

    var body: some View {
        let known = series.known, pick = picked, samples = known.map { MeanMeasure.Sample(date: $0.date, value: $0.value) }
        let place = mean.map { measure.place($0, in: domain, bounds, isLarge: typeSize.isAccessibilitySize, points: samples, curves: [samples]) } ?? .unknown
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if namesMean { caption(place == .caption ? mean : nil) }
            chart(known, pick, selection == nil ? place.spot : nil)
        }
    }

    /// Steht dort, wo beim Streichen der Wert erscheint, und macht ihm so lange Platz.
    private func caption(_ mean: Double?) -> some View {
        ZStack(alignment: .leading) {
            Color.clear.frame(height: ScrubPoint.labelRoom - Theme.Space.s)
            if let mean { Text.ganz("Durchschnitt \(text(mean))").font(.footnote.monospacedDigit()).foregroundStyle(Theme.textSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .opacity(selection == nil ? 1 : 0)
    }

    private func chart(_ known: [DaySeries.Known], _ pick: DaySeries.Known?, _ spot: LabelSpot?) -> some View {
        Chart {
            band
            if isRich { area(known) }
            if !isRich, selection != nil, let pick {
                RuleMark(x: .value("Auswahl", pick.date)).foregroundStyle(Theme.textFaint).lineStyle(StrokeStyle(lineWidth: 1))
            }
            averageLine
            line(known)
            dots(known.filter { $0.day != pick?.day || isRich && selection != nil })
            if let pick, !isRich || selection == nil { bigDot(pick) }
            averageLabel(spot)
        }
        .chartYScale(domain: bounds)
        .dayAxis(domain, every: 4).valueAxis(marks)
        .measuresMean(mean.map(text), $measure)
        .frame(height: height)
        .daySelection($selection, at: isRich ? touched : nil, scrubs: isRich, day: series.point(at: selection)?.day)
        .chartSummary("\(name), \(known.count) von \(series.points.count) Tagen mit Werten\(series.average.map { ", Durchschnitt \(text($0))" } ?? "")")
    }

    /// Was am Finger steht: der Tag mit seinem Wert oder eine Lücke.
    private var touched: ScrubPoint? {
        guard let point = series.point(at: selection) else { return nil }
        let caption = HeuteText.shortDay(point.date)
        guard let value = point.value else { return .missing(at: point.date, caption: caption, value: "Keine Daten") }
        return ScrubPoint(x: point.date, y: value, value: text(value), caption: caption, color: tone(value))
    }

    @ChartContentBuilder private func area(_ known: [DaySeries.Known]) -> some ChartContent {
        ForEach(known) { (point: DaySeries.Known) in
            AreaMark(x: .value("Tag", point.date), yStart: .value("Boden", bounds.lowerBound), yEnd: .value(name, point.value), series: .value("Reihe", "Wert"))
                .foregroundStyle(gradient(fade: true)).alignsMarkStylesWithPlotArea()
        }
    }

    @ChartContentBuilder private var band: some ChartContent {
        ForEach(series.points) { (point: DaySeries.Point) in
            if let range = point.band {
                AreaMark(x: .value("Tag", point.date), yStart: .value("Von", range.lowerBound), yEnd: .value("Bis", range.upperBound), series: .value("Reihe", "Bereich"))
                    .foregroundStyle(ramp.middle.opacity(0.13)).interpolationMethod(.monotone)
            }
        }
    }

    @ChartContentBuilder private func line(_ known: [DaySeries.Known]) -> some ChartContent {
        ForEach(known) { (point: DaySeries.Known) in
            LineMark(x: .value("Tag", point.date), y: .value(name, point.value))
                .foregroundStyle(gradient())
                .lineStyle(StrokeStyle(lineWidth: isRich ? 3 : 2.4, lineCap: .round, lineJoin: .round))
                .alignsMarkStylesWithPlotArea()
        }
    }

    @ChartContentBuilder private func dots(_ known: [DaySeries.Known]) -> some ChartContent {
        ForEach(known) { (point: DaySeries.Known) in
            PointMark(x: .value("Tag", point.date), y: .value(name, point.value))
                .symbol { Circle().fill(surface).overlay { Circle().strokeBorder(tone(point.value), lineWidth: isRich ? 2.4 : 1.8) }.frame(width: isRich ? 10 : 8, height: isRich ? 10 : 8) }
        }
    }

    private func bigDot(_ point: DaySeries.Known) -> some ChartContent {
        PointMark(x: .value("Tag", point.date), y: .value(name, point.value))
            .symbol { Circle().fill(tone(point.value)).overlay { Circle().strokeBorder(Theme.text, lineWidth: 2) }.frame(width: 13, height: 13) }
    }

    @ChartContentBuilder private var averageLine: some ChartContent {
        if let average = mean {
            RuleMark(y: .value("Durchschnitt", average)).foregroundStyle(tone(average)).lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
        }
    }

    /// Eigene Marke ganz vorn, damit Linie und Punkte die Kapsel nicht schneiden.
    @ChartContentBuilder private func averageLabel(_ spot: LabelSpot?) -> some ChartContent {
        if let average = mean { RuleMark(y: .value("Durchschnitt", average)).foregroundStyle(Color.clear).meanCapsule(spot, text(average), tone(average)) }
    }
}

private extension View {
    /// Auswahl eines Tages: mit `scrub` auf Karten zum Antippen, sonst mit der Auswahl von iOS. Kein `ViewModifier`: Dessen Inhalt lässt sich nicht als Bild zeichnen.
    @ViewBuilder func daySelection(_ selection: Binding<Date?>, at point: ScrubPoint?, scrubs: Bool, day: DayKey?) -> some View {
        if scrubs { scrub(selection, at: point, asPicture: true) } else {
            chartXSelection(value: selection).sensoryFeedback(.selection, trigger: day)
        }
    }
}

/// 14 Tage eines Werts. Antippen öffnet den langen Verlauf, wenn es einen gibt, Streichen zeigt einen einzelnen Tag.
struct TwoWeekSection: View {
    let title: String, ramp: Ramp
    /// Ohne Angabe gibt es keinen langen Verlauf, etwa beim Essen-Score.
    var metric: TrendMetric?
    /// Wächst der Wert über den Tag, zählt der laufende Tag nicht zum Durchschnitt.
    var grows = false
    /// Skala eng um die eigenen Werte statt 0 bis 100. Die Farbe gehört weiter zum Wert selbst.
    var isClose = false
    var text: (Double) -> String = { Format.number($0) }
    let value: (DayReport) -> Double?
    @Environment(AppModel.self) private var model
    @Environment(\.cardSurface) private var surface
    @State private var selection: Date?

    var body: some View {
        // Ohne Band: Der übliche Bereich steht im langen Verlauf.
        let series = model.series(grows: grows, value: { (day: DayKey) in model.report(day).flatMap(value) }, band: { _ in nil })
        VStack(alignment: .leading, spacing: Abstand.header) {
            SectionHeader(title)
            TrendCard(metric: metric) {
                if series.count < 2 {
                    Text.ganz("Ab dem zweiten Tag mit Werten siehst du hier deinen Verlauf.").font(.subheadline).foregroundStyle(Theme.textSoft)
                } else {
                    TrendCardHead(caption: "Durchschnitt", value: series.average.map(text) ?? "–", opens: metric != nil, isHidden: selection != nil)
                    let bounds = isClose ? close(series) : 0...100
                    DayLine(name: title, series: series, ramp: ramp, bounds: bounds, marks: isClose ? DaySeries.marks(bounds) : [0, 50, 100],
                            surface: surface.fill, height: 230, isRich: true, text: text, selection: $selection)
                        #if DEBUG
                        .onAppear { if Pruefansicht.showsScrub { selection = series.known[series.count / 2].date } }
                        #endif
                }
            }
        }
    }

    private func close(_ series: DaySeries) -> ClosedRange<Double> {
        let own = series.bounds(fromZero: false), low = max(0, min(own.lowerBound, own.upperBound - 20))
        return low...max(min(own.upperBound, 100), low + 1)
    }
}

/// Karte mit einem Diagramm, die beim Antippen den langen Verlauf öffnet. Ohne Verlauf bleibt sie eine ruhende Karte.
struct TrendCard<Content: View>: View {
    let metric: TrendMetric?
    @ViewBuilder let content: () -> Content
    var body: some View {
        if let metric {
            NavigationLink { VerlaufView(metric: metric) } label: { card }
                .buttonStyle(.card).accessibilityHint("Öffnet den längeren Verlauf")
        } else { card }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) { content() }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading).glassCard()
    }
}

/// Wert über dem Diagramm einer `TrendCard`, rechts der Pfeil. Beim Streichen macht beides der Anzeige am Finger Platz.
struct TrendCardHead: View {
    let caption: String, value: String
    var color = Theme.text
    var opens = true
    let isHidden: Bool
    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            ChartReadout(caption: caption, value: value, color: color)
            if opens { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textFaint).accessibilityHidden(true) }
        }
        .opacity(isHidden ? 0 : 1).animation(.smooth(duration: 0.15), value: isHidden)
    }
}
