import Charts
import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

// Diagramme der Auswertungen: Balken je Tag, Woche oder Monat, die Kurve der Belastung und der kleine Verlauf einer Übung.

/// Zahl über einem Diagramm, rechts daneben eine zweite Angabe. Solange der Finger streicht, macht sie dem Wert an der Fingerstelle Platz.
struct AuswertungKopf: View {
    let value: String, detail: String, isHidden: Bool
    /// Zum Vorlesen, wo die Kurzform nicht verständlich ist.
    var spoken: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.Space.m))
        layout {
            Text.ganz(value).massSchrift(26, .semibold).foregroundStyle(Theme.text).frame(maxWidth: .infinity, alignment: .leading)
            Text.ganz(detail).massSchrift(14).foregroundStyle(Theme.Fitness.mid).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken ?? "\(value), \(detail)")
        .opacity(isHidden ? 0 : 1)
    }
}

/// Balken für einen Zeitraum. Der höchste ist kräftig, die anderen sind blasser. Leere Tage und Wochen zeigen einen Strich.
struct AuswertungBalken: View {
    let bars: [AnalysisBar], step: AnalysisPeriod.Step, color: Color
    /// Name für VoiceOver, etwa „Kilometer je Woche“.
    let name: String
    /// Kurzer Wert über dem Balken und der ganze mit Einheit beim Streichen.
    let label: (Double) -> String, value: (Double) -> String
    @Binding var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    // Alle Balken stehen gleich weit auseinander, auch Monate mit 28 und 31 Tagen. Die Zeitachse zählt deshalb Balken statt Tage.
    private static let origin = Date(timeIntervalSinceReferenceDate: 0), unit = 86_400.0
    private func middle(_ index: Int) -> Date { Self.origin.addingTimeInterval((Double(index) + 0.5) * Self.unit) }
    private var domain: ClosedRange<Date> {
        let edge = bars.count > 7 ? 0.3 * Self.unit : 0
        return Self.origin.addingTimeInterval(-edge)...Self.origin.addingTimeInterval(Double(max(bars.count, 1)) * Self.unit + edge)
    }
    private var most: Double { bars.map { $0.value }.max() ?? 0 }
    /// Der höchste Balken, bei Gleichstand der letzte.
    private var highest: Int? { most > 0 ? bars.lastIndex { $0.value == most } : nil }
    /// Über den Balken bleibt ein Drittel frei für die Werte.
    private var ceiling: Double { most > 0 ? most * 1.5 : 1 }

    var body: some View {
        Chart {
            RuleMark(y: .value("Null", 0.0)).foregroundStyle(Theme.Analysis.baseline).lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(bars.indices, id: \.self) { (index: Int) in bar(index) }
        }
        .chartYScale(domain: 0...ceiling).chartYAxis(.hidden)
        .markAxis(domain) { isLarge in marks(isLarge: isLarge) }
        .frame(height: typeSize.isAccessibilitySize ? 190 : 168)
        .scrub($selection, at: point, asPicture: true)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(spoken)
    }

    @ChartContentBuilder private func bar(_ index: Int) -> some ChartContent {
        let amount = bars[index].value, height = amount > 0 ? max(amount, ceiling * 0.03) : ceiling * 0.03
        BarMark(x: .value("Zeitraum", middle(index)), y: .value(name, height), width: width)
            .foregroundStyle(color.opacity(index == highest ? 1 : 0.55)).cornerRadius(amount > 0 ? 10 : 2)
            .annotation(position: .top, spacing: 6, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                if isLabelled(index) {
                    Text(amount > 0 ? label(amount) : "–").lineLimit(1).massSchrift(13, .semibold).foregroundStyle(Theme.text)
                        .fixedSize().dynamicTypeSize(...DynamicTypeSize.xLarge).opacity(selection == nil ? 1 : 0)
                }
            }
    }

    private var width: MarkDimension { bars.count > 7 ? .fixed(16) : bars.count > 5 ? .fixed(36) : .fixed(50) }

    /// Bis sieben Balken trägt jeder seinen Wert, darüber nur der höchste. In sehr großer Schrift ist immer nur für einen Platz.
    private func isLabelled(_ index: Int) -> Bool { bars.count <= 7 && !typeSize.isAccessibilitySize ? true : index == highest }

    private func marks(isLarge: Bool) -> [Achsenmarke] {
        guard let last = bars.indices.last else { return [] }
        let shown: [Int]
        if isLarge { shown = last > 0 ? [0, last] : [0] } else {
            let gap = bars.count <= 7 ? 1 : step == .month ? 2 : 4
            shown = Array(stride(from: last, through: 0, by: -gap)).reversed()
        }
        return shown.map { Achsenmarke(date: middle($0), text: short(bars[$0].day)) }
    }

