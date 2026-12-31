import Charts
import LichtstandKit
import LichtstandUI
import SwiftUI
import WatchKit

/// Always-On: Das Handgelenk ist unten. Einziger Weg zu dieser Angabe auf der Uhr (`Scripts/pruefe.sh`).
/// Im Prüfbild sagt es der Zustand. Von außen gesetzt käme `isLuminanceReduced` dort nicht an: Der Inhalt eines `NavigationStack` bekommt wieder den Wert des Systems.
@propertyWrapper struct IsDimmed: DynamicProperty {
    @Environment(\.isLuminanceReduced) private var isReduced
    init() {}
    @MainActor var wrappedValue: Bool {
        #if DEBUG
        return isReduced || Pruefansicht.isDimmed
        #else
        return isReduced
        #endif
    }
}

/// Schwarzer Grund mit einem Hauch Licht in der Farbe der Seite; im Always-On-Zustand ganz schwarz.
struct NightGlow: View {
    let color: Color
    @IsDimmed private var isDimmed
    var body: some View {
        ZStack {
            Color.black
            if !isDimmed {
                RadialGradient(colors: [color.opacity(0.17), .clear], center: .init(x: 0.5, y: -0.1), startRadius: 0, endRadius: 150)
            }
        }.ignoresSafeArea()
    }
}

extension View {
    /// Einheitlicher Rand der Hauptseiten. Rechts liegen die Seitenpunkte der senkrechten TabView, dort bleibt mehr frei.
    func pageInset() -> some View { padding(.leading, 4).padding(.trailing, 12) }

    /// Haupthandlung: hell oder in der Farbe des Themas, Schrift immer dunkel.
    func mainButton(_ color: Color = Theme.selected) -> some View {
        buttonStyle(.glassProminent).tint(color).foregroundStyle(Theme.onAccent)
    }

    /// Nebenhandlung: neutrales Glas.
    func softButton() -> some View { buttonStyle(.glass).tint(Theme.text) }
}

/// Einziger Weg zu einer rollenden Seite auf der Uhr (`Scripts/pruefe.sh`). Der Inhalt endet weich unter der Uhrzeit, sonst stünden dort zwei Texte übereinander.
/// Ausgeblendet statt zugedeckt: So bleibt der farbige Grund, wie er ist. Der Übergang liegt in der Lücke darüber und nimmt der Seite keine Höhe.
struct UhrRollseite<Content: View>: View {
    /// Auf einer Seite zum Blättern: Unten endet der Inhalt weich über den Seitenpunkten.
    var endsAboveDots = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView { content() }
            #if DEBUG
            .defaultScrollAnchor(Pruefansicht.startsAtBottom ? .bottom : nil)
            #endif
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Theme.Space.s)
                    Color.black
                    if endsAboveDots { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Theme.Space.s) }
                }
                .padding(.top, -Theme.Space.s).padding(.bottom, endsAboveDots ? -Theme.Space.s : -500).padding(.horizontal, -100)
            }
    }
}

/// Ring ohne eigene Bewegung, für Werte, die sich beim Drehen der Krone sofort ändern.
struct RingMeter<Label: View>: View {
    let fraction: Double, ramp: Ramp, target: ClosedRange<Double>?, label: Label
    @IsDimmed private var isDimmed
    init(fraction: Double, ramp: Ramp, target: ClosedRange<Double>? = nil, @ViewBuilder label: () -> Label = { EmptyView() }) {
        self.fraction = fraction; self.ramp = ramp; self.target = target; self.label = label()
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                RingArc(fraction, ramp: ramp, lineWidth: size * 0.115, target: target, track: Theme.cardStrong).opacity(isDimmed ? 0.6 : 1)
                label
            }.frame(width: size, height: size).frame(maxWidth: .infinity, maxHeight: .infinity)
        }.aspectRatio(1, contentMode: .fit)
    }
}

