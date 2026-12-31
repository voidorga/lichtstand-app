import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI

/// Verlauf eines Werts über 1, 3, 6 oder 12 Monate.
struct VerlaufView: View {
    enum Span: Int, CaseIterable, Identifiable {
        case month = 30, quarter = 91, half = 182, year = 365
        var id: Int { rawValue }
        var label: String { switch self { case .month: "1 Monat"; case .quarter: "3 Monate"; case .half: "6 Monate"; case .year: "12 Monate" } }
    }

    let metric: TrendMetric
    @Environment(AppModel.self) private var model
    @State private var span: Span = .month
    @State private var showsInfo = false
    @State private var enters = false

    init(metric: TrendMetric) { self.metric = metric }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) { content }.padding(Theme.Space.l)
        }
        .unterLeisteAusblenden().pageBackground(metric.color)
        .navigationTitle(metric.shortName).navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Erklärung", systemImage: "info") { showsInfo = true } } }
        .haptic(.tap, trigger: showsInfo) { _, new in new }
        .haptic(.tap, trigger: enters) { _, new in new }
        .sheet(isPresented: $showsInfo) { VerlaufErklaerung(metric: metric, basis: model.output.basis) }
        .sheet(isPresented: $enters) { if let kind = metric.bodyKind { KoerperwertEintrag([kind]) } }
        .refreshable { await model.refresh() }
    }

    @ViewBuilder private var content: some View {
        let series = TrendSeries(metric, days: span.rawValue, withEstimates: true, model: model)
        if model.hasFailed, series.points.isEmpty {
            LoadFailureNote()
        } else if series.points.isEmpty, model.isRefreshing {
            ProgressView(ganz: "Daten werden geladen").foregroundStyle(Theme.textSoft).frame(maxWidth: .infinity, minHeight: 240)
        } else if let last = series.points.last {
            LoadFailureNote()
            VerlaufDiagramm(metric: metric, series: series, last: last, range: metric.usualRange(on: last.day, model: model), span: $span)
            VerlaufKennzahlen(metric: metric, series: series)
            own
            note
        } else {
            PillPicker(Span.allCases, selection: $span) { $0.label }
            EmptyNote(symbol: metric.symbol, title: "Keine Werte in diesem Zeitraum", text: metric.missingHint(model.healthSource))
            own
        }
    }

    /// Was sich selbst eintragen lässt, geht auch von hier.
    @ViewBuilder private var own: some View {
        if let kind = metric.bodyKind {
            VStack(spacing: Theme.Space.s) {
                Button(ganz: "Eintragen", systemImage: "plus") { enters = true }.buttonStyle(.glass).controlSize(.large).frame(maxWidth: .infinity)
                NavigationLink { KoerperwerteView(kind: kind) } label: { LinkText("Eigene Einträge").tapArea(isWide: true) }.buttonStyle(.tap)
            }
        }
    }

    /// Nur der medizinische Hinweis steht offen da, alles andere erklärt das „i“.
    @ViewBuilder private var note: some View {
        if let medical = metric.medicalNote {
            Text.ganz(medical).font(.footnote).foregroundStyle(Theme.textFaint).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Theme.Space.xs)
        }
    }
}

/// Was der Wert bedeutet und woher der Bereich kommt.
private struct VerlaufErklaerung: View {
    let metric: TrendMetric, basis: NightBasis
    @Environment(AppModel.self) private var model

