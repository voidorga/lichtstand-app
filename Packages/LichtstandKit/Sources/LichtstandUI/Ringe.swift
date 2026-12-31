#if canImport(SwiftUI)
import LichtstandKit
import SwiftUI

/// Ring ohne Mitte: Rille, schraffierter Zielbereich, Verlauf. Zeichnet genau den Stand `fraction`, ohne eigene Bewegung.
/// Auch für Widgets und Komplikationen.
public struct RingArc: View {
    private let fraction: Double
    private let span: Double, ramp: Ramp, lineWidth: CGFloat, target: ClosedRange<Double>?, track: Color

    /// `goal`: Endstand, über den sich der Verlauf legt. Ohne Angabe ist es der Stand selbst.
    public init(_ fraction: Double, goal: Double? = nil, ramp: Ramp, lineWidth: CGFloat, target: ClosedRange<Double>? = nil, track: Color = Theme.track) {
        self.fraction = min(max(fraction, 0), 1); self.ramp = ramp; self.lineWidth = lineWidth; self.target = target; self.track = track
        // Kleine Werte zeigen nur den Anfang des Verlaufs, sonst wäre schon ein Zehntel voll durchgefärbt.
        self.span = min(max(goal ?? fraction, 0.4), 0.97)
    }

    public var body: some View {
        ZStack {
            Circle().inset(by: lineWidth / 2).stroke(track, lineWidth: lineWidth)
            if let target { TargetArc(low: target.lowerBound / 100, high: target.upperBound / 100, lineWidth: lineWidth) }
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: fraction)
                .stroke(gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90)).opacity(fraction > 0 ? 1 : 0)
            if let target { TargetMarks(low: target.lowerBound / 100, high: target.upperBound / 100, reached: fraction, lineWidth: lineWidth) }
        }
    }

    private var gradient: AngularGradient {
        AngularGradient(colors: ramp.colors, center: .center, startAngle: .zero, endAngle: .degrees(360 * span))
    }
}

/// Schraffierter Zielbereich.
private struct TargetArc: View {
    let low: Double, high: Double, lineWidth: CGFloat

    var body: some View {
        ZStack { Rectangle().fill(Theme.hatch); Hatching(gap: max(lineWidth * 0.55, 3)).stroke(Theme.hatchLight, lineWidth: max(lineWidth * 0.2, 1)) }
            .mask {
                Circle().inset(by: lineWidth / 2).trim(from: low, to: high).stroke(style: StrokeStyle(lineWidth: lineWidth)).rotationEffect(.degrees(-90))
            }
    }
}

/// Helle Marken an den Grenzen des Zielbereichs, etwas höher als der Ring. Beginnt er bei null, gibt es nur die obere.
/// Hat der Bogen eine Grenze erreicht, schaut nichts mehr neben ihm hervor: Die untere fällt weg, die obere liegt als dunkle Kerbe auf dem Bogen
/// und bleibt so auch über dem Ziel zu sehen. Hell verschwände sie auf dem blassen Anfang des Verlaufs.
private struct TargetMarks: View {
    let low: Double, high: Double, reached: Double, lineWidth: CGFloat

    var body: some View {
        ZStack {
            if low > 0 { mark(low, isTall: true).opacity(isReached(low) ? 0 : 1) }
            mark(high, isTall: !isReached(high))
        }
    }
    /// Das runde Ende des Bogens reicht rund zwei Hundertstel über den Stand hinaus.
    private func isReached(_ place: Double) -> Bool { place <= reached + 0.02 }
    private func mark(_ place: Double, isTall: Bool) -> some View {
        VStack { Capsule().fill(isTall ? Theme.text : Theme.track).frame(width: max(lineWidth * 0.2, 1.5), height: lineWidth * (isTall ? 1.25 : 1)); Spacer(minLength: 0) }
            .padding(.top, isTall ? -lineWidth * 0.125 : 0).rotationEffect(.degrees(360 * place))
    }
}

/// Schräge Linien in gleichem Abstand.
struct Hatching: Shape {
    let gap: CGFloat
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: gap * 1.4) {
            path.move(to: CGPoint(x: x, y: rect.maxY)); path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return path
    }
}

