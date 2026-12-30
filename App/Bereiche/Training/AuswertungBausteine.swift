import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Bausteine der Auswertungen: Trainingsbelastung, Muskeln, Ausdauer, Krafttraining.

// MARK: Seite und Schrift

/// Seite einer Auswertung. Die Abstände zwischen den Teilen bringt jeder Teil selbst mit.
struct AuswertungSeite<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, Theme.Space.l).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xxl)
        }
        .unterLeisteAusblenden().pageBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MassSchrift: ViewModifier {
    @ScaledMetric private var size: CGFloat
    let weight: Font.Weight
    init(size: CGFloat, weight: Font.Weight, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style); self.weight = weight
    }
    func body(content: Content) -> some View { content.font(.system(size: size, weight: weight).monospacedDigit()) }
}

extension View {
    /// Schriftgröße aus dem Entwurf, die mit der eingestellten Schrift wächst.
    func massSchrift(_ size: CGFloat, _ weight: Font.Weight = .medium) -> some View {
        let style: Font.TextStyle = switch size { case ...12: .caption; case ...13: .footnote; case ...15: .subheadline; case ...16: .callout; case ...20: .headline; case ...22: .title3; case ...28: .title2; default: .largeTitle }
        return modifier(MassSchrift(size: size, weight: weight, relativeTo: style))
    }
}

/// Überschrift über einer Liste.
struct AuswertungTitel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View {
        Text.ganz(title).massSchrift(17, .semibold).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader).padding(.top, 20).padding(.horizontal, 4).padding(.bottom, 6)
    }
}

/// Satz unter einer Karte, der die Werte einordnet.
struct AuswertungSatz: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text.ganz(text).massSchrift(16).lineSpacing(3).foregroundStyle(Theme.Analysis.sentence).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
    }
}

enum AuswertungText {
    /// „Mo. 28. Dez.“
    static func day(_ date: Date) -> String { "\(TrainingText.weekdaysShort[DayKey(date).trainingWeekday - 1]). \(TrainingText.shortDate(date))" }
    /// „1h 48min“, unter einer Stunde „36 min“.
    static func duration(_ minutes: Double) -> String {
        let whole = Int(minutes.rounded())
        return whole < 60 ? "\(whole) min" : "\(whole / 60)h \(whole % 60)min"
    }
    /// Dasselbe zum Vorlesen.
    static func spokenDuration(_ minutes: Double) -> String { TrainingText.spokenTime(Int(minutes.rounded()) * 60) }
    static func kilometers(_ value: Double) -> String { Format.number(value, digits: 1) }

    /// Tag, Woche oder Monat eines Balkens, beim Streichen und zum Vorlesen.
    static func caption(_ bar: AnalysisBar, _ step: AnalysisPeriod.Step) -> String {
        switch step {
        case .day: day(bar.day.start())
        case .week: "Woche ab \(TrainingText.shortDate(bar.day.start()))"
        case .month: bar.day.start().formatted(Date.FormatStyle(locale: TrainingText.german).month(.wide).year())
        }
    }
    /// „Kilometer je Woche, ab Montag“
    static func axis(_ unit: String, _ step: AnalysisPeriod.Step) -> String {
        switch step { case .day: "\(unit) je Tag"; case .week: "\(unit) je Woche, ab Montag"; case .month: "\(unit) je Monat" }
    }
}

extension AnalysisPeriod {
    static let trainingChoices: [(value: AnalysisPeriod, name: String)] = [(.week, "7 Tage"), (.month, "30 Tage"), (.quarter, "3 Monate"), (.year, "Jahr")]
}

// MARK: Auswahl