    var body: some View {
        CompactSheet(metric.shortName) { VStack(alignment: .leading, spacing: Theme.Space.l) {
            part(metric.name, metric.explanation(basis))
            if let medical = metric.medicalNote { part("Keine Bewertung", medical) } else if metric != .sleepAccount {
                part("Üblicher Bereich", "Die farbige Fläche zeigt, wo deine Werte in den 60 Tagen davor meistens lagen. Sie entsteht ab fünf Werten und vergleicht dich nur mit dir selbst.")
            }
            part("7-Tage-Mittel", "Der Schnitt aus dem Tag und den sechs davor. Ab drei Monaten folgt ihm die Linie, damit einzelne Ausreißer nicht ablenken.")
            part("Zum Zeitraum davor", "Dein Durchschnitt im Vergleich zum gleich langen Zeitraum direkt davor.")
            if metric.needsFullDay { part("Heute", "Der heutige Tag läuft noch und zählt erst ab morgen mit.") }
            // Der Vergleich über 12 Monate braucht auch das Jahr davor.
            if model.data.settings.historyDays < 2 * VerlaufView.Span.year.rawValue {
                part("Gelesene Tage", "Lichtstand liest zurzeit \(model.data.settings.historyDays) Tage aus Apple Health. Für längere Vergleiche kannst du in den Einstellungen mehr wählen.")
            }
        }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Theme.Space.s) }
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text.ganz(title).font(.headline).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Text.ganz(text).font(.subheadline).lineSpacing(3).foregroundStyle(Theme.textSoft)
        }
    }
}

/// Großer Wert, Zeitraum und Diagramm mit Auswahl per Finger. Eigene Ansicht, damit das Ziehen nur sie neu zeichnet.
private struct VerlaufDiagramm: View {
    let metric: TrendMetric, series: TrendSeries, last: TrendPoint, range: ClosedRange<Double>?
    @Binding var span: VerlaufView.Span
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var touched: Date?
    @State private var measure = MeanMeasure()

