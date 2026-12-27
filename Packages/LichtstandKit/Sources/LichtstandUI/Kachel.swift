#if canImport(SwiftUI)
import LichtstandKit
import SwiftUI

/// Große Kachel für einen Messwert: Zeichen und Name, große Zahl, Einordnung in Worten, rechts wahlweise eine Skala oder ein kleiner Ring.
/// Selbst kein Knopf. Zum Antippen außen herum `Button` oder `NavigationLink` mit `.buttonStyle(.card)`. Zwei nebeneinander in `PairGrid`.
public struct ValueTile: View {
    public enum Side: Sendable {
        case none
        /// Senkrechte Skala: der eigene übliche Bereich farbig, der Punkt ist der Wert.
        case scale(value: Double, usual: ClosedRange<Double>)
        /// Anteil 0…1, z. B. einer Schlafphase.
        case share(Double)
    }

    let symbol: String, title: String, value: String?, unit: String?, status: String?, standing: Standing, side: Side, color: Color?
    @Environment(\.cardSurface) private var surface

    /// `value: nil` zeigt „Keine Daten“. `color`: eigene Farbe für Einordnung, Skala und Ring, ohne Angabe nach `standing`.
    public init(symbol: String, title: String, value: String?, unit: String? = nil, status: String? = nil, standing: Standing = .okay, side: Side = .none, color: Color? = nil) {
        self.symbol = symbol; self.title = title; self.value = value; self.unit = unit; self.status = status; self.standing = standing; self.side = side; self.color = color
    }

    public var body: some View {
        HStack(spacing: Theme.Space.s) {
            VStack(alignment: .leading, spacing: 6) {
                ZeichenReihe(alignment: .center, spacing: 6) { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) } content: {
                    Text.ganz(title, isNarrow: true).lineLimit(2).minimumScaleFactor(0.8)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSoft)
                Spacer(minLength: 0)
                if let value { figure(value) } else {
                    Text.ganz("Keine Daten").font(.title3.weight(.semibold)).foregroundStyle(Theme.textFaint).fixedSize(horizontal: false, vertical: true)
                }
                if value != nil, let status { word(status) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            accessory
        }
        .frame(minHeight: 88, maxHeight: .infinity)
        .glassCard(padding: 14, radius: 22)
        .accessibilityElement(children: .combine)
    }

    private var tone: Color {
        if let color { return color }
        switch standing { case .good, .okay: return Theme.good; case .attention: return Theme.attention; case .unknown: return Theme.textFaint }
    }

    private func figure(_ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text.ganz(value).scaledFigure(26).foregroundStyle(Theme.text).contentTransition(.numericText())
            if let unit { Text.ganz(unit).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSoft) }
        }
        // „6 Std. 25 Min.“ hat keine einzelne Einheit und darf umbrechen.
        .lineLimit(unit == nil ? 2 : 1).minimumScaleFactor(0.6)
    }

    private func word(_ status: String) -> some View {
        ZeichenReihe(alignment: .center, spacing: 4) { if let sign { Image(systemName: sign).imageScale(.small).accessibilityHidden(true) } } content: {
            Text.ganz(status, isNarrow: true)
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(tone).fixedSize(horizontal: false, vertical: true)
    }

    /// Über oder unter dem üblichen Bereich zeigt ein Pfeil die Richtung.
    private var sign: String? {
        if standing == .unknown { return nil }
        if case .scale(let value, let usual) = side, !usual.contains(value) { return value < usual.lowerBound ? "arrow.down.circle.fill" : "arrow.up.circle.fill" }
        return standing == .attention ? "exclamationmark.circle.fill" : "checkmark.circle.fill"
    }

    @ViewBuilder private var accessory: some View {
        switch side {
        case .none: EmptyView()
        case .scale(let number, let usual): UsualScale(place: value == nil ? nil : UsualRange.place(number, in: usual), color: tone, track: surface.track).frame(width: 20, height: 76)
        case .share(let share): MiniRing(value == nil ? 0 : share, color: tone, track: surface.track).frame(width: 46, height: 46)
        }
    }
}

/// Senkrechte Skala. Der farbige Teil ist der übliche Bereich, darüber und darunter je ein kurzes Stück außerhalb.
private struct UsualScale: View {
    let place: Double?, color: Color, track: Color
    var body: some View {
        GeometryReader { geo in
            let inset = 7.0, length = geo.size.height - inset * 2
            let usual = UsualRange.shown, line = color.opacity(place == nil ? 0 : 1)
            ZStack(alignment: .top) {
                Capsule().fill(track)
                Capsule().fill(Theme.textFaint.opacity(0.35)).frame(width: 7, height: length).offset(y: inset)
                Capsule().fill(line).frame(width: 7, height: length * (usual.upperBound - usual.lowerBound)).offset(y: inset + length * (1 - usual.upperBound))
                if let place {
                    Circle().fill(color).overlay { Circle().strokeBorder(Theme.text, lineWidth: 2.5) }.frame(width: 13, height: 13)
                        .offset(y: inset + length * (1 - place) - 6.5)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }
}
#endif