/// Glasring mit einem Wert 0…100 in der Mitte. `target` schraffiert den Zielbereich.
public struct ScoreRing: View {
    let value: Double?, ramp: Ramp, target: ClosedRange<Double>?, showsNumber: Bool, showsBezel: Bool, isLocked: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.ringEntrance) private var entrance
    @State private var shown = 0.0

    /// `showsBezel: false` lässt die Glasfassung weg, z. B. auf der Uhr. `isLocked`: Der Wert braucht noch Einträge, statt der Zahl steht ein Schloss.
    public init(value: Double?, ramp: Ramp, target: ClosedRange<Double>? = nil, showsNumber: Bool = true, showsBezel: Bool = true, isLocked: Bool = false) {
        self.isLocked = isLocked; self.value = isLocked ? nil : value; self.ramp = ramp; self.target = target; self.showsNumber = showsNumber; self.showsBezel = showsBezel
    }

    private var goal: Double { min(max((value ?? 0) / 100, 0), 1) }

    public var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                if showsBezel { GlassDisc() }
                RingArc(entrance == .stands ? goal : shown, goal: goal, ramp: ramp, lineWidth: size * (showsBezel ? 0.08 : 0.11), target: target).padding(showsBezel ? size * 0.076 : 0)
                if isLocked { Image(systemName: "lock.fill").font(.system(size: size * 0.2, weight: .semibold)).foregroundStyle(Theme.textSoft) } else if showsNumber { number(size) }
            }
            .frame(width: size, height: size).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear(perform: update)
        .onChange(of: value) { update() }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(value.map { "\(Int($0.rounded())) Prozent" } ?? (isLocked ? "noch gesperrt" : "keine Daten"))
    }

    private func number(_ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.02) {
            if entrance == .counts, value != nil { RingCount(value: shown * 100).font(.figure(size * 0.21)) } else {
                Text.ganz(value.map { "\(Int($0.rounded()))" } ?? "–").font(.figure(size * 0.21)).contentTransition(.numericText())
            }
            if value != nil { Text("%").font(.system(size: size * 0.13, weight: .semibold)) }
        }
        .foregroundStyle(Theme.text).lineLimit(1)
    }

    private func update() {
        if reduceMotion || entrance == .stands { shown = goal } else { withAnimation(entrance == .counts ? .timingCurve(0.2, 0.7, 0.2, 1, duration: 1.4) : .smooth(duration: 0.9)) { shown = goal } }
    }
}

/// Einer der drei Ringe des Tages mit Namen. Einziger Weg, einen geschätzten Wert zu zeigen: „geschätzt“ steht immer darunter.
/// Ein leerer Ring zeigt „–“, den Grund nennt der Satz daneben.
public struct RingTile: View {
    let name: String?, ring: Ring, ramp: Ramp, target: ClosedRange<Double>?, size: CGFloat, label: Color
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `name: nil`, wo der Name schon als Titel dasteht. `target` gilt nur für einen sicheren Wert. `label`: Schriftfarbe unter dem Ring, auf dem hellen Himmel braucht es mehr Kontrast.
    public init(_ name: String?, ring: Ring, ramp: Ramp, target: ClosedRange<Double>? = nil, size: CGFloat = 124, label: Color = Theme.textSoft) {
        self.label = label; self.name = name; self.ring = ring; self.ramp = ramp; self.size = size
        self.target = if case .sure = ring { target } else { nil }
    }

    /// In den Bedienungshilfe-Größen steht der Name neben dem Ring.
    private var isWide: Bool { typeSize.isAccessibilitySize && name != nil }

    public var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(spacing: Theme.Space.l)) : AnyLayout(VStackLayout(spacing: 6))
        layout {
            ScoreRing(value: ring.shown, ramp: ramp, target: target).frame(maxWidth: size)
            VStack(alignment: isWide ? .leading : .center, spacing: 1) {
                if let name { Text(name).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8) }
                if ring.isEstimated { Text(Ring.mark).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .foregroundStyle(label)
        }
        .frame(maxWidth: .infinity, alignment: isWide ? .leading : .center).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel(name ?? "").accessibilityValue(ring.spoken)
    }
}

public extension RingKind {
    var ramp: Ramp { switch self { case .load: .load; case .recovery: .recovery; case .sleep: .sleep } }
}