    private var selected: TrendPoint? {
        guard let touched else { return nil }
        return series.points.min { abs($0.date.timeIntervalSince(touched)) < abs($1.date.timeIntervalSince(touched)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            header
            PillPicker(VerlaufView.Span.allCases, selection: $span) { $0.label }
            chart.frame(height: 250).padding(.top, ScrubPoint.labelRoom - Theme.Space.m)
            legend
        }
        .onChange(of: span) { touched = nil }
    }

    // MARK: Kopf

    private var header: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Space.s)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: Theme.Space.m))
        let point = selected ?? last
        return layout {
            figure(point).frame(maxWidth: .infinity, alignment: .leading)
            side(point)
        }
    }

    private func figure(_ point: TrendPoint) -> some View {
        let shown = metric.parts(point.value, lower: point.lower)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text.ganz(shown.figure).scaledFigure(32, relativeTo: .largeTitle).foregroundStyle(Theme.text)
                if let unit = shown.unit { Text.ganz(unit).font(.title3.weight(.semibold)).foregroundStyle(Theme.textSoft) }
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            Text.ganz(dayText(point.day) + (point.isEstimated ? ", \(Ring.mark)" : "")).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft)
        }
        .accessibilityElement(children: .combine)
    }

    /// Rechts die Einordnung. Beim Ziehen steht dort das Mittel des gewählten Tags.
    @ViewBuilder private func side(_ point: TrendPoint) -> some View {
        if selected != nil {
            sideText(point.isAverageEstimated ? "7-Tage-Mittel, \(Ring.mark)" : "7-Tage-Mittel", metric.text(point.average, lower: point.lowerAverage))
        } else if let range, !point.isEstimated {
            let place = metric.standing(point.value, in: range)
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                StandingLabel(place.text, place.standing)
                Text.ganz("\(metric.parts(range.lowerBound, lower: nil).figure) bis \(metric.text(range.upperBound))").font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func sideText(_ title: String, _ value: String) -> some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            Text.ganz(value).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.text)
            Text.ganz(title).font(.footnote.weight(.medium)).foregroundStyle(Theme.textSoft)
        }
        .accessibilityElement(children: .combine)
    }

    private func dayText(_ day: DayKey) -> String { day == .today ? "Heute, \(KoerperText.date(day))" : KoerperText.weekdayDate(day) }

    // MARK: Diagramm

    private var bounds: ClosedRange<Double> {
        let low = min(series.points.compactMap(\.lower).min() ?? series.lowest?.value ?? 0, range?.lowerBound ?? .infinity, metric == .sleepAccount ? 0 : .infinity)
        let high = max(series.highest?.value ?? 1, range?.upperBound ?? 0, metric == .sleepAccount ? 0 : -.infinity)
        let room = max((high - low) * 0.12, metric.noticeableDifference)
        return (low >= 0 ? max(0, low - room) : low - room)...(high + room)
    }

    private var scale: AxisScale { metric.axisScale(bounds) }

    /// Der ganze gewählte Zeitraum, auch wenn am Anfang Werte fehlen. Mittag, weil die Punkte dort stehen.
    private var period: ClosedRange<Date> {
        let end = metric.needsFullDay ? DayKey.today.adding(-1) : DayKey.today
        let noon: TimeInterval = 43_200
        return end.adding(1 - span.rawValue).start().addingTimeInterval(noon)...end.start().addingTimeInterval(noon)
    }

    /// Der Blutdruck hat zwei Kurven, dafür keine Durchschnittslinie.
    private var hasPair: Bool { series.lowerMean != nil }
    /// Ein Monat zeigt jeden Tag, längere Zeiträume das 7-Tage-Mittel mit blassen Tageswerten dahinter.
    private var showsDays: Bool { span == .month }

    private func tone(_ value: Double) -> Color { metric.tone(value) }

    private var scrubbed: ScrubPoint? {
        selected.map { ScrubPoint(x: $0.date, y: $0.value, lower: $0.lower, value: metric.text($0.value, lower: $0.lower), caption: KoerperText.shortDate($0.day) + ($0.isEstimated ? ", \(Ring.mark)" : ""), color: tone($0.value), lowerColor: Theme.sleep) }
    }

    private var chart: some View {
        Chart {
            bandMark
            if metric == .sleepAccount { RuleMark(y: .value("Null", 0.0)).foregroundStyle(Theme.textSoft).lineStyle(StrokeStyle(lineWidth: 1.2)) }
            if hasPair { curve(\.lower, \.lowerAverage, soft: \.isLowerEstimated, name: "Unterer Wert") { _ in Theme.sleep } }
            curve(\.shownValue, \.shownAverage, soft: showsDays ? \.isEstimated : \.isAverageEstimated, name: "Wert") { tone($0) }
            meanMark
            endMark
        }
        .chartYScale(domain: bounds)
        .dateAxis(period)
        .measuresMean(mean.map { shortMean($0) }, $measure)
        .chartYAxis {
            AxisMarks(position: .trailing, values: scale.values) { value in
                AxisGridLine().foregroundStyle(Theme.line)
                AxisValueLabel {
                    if let number = value.as(Double.self) { Text.ganz(metric.axisText(number, scale)).foregroundStyle(Theme.textFaint) }
                }
            }
        }
        .chartLegend(.hidden)
        .scrub($touched, at: scrubbed)
        .accessibilityLabel("Verlauf \(metric.name), \(span.label)")
        .accessibilityValue(spokenSummary)
    }

    @ChartContentBuilder private var bandMark: some ChartContent {
        if let range {
            RectangleMark(xStart: .value("Von", period.lowerBound), xEnd: .value("Bis", period.upperBound),
                          yStart: .value("Unten", range.lowerBound), yEnd: .value("Oben", range.upperBound))
                .foregroundStyle(metric.color.opacity(0.12))
        }
    }

    @ChartContentBuilder
    private func curve(_ day: KeyPath<TrendPoint, Double?>, _ average: KeyPath<TrendPoint, Double?>, soft: KeyPath<TrendPoint, Bool>, name: String, tone: @escaping (Double) -> Color) -> some ChartContent {
        let line: KeyPath<TrendPoint, Double?> = showsDays ? day : average
        if !showsDays { ForEach(marks(day)) { mark in PointMark(x: .value("Tag", mark.date), y: .value(name, mark.value)).symbolSize(8).foregroundStyle(tone(mark.value).opacity(mark.isEstimated ? 0.2 : 0.38)) } }
        let shown: [Mark] = marks(line, soft)
        ForEach(ScoreReading.stretches(shown.map(\.isEstimated))) { (stretch: ScoreReading.Stretch) in
            let part: [Mark] = Array(shown[stretch.range]), style: LinearGradient = gradient(part, tone)
            ForEach(part) { mark in
                LineMark(x: .value("Tag", mark.date), y: .value(name, mark.value), series: .value("Reihe", "\(name) \(stretch.id)"))
                    .lineStyle(StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round, dash: EstimateKey.dash(stretch.isEstimated))).foregroundStyle(style)
                    .opacity(EstimateKey.fade(stretch.isEstimated))
            }
        }
        if showsDays {
            ForEach(marks(day)) { mark in
                PointMark(x: .value("Tag", mark.date), y: .value(name, mark.value)).symbol { HohlerPunkt(color: tone(mark.value).opacity(EstimateKey.fade(mark.isEstimated))) }
            }
        }
    }

    /// Der Verlauf gehört zur Höhe des Stücks, deshalb bekommt jedes seinen eigenen.
    private func gradient(_ part: [Mark], _ tone: (Double) -> Color) -> LinearGradient {
        let low: Double = part.map(\.value).min() ?? 0, high: Double = part.map(\.value).max() ?? 0
        return LinearGradient(colors: (0...24).map { tone(low + (high - low) * Double($0) / 24) }, startPoint: .bottom, endPoint: .top)
    }

    private struct Mark: Identifiable { let date: Date, value: Double, isEstimated: Bool; var id: Date { date } }
    private func marks(_ path: KeyPath<TrendPoint, Double?>, _ soft: KeyPath<TrendPoint, Bool> = \.isEstimated) -> [Mark] {
        series.points.compactMap { point in point[keyPath: path].map { Mark(date: point.date, value: $0, isEstimated: point[keyPath: soft]) } }
    }

    private var mean: Double? { hasPair ? nil : series.mean }
    /// In der Kapsel ist für „geschätzt“ kein Platz, dort steht „~“.
    private func shortMean(_ mean: Double) -> String { ScoreReading(mean, isEstimated: series.isMeanEstimated).short(metric.text(mean)) }

    /// Ist im Diagramm kein Platz, bleibt die Linie. Die Zahl steht immer unter dem Diagramm in den Kennzahlen.
    private func meanPlace(_ mean: Double) -> MeanPlace {
        func samples(_ marks: [Mark]) -> [MeanMeasure.Sample] { marks.map { .init(date: $0.date, value: $0.value) } }
        let line: KeyPath<TrendPoint, Double?> = showsDays ? \.shownValue : \.shownAverage
        return measure.place(mean, in: period, bounds, isLarge: typeSize.isAccessibilitySize, points: samples(marks(\.shownValue)), curves: [samples(marks(line))])
    }

    @ChartContentBuilder private var meanMark: some ChartContent {
        if let mean {
            RuleMark(y: .value("Durchschnitt", mean))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3])).foregroundStyle(tone(mean))
                .meanCapsule(selected == nil ? meanPlace(mean).spot : nil, shortMean(mean), tone(mean))
        }
    }

    @ChartContentBuilder private var endMark: some ChartContent {
        let value = showsDays ? last.value : last.average, isSoft = showsDays ? last.isEstimated : last.isAverageEstimated
        PointMark(x: .value("Tag", last.date), y: .value("Letzter Wert", value)).symbolSize(110).foregroundStyle(Theme.text)
        PointMark(x: .value("Tag", last.date), y: .value("Letzter Wert", value)).symbolSize(54).foregroundStyle(tone(value).opacity(EstimateKey.fade(isSoft)))
    }

    private var spokenSummary: String {
        guard let mean = series.mean, let low = series.lowest, let high = series.highest else { return "keine Werte" }
        func said(_ point: TrendPoint) -> String { ScoreReading(point.value, isEstimated: point.isEstimated).full(metric.text(point.value, lower: point.lower)) }
        let count = series.points.filter(\.isEstimated).count
        return "Durchschnitt \(ScoreReading(mean, isEstimated: series.isMeanEstimated).full(metric.text(mean, lower: series.lowerMean))), niedrigster Wert \(said(low)), höchster Wert \(said(high))"
            + (count > 0 ? ", \(count) von \(series.points.count) Tagen geschätzt" : "")
    }

    // MARK: Legende

    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.l) { legendItems }
            VStack(alignment: .leading, spacing: Theme.Space.xs) { legendItems }
        }
        .font(.caption).foregroundStyle(Theme.textSoft).accessibilityHidden(true)
    }

    @ViewBuilder private var legendItems: some View {
        let kind = showsDays ? "Tageswert" : "7-Tage-Mittel"
        key(metric == .sleepAccount ? tone(last.value) : metric.color, hasPair ? "Systolisch, \(kind)" : kind)
        if hasPair { key(Theme.sleep, "Diastolisch, \(kind)") }
        if range != nil { HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(metric.color.opacity(0.25)).frame(width: 16, height: 10); Text.ganz("Üblicher Bereich") } }
        if series.hasEstimates(showsMeans: !showsDays) { EstimateKey() }
    }
    private func key(_ color: Color, _ text: String) -> some View { HStack(spacing: 6) { Capsule().fill(color).frame(width: 16, height: 3); Text.ganz(text) } }
}