/// Kurve 0…100 über den Tag, mit Uhrzeiten am Rand.
struct DayCurve: View {
    let name: String, samples: [Sample], color: Color
    var body: some View {
        Chart(samples, id: \.date) { sample in
            AreaMark(x: .value("Zeit", sample.date), y: .value(name, sample.value))
                .foregroundStyle(LinearGradient(colors: [color.opacity(0.45), color.opacity(0.03)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Zeit", sample.date), y: .value(name, sample.value))
                .foregroundStyle(color)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .chartYScale(domain: 0...100)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) im Tagesverlauf")
        .accessibilityValue(summary)
    }
    private var summary: String {
        let values = samples.map(\.value)
        guard let low = values.min(), let high = values.max() else { return "keine Daten" }
        return "zwischen \(Int(low.rounded())) und \(Int(high.rounded()))"
    }
}

/// Hinweis mit Grund und nächstem Schritt.
struct WatchNote: View {
    let symbol: String?, title: String, text: String
    var color = Theme.textSoft
    var body: some View {
        VStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.title2).foregroundStyle(color).accessibilityHidden(true) }
            Text.ganz(title).font(.system(.headline)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            WeckerText(text).font(.footnote).foregroundStyle(Theme.textSoft).multilineTextAlignment(.center)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// In Prüfansichten beendet sich die App mit einer Meldung, wenn die Ansicht nicht ganz auf dem Bildschirm liegt.
/// `Scripts/bilder.sh` meldet das als Absturz der Seite.
private struct StaysVisible: ViewModifier {
    let name: String, atLargeType: Bool
    #if DEBUG
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var frame: CGRect?
    #endif
    func body(content: Content) -> some View {
        #if DEBUG
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
            .task {
                // Ans Ende gerollt muss der Knopf einer Trainingsseite auch in großer Schrift ganz zu sehen sein.
                guard Pruefansicht.startsAtBottom ? Pruefansicht.training != nil : (Pruefansicht.wecker != nil || Pruefansicht.training != nil) && (atLargeType || !typeSize.isAccessibilitySize) else { return }
                // Erst wenn die Seite steht, aber noch vor dem Bild.
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                let screen = WKInterfaceDevice.current().screenBounds
                // Die Nachbarseite einer waagerechten `TabView` ist vielleicht schon da, liegt aber ganz daneben.
                if let frame, frame.minX >= screen.maxX || frame.maxX <= screen.minX { return }
                guard let frame, screen.contains(frame) else { fatalError("\(name) ist ohne Scrollen nicht ganz zu sehen: \(String(describing: frame)) in \(screen)") }
            }
        #else
        content
        #endif
    }
}

extension View {
    /// Muss ohne Scrollen ganz zu sehen sein, mit `atLargeType: false` nur bis zur größten normalen Schrift.
    func staysVisible(_ name: String, atLargeType: Bool = true) -> some View { modifier(StaysVisible(name: name, atLargeType: atLargeType)) }
}

/// Titel einer Seite, rechts daneben eine kurze Angabe.
struct WatchTitle: View {
    let title: String, detail: String?, color: Color
    init(_ title: String, detail: String? = nil, color: Color = Theme.textFaint) { self.title = title; self.detail = detail; self.color = color }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text.ganz(title).font(.system(.title3, weight: .semibold)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if let detail { Text.ganz(detail).font(.caption2).foregroundStyle(color) }
        }.lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Rundes Zeichen einer Sportart.
struct SportIcon: View {
    let symbol: String, color: Color, size: CGFloat
    init(_ symbol: String, color: Color, size: CGFloat = 34) { self.symbol = symbol; self.color = color; self.size = size }
    var body: some View {
        Image(systemName: symbol).resizable().scaledToFit().fontWeight(.semibold).foregroundStyle(color)
            .frame(width: size * 0.54, height: size * 0.54).frame(width: size, height: size)
            .background(color.opacity(0.24), in: .circle).accessibilityHidden(true)
    }
}

enum WatchText {
    private static let german = Locale(identifier: "de_DE")
    static func score(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))" } ?? "–" }
    static func stress(_ value: Double) -> String { value < StressReport.mediumStart ? "Niedrig" : value < StressReport.highStart ? "Mittel" : "Hoch" }
    static func weight(_ kg: Double) -> String { kg.formatted(.number.precision(.fractionLength(0...2)).locale(german)) }
    static func liters(_ ml: Double) -> String { (ml / 1000).formatted(.number.precision(.fractionLength(1...2)).locale(german)) }
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
    static func day(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: german).weekday(.abbreviated).day().month(.abbreviated)) }
    static func effort(_ value: Int) -> String { EffortWords.all[min(max(value, 1), 10) - 1] }
    /// Laufende Zeit wie auf einer Stoppuhr: „08:52“, ab einer Stunde „1:02:09“.
    static func running(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s < 3600 ? String(format: "%02d:%02d", s / 60, s % 60) : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
    /// „Satz 2 von 4“. Aufwärmen und Abkühlen zählen für sich, sonst hieße der erste Arbeitssatz „Satz 3“.
    static func place(of set: StrengthSet, in block: ExerciseBlock) -> (short: String, whole: String) {
        let same = block.sets.filter { set.kind.countsAsWork ? $0.kind.countsAsWork : $0.kind == set.kind }
        let name = set.kind == .warmup ? "Aufwärmen" : set.kind == .cooldown ? "Abkühlen" : "Satz"
        let short = "\(name) \((same.firstIndex { $0.id == set.id } ?? 0) + 1)"
        return (short, "\(short) von \(same.count)")
    }
    /// „62,5 kg × 8“, „45 Sek.“ oder „20 Wdh.“. Ohne Angabe nichts, nie „× 0“.
    static func amount(_ set: StrengthSet, showsWeight: Bool) -> String? {
        let count = set.seconds ?? set.reps, unit = set.isTimed ? "Sek." : "Wdh."
        guard showsWeight, set.weightKg > 0 else { return count > 0 ? "\(count) \(unit)" : nil }
        guard count > 0 else { return "\(weight(set.weightKg)) kg" }
        return "\(weight(set.weightKg)) kg × \(count)" + (set.isTimed ? " Sek." : "")
    }
}