/// Auswahl nebeneinander. In sehr großer Schrift stehen zwei untereinander, mehr öffnen sich als Menü.
struct AuswertungSchalter<Value: Hashable>: View {
    /// `name`: worum es geht, für VoiceOver.
    let name: String, options: [(value: Value, name: String)]
    @Binding var selection: Value
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize, options.count > 2 { menu } else {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
                layout { ForEach(options.indices, id: \.self) { index in segment(options[index].value, options[index].name) } }
            }
        }
        .padding(4).background(Theme.Analysis.segmentGround, in: .rect(cornerRadius: 26, style: .continuous))
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    private func segment(_ value: Value, _ title: String) -> some View {
        let isOn = selection == value
        return Button { withAnimation(reducesMotion ? nil : .smooth(duration: 0.2)) { selection = value } } label: {
            Text(title).lineLimit(1).minimumScaleFactor(0.7).massSchrift(14, .semibold).foregroundStyle(isOn ? Theme.text : Theme.Analysis.soft)
                .padding(.horizontal, 4).tapArea(maxWidth: .infinity)
                .background(isOn ? Theme.Fitness.button : Color.clear, in: .rect(cornerRadius: 22, style: .continuous)).contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.tap(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var menu: some View {
        let current = options.first { $0.value == selection }?.name ?? ""
        return Menu {
            Picker(name, selection: $selection) { ForEach(options.indices, id: \.self) { index in Text(options[index].name).tag(options[index].value) } }
        } label: {
            HStack(spacing: Theme.Space.s) {
                Text.ganz(current)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true)
            }
            .massSchrift(14, .semibold).foregroundStyle(Theme.text).padding(.horizontal, Theme.Space.m).tapArea(maxWidth: .infinity)
            .background(Theme.Fitness.button, in: .rect(cornerRadius: 22, style: .continuous))
        }
    }
}

/// Kapseln zum Filtern, waagerecht zu rollen bis an den Rand des Bildschirms.
struct AuswertungFilter<Value: Hashable>: View {
    let name: String, options: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { ForEach(options.indices, id: \.self) { index in chip(options[index].value, options[index].name) } }.padding(.horizontal, Theme.Space.l)
        }
        .scrollIndicators(.hidden).padding(.horizontal, -Theme.Space.l)
        .accessibilityElement(children: .contain).accessibilityLabel(name)
    }

    private func chip(_ value: Value, _ title: String) -> some View {
        let isOn = selection == value
        return Button { selection = value } label: {
            Text(title).fixedSize().massSchrift(14, .semibold).foregroundStyle(isOn ? Theme.page : Theme.Analysis.chipText)
                .padding(.horizontal, 15).padding(.vertical, 6).frame(minHeight: 36)
                .background(isOn ? Theme.selected : Theme.Fitness.line, in: .capsule).tapArea()
        }
        .buttonStyle(.tap(.select)).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

// MARK: Zeichen

/// Gezeichnete Zeichen für Geräte und Verlauf, Striche im Feld 24 × 24.
struct GeraeteZeichen: Shape {
    enum Kind { case weights, cable, machine, trend }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        func lines(_ points: [(Double, Double)], isClosed: Bool = false) {
            path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
            if isClosed { path.closeSubpath() }
        }
        switch kind {
        case .weights:
            lines([(3, 10), (3, 14)]); lines([(6, 7), (6, 17)]); lines([(18, 7), (18, 17)]); lines([(21, 10), (21, 14)]); lines([(6, 12), (18, 12)])
        case .cable:
            lines([(19, 21), (19, 3), (9, 3)]); lines([(15.5, 21), (21, 21)]); lines([(6.5, 5.5), (6.5, 14)]); lines([(3.5, 18.5), (9.5, 18.5), (6.5, 14)], isClosed: true)
            path.addEllipse(in: CGRect(x: 6.5, y: 3, width: 5, height: 5))
        case .machine:
            lines([(4, 4), (20, 4)]); lines([(12, 4), (12, 8)]); lines([(5, 21), (19, 21)])
            for top in [8.0, 11.5, 15.0] { path.addRect(CGRect(x: 7, y: top, width: 10, height: 3.5)) }
        case .trend:
            lines([(4, 18), (9.5, 12), (13, 15), (20, 7)]); lines([(15, 7), (20, 7), (20, 12)])
        }
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}

struct GeraeteBild: View {
    let kind: GeraeteZeichen.Kind, size: CGFloat
    var body: some View {
        GeraeteZeichen(kind: kind).stroke(style: StrokeStyle(lineWidth: (kind == .weights ? 2.4 : 1.9) * size / 24, lineCap: .round, lineJoin: .round)).frame(width: size, height: size)
    }
}

/// Womit eine Übung ausgeführt wird, auf dunklem Grund.
struct AuswertungGeraet: View {
    let exercise: Exercise?
    var body: some View {
        sign.foregroundStyle(Theme.Analysis.pictureSign).frame(width: 42, height: 42)
            .background(Theme.Fitness.picture, in: .rect(cornerRadius: 11, style: .continuous)).accessibilityHidden(true)
    }

    @ViewBuilder private var sign: some View {
        if exercise?.isTimed == true { figure("figure.core.training") } else {
            switch exercise?.equipment {
            case .bodyweight, .band: figure("figure.strengthtraining.functional")
            case .cable: GeraeteBild(kind: .cable, size: 24)
            case .machine: GeraeteBild(kind: .machine, size: 24)
            case .barbell, .dumbbell, .kettlebell, .other, nil: GeraeteBild(kind: .weights, size: 24)
            }
        }
    }
    private func figure(_ name: String) -> some View { Image(systemName: name).font(.system(size: 19, weight: .semibold)) }
}

/// Runde Fläche mit dem Zeichen der Sportart: Kraft orange, Bewegung grün.
struct AuswertungSportart: View {
    let kind: WorkoutKind, size: CGFloat
    var body: some View {
        Group {
            if kind == .strength { GeraeteBild(kind: .weights, size: size * 0.6) } else { Image(systemName: kind.symbol).font(.system(size: size * 0.48, weight: .semibold)) }
        }
        .foregroundStyle(tone).frame(width: size, height: size).background(tone.opacity(0.15), in: .circle).accessibilityHidden(true)
    }
    private var tone: Color { kind.isStrength ? Theme.Analysis.strengthSign : Theme.Analysis.cardioSign }
}

/// Schmaler Balken für einen Anteil von 0 bis 1.
struct AuswertungAnteil: View {
    let share: Double, color: Color, height: CGFloat, ground: Color
    var body: some View {
        GeometryReader { (geo: GeometryProxy) in
            Capsule().fill(color).frame(width: share > 0 ? max(height, geo.size.width * min(share, 1)) : 0)
        }
        .frame(height: height).background(ground, in: .capsule).accessibilityHidden(true)
    }
}

// MARK: Leerer Zustand

/// Was dasteht, solange es noch nichts auszuwerten gibt: Zeichen, Satz, Hauptknopf und ein Weg daneben.
struct AuswertungLeer<Zeichen: View>: View {
    let title: String, text: String
    let main: (title: String, action: () -> Void), second: (title: String, action: () -> Void)
    @ViewBuilder let sign: () -> Zeichen
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            sign().accessibilityHidden(true)
            Text.ganz(title).massSchrift(21, .semibold).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Text.ganz(text).massSchrift(16).lineSpacing(3).foregroundStyle(Theme.Analysis.soft).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6).padding(.bottom, 24).padding(.horizontal, typeSize.isAccessibilitySize ? 0 : 22)
            Button(action: main.action) { Text.ganz(main.title).massSchrift(16, .semibold).padding(.horizontal, 14) }
                .buttonStyle(.fitness).fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
            Button(action: second.action) { Text.ganz(second.title).massSchrift(15, .semibold).foregroundStyle(Theme.Analysis.link).padding(.horizontal, Theme.Space.l) }
                .buttonStyle(TextButtonStyle()).padding(.top, 8)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}

/// Zeichen über einem leeren Zustand. `isDashed`: nur ein gestrichelter Rand.
struct AuswertungLeerZeichen<Zeichen: View>: View {
    let color: Color, isDashed: Bool, sign: Zeichen
    init(_ color: Color, isDashed: Bool = false, @ViewBuilder sign: () -> Zeichen) { self.color = color; self.isDashed = isDashed; self.sign = sign() }
    var body: some View {
        sign.foregroundStyle(color).frame(width: 72, height: 72)
            .background(isDashed ? Color.clear : color.opacity(0.15), in: .circle)
            .overlay { if isDashed { Circle().strokeBorder(color.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 5])) } }
            .padding(.bottom, 20)
    }
}