private extension TrendPoint {
    /// Dieselbe Kurvenfunktion zeichnet Pflichtwerte und den unteren Blutdruckwert.
    var shownValue: Double? { value }
    var shownAverage: Double? { average }
    var isLowerEstimated: Bool { false }
}

/// Punkt mit dunkler Mitte auf der Linie.
struct HohlerPunkt: View {
    let color: Color
    var body: some View { Circle().fill(Theme.page).overlay { Circle().strokeBorder(color, lineWidth: 1.8) }.frame(width: 7.5, height: 7.5) }
}

private struct VerlaufKennzahlen: View {
    let metric: TrendMetric, series: TrendSeries

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            row(series.isMeanEstimated ? "Durchschnitt, \(Ring.mark)" : "Durchschnitt", series.mean.map { metric.text($0, lower: series.lowerMean) } ?? "–")
            Divider().overlay(Theme.line)
            changeRow
            Divider().overlay(Theme.line)
            extremes
        }
        .glassCard()
    }

    private func row(_ label: String, _ value: String, detail: String? = nil, color: Color = Theme.text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ValueLine(label, value, color: color).font(.subheadline.weight(.medium))
            if let detail { Text.ganz(detail).font(.footnote).foregroundStyle(Theme.textFaint) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var changeRow: some View {
        if let change = series.change, let before = series.previousMean {
            let small = !metric.isNoticeable(max(abs(change), abs(series.lowerChange ?? 0)), from: before)
            row("Zum Zeitraum davor", small ? "unverändert" : metric.differenceText(change, lower: series.lowerChange),
                detail: small ? nil : judgement(change), color: small ? Theme.text : changeColor(change))
        } else {
            row("Zum Zeitraum davor", series.isMeanEstimated ? "zu wenige sichere Werte" : "zu wenige Werte")
        }
    }

    private func isBetter(_ change: Double) -> Bool? {
        switch metric.direction { case .higher: change > 0; case .lower: change < 0; case .none: nil }
    }
    /// Das Wort zur Farbe.
    private func judgement(_ change: Double) -> String? { isBetter(change).map { $0 ? "günstiger" : "ungünstiger" } }
    private func changeColor(_ change: Double) -> Color { isBetter(change).map { $0 ? Theme.good : Theme.attention } ?? Theme.text }

    private func day(_ point: TrendPoint) -> String { KoerperText.date(point.day) + (point.isEstimated ? ", \(Ring.mark)" : "") }
    @ViewBuilder private var extremes: some View {
        if let high = series.highest, let low = series.lowest {
            switch metric.direction {
            case .higher: row("Bestwert", metric.text(high.value), detail: day(high))
            case .lower: row("Bestwert", metric.text(low.value), detail: day(low))
            case .none:
                row("Höchster Wert", metric.text(high.value, lower: high.lower), detail: day(high))
                Divider().overlay(Theme.line)
                row("Tiefster Wert", metric.text(low.value, lower: low.lower), detail: day(low))
            }
        }
    }
}