    /// „Mo“, „30.11.“ oder „Dez“.
    private func short(_ day: DayKey) -> String {
        switch step {
        case .day: TrainingText.weekdaysShort[day.trainingWeekday - 1]
        case .week: "\(day.day).\(day.month)."
        case .month: ["Jan", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"][min(max(day.month, 1), 12) - 1]
        }
    }

    private var point: ScrubPoint? {
        guard let selection, !bars.isEmpty else { return nil }
        let index = min(max(Int((selection.timeIntervalSince(Self.origin) / Self.unit).rounded(.down)), 0), bars.count - 1), bar = bars[index]
        return ScrubPoint(x: middle(index), y: bar.value > 0 ? bar.value : nil, value: bar.missing ?? value(bar.value), caption: AuswertungText.caption(bar, step), color: color)
    }

    private var spoken: String {
        let trained = bars.filter { $0.value > 0 || $0.trainings > 0 }
        return trained.isEmpty ? "Kein Training" : trained.map { "\(AuswertungText.caption($0, step)): \($0.missing ?? value($0.value))" }.joined(separator: ", ")
    }
}

/// Belastung der letzten 30 Tage mit dem eigenen Bereich dahinter.
struct AuswertungKurve: View {
    let balance: LoadBalance, color: Color, name: String
    @Binding var selection: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let first = balance.curve.first?.date ?? Date(), last = max(balance.curve.last?.date ?? first, first.addingTimeInterval(1))
        Chart {
            if let range = balance.range {
                RectangleMark(xStart: .value("Von", first), xEnd: .value("Bis", last), yStart: .value("Unten", Double(range.lowerBound)), yEnd: .value("Oben", Double(range.upperBound)))
                    .foregroundStyle(Theme.Analysis.band).cornerRadius(6)
            }
            ForEach(balance.curve, id: \.date) { sample in
                LineMark(x: .value("Tag", sample.date), y: .value("Belastung", sample.value))
                    .foregroundStyle(color).interpolationMethod(.linear).lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            if let end = balance.curve.last {
                PointMark(x: .value("Tag", end.date), y: .value("Belastung", end.value)).symbol {
                    Circle().fill(Theme.text).overlay { Circle().strokeBorder(Theme.card, lineWidth: 3) }.frame(width: 16, height: 16)
                }
            }
        }
        .chartYScale(domain: 0...balance.ceiling)
        .chartYAxis {
            AxisMarks(position: .trailing, values: levels) { value in
                AxisGridLine().foregroundStyle(isEdge(value.as(Double.self)) ? Theme.Fitness.line : Color.clear)
                AxisValueLabel { if let number = value.as(Double.self) { Text(verbatim: Format.number(number)).font(.caption2).foregroundStyle(Theme.Fitness.soft) } }
            }
        }
        .markAxis(first...last) { isLarge in marks(isLarge: isLarge) }
        .frame(height: 172)
        .scrub($selection, at: point, asPicture: true)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(name) in den letzten 30 Tagen, heute \(Format.number(balance.value))").accessibilityValue(spoken)
    }

    private func isEdge(_ value: Double?) -> Bool { value == 0 || value == balance.ceiling }

    /// Null, der eigene Bereich und das obere Ende. Liegen zwei zu dicht, fällt die Grenze des Bereichs weg, sie steht schon über dem Diagramm.
    private var levels: [Double] {
        let gap = balance.ceiling * (typeSize.isAccessibilitySize ? 0.22 : 0.1)
        var shown = [0.0]
        if let range = balance.range {
            for edge in [Double(range.lowerBound), Double(range.upperBound)] where edge - (shown.last ?? 0) >= gap && balance.ceiling - edge >= gap { shown.append(edge) }
        }
        return shown + [balance.ceiling]
    }

    /// „1. Dez.“, „8.“, „15.“, „22.“, „Heute“. Der Monat steht nur, wo er neu ist.
    private func marks(isLarge: Bool) -> [Achsenmarke] {
        let days = balance.curve.map { $0.date }
        guard let last = days.indices.last, last > 0 else { return [] }
        var month = 0, list: [Achsenmarke] = []
        for index in isLarge ? [0] : Array(stride(from: 0, to: last - 3, by: 7)) {
            let key = DayKey(days[index])
            list.append(Achsenmarke(date: days[index], text: key.month == month ? "\(key.day)." : TrainingText.shortDate(days[index])))
            month = key.month
        }
        return list + [Achsenmarke(date: days[last], text: "Heute")]
    }

    private var point: ScrubPoint? {
        balance.curve.nearest(to: selection).map { near in
            ScrubPoint(x: near.date, y: near.value, value: Format.number(near.value), caption: AuswertungText.day(near.date), color: color)
        }
    }

    private var spoken: String {
        let values = balance.curve.map { $0.value }
        let span = "Zwischen \(Format.number(values.min() ?? 0)) und \(Format.number(values.max() ?? 0))"
        return balance.range.map { "\(span), optimal für dich sind \($0.lowerBound) bis \($0.upperBound)" } ?? span
    }
}

/// Kleiner Verlauf einer Übung, der letzte Wert als heller Punkt.
struct AuswertungVerlauf: View {
    let samples: [Sample]
    var body: some View {
        Canvas { context, size in
            guard let first = samples.first, let last = samples.last else { return }
            let values = samples.map { $0.value }, low = values.min() ?? 0, high = values.max() ?? 0
            let time = last.date.timeIntervalSince(first.date), width = size.width - 8, height = size.height - 10
            let points = samples.map { (sample: Sample) -> CGPoint in
                let x: Double = time > 0 ? sample.date.timeIntervalSince(first.date) / time : 1
                let y: Double = high > low ? (sample.value - low) / (high - low) : 0.5
                return CGPoint(x: 2 + x * width, y: 5 + (1 - y) * height)
            }
            var path = Path()
            path.addLines(points)
            context.stroke(path, with: .color(Theme.Analysis.muscular), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let end = points.last { context.fill(Path(ellipseIn: CGRect(x: end.x - 3.5, y: end.y - 3.5, width: 7, height: 7)), with: .color(Theme.text)) }
        }
        .frame(width: 78, height: 34).accessibilityHidden(true)
    }
}