/// Runde Graphitscheibe mit Licht auf der oberen Kante.
public struct GlassDisc: View {
    public init() {}
    public var body: some View {
        // Der Schatten hängt an der Füllung, sonst rechnete ihn jede Neigung neu.
        Circle().fill(Theme.card).shadow(color: .black.opacity(0.25), radius: 8, y: 3)
            .overlay { GlassSheen(shape: Circle()) }.overlay { GlassRim(shape: Circle(), line: Theme.line, strength: 0.5) }
    }
}

/// Einfarbiger kleiner Fortschrittsring, z. B. in Kacheln und Zeilen.
public struct MiniRing: View {
    let fraction: Double, color: Color, lineWidth: CGFloat, track: Color
    public init(_ fraction: Double, color: Color, lineWidth: CGFloat = 5, track: Color = Theme.track) {
        self.fraction = min(max(fraction, 0), 1); self.color = color; self.lineWidth = lineWidth; self.track = track
    }
    public var body: some View {
        ZStack {
            Circle().inset(by: lineWidth / 2).stroke(track, lineWidth: lineWidth)
            Circle().inset(by: lineWidth / 2).trim(from: 0, to: fraction).stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90)).opacity(fraction > 0 ? 1 : 0)
        }.accessibilityHidden(true)
    }
}

/// Ring aus gleich langen Teilstücken, `done` davon farbig. In der Mitte ein Zeichen.
public struct SegmentRing: View {
    let done: Int, total: Int, symbol: String, color: Color, lineWidth: CGFloat
    public init(done: Int, total: Int, symbol: String, color: Color = Theme.accent, lineWidth: CGFloat = 4) {
        self.done = done; self.total = max(total, 1); self.symbol = symbol; self.color = color; self.lineWidth = lineWidth
    }
    public var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height), gap = total > 1 ? min(0.045, 0.3 / Double(total)) : 0
            ZStack {
                ForEach(0..<total, id: \.self) { index in
                    Circle().inset(by: lineWidth / 2)
                        .trim(from: Double(index) / Double(total) + gap, to: Double(index + 1) / Double(total) - gap)
                        .stroke(index < done ? color : Theme.cardStrong, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: symbol).font(.system(size: size * 0.42, weight: .medium)).foregroundStyle(color)
            }
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }
}

/// Zeichen in einem leuchtenden Ring: links an Zeilen für Bereiche und Biomarker.
public struct IconRing: View {
    /// Farbiges Stück des Rings.
    public struct Part: Sendable {
        let color: Color, fraction: Double
        public init(_ color: Color, _ fraction: Double) { self.color = color; self.fraction = fraction }
    }
    let symbol: String, color: Color, parts: [Part]
    public init(_ symbol: String, color: Color, fraction: Double = 1) { self.init(symbol, color: color, parts: [Part(color, fraction)]) }
    /// Mehrere Stücke hintereinander, was fehlt, bleibt grau.
    public init(_ symbol: String, color: Color, parts: [Part]) { self.symbol = symbol; self.color = color; self.parts = parts }
    public var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                ring(size * 0.075).shadow(color: color.opacity(0.35), radius: size * 0.08)
                Circle().fill(color.opacity(0.10)).overlay { Circle().strokeBorder(color.opacity(0.18), lineWidth: 1) }.padding(size * 0.17)
                Image(systemName: symbol).font(.system(size: size * 0.32, weight: .semibold)).foregroundStyle(color)
            }
        }.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    @ViewBuilder private func ring(_ width: CGFloat) -> some View {
        if parts.count < 2 {
            MiniRing(parts.first?.fraction ?? 0, color: parts.first?.color ?? color, lineWidth: width, track: Theme.cardStrong)
        } else {
            ZStack {
                Circle().inset(by: width / 2).stroke(Theme.cardStrong, lineWidth: width)
                ForEach(parts.indices, id: \.self) { index in
                    let start = parts[..<index].reduce(0) { $0 + $1.fraction }
                    Circle().inset(by: width / 2).trim(from: start + 0.022, to: start + max(parts[index].fraction - 0.022, 0.023))
                        .stroke(parts[index].color, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
                }
            }
        }
    }
}
#endif
