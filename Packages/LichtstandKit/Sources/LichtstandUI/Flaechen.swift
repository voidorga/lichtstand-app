#if canImport(SwiftUI)
import LichtstandKit
import SwiftUI

/// Ruhige Glaskante für Kapseln und Fenster, die keine Karte sind: Licht von oben, unten kaum. Karten bringen ihre Kante mit, andere Flächen nehmen `glassRim(radius:)`. Dort bewegt sich das Licht.
/// Ohne Glas ist es eine gleichmäßige Linie, sonst verschwänden die Ränder gestapelter Karten.
public struct GlassEdge<Outline: InsettableShape>: View {
    private let shape: Outline
    @ActiveGlass private var glass
    public init(_ shape: Outline) { self.shape = shape }
    public var body: some View {
        if glass.isOn { shape.strokeBorder(gradient, lineWidth: glass.shine.width) } else { shape.strokeBorder(Theme.solidEdge, lineWidth: 1) }
    }
    private var gradient: LinearGradient {
        let shine = glass.shine, stops: [(alpha: Double, location: Double)] = [(0.42, 0), (0.18, 0.3), (0.08, 0.7), (0.06, 1)]
        return LinearGradient(stops: stops.map { Gradient.Stop(color: .white.opacity(shine.edge($0.alpha)), location: $0.location) }, startPoint: .top, endPoint: .bottom)
    }
}

public extension View {
    /// Der einzige Weg zu `glassEffect`. Ohne Glas liegt dort eine feste Fläche in `solid` mit einer ruhigen Linie.
    func glassSurface(_ glass: Glass = .regular, in shape: some InsettableShape, solid: Color = Theme.cardStrong) -> some View {
        modifier(GlassSurface(effect: glass, shape: shape, solid: solid))
    }

    /// Der einzige Weg zum Glasknopf von iOS. Ohne Glas eine feste Kapsel in derselben Größe. Die Haptik spielt wie bisher in der Handlung.
    func glassButton() -> some View { modifier(GlassButton()) }
}

private struct GlassSurface<Outline: InsettableShape>: ViewModifier {
    let effect: Glass, shape: Outline, solid: Color
    @ActiveGlass private var glass
    /// Kein `if` um den Inhalt: Ein Textfeld darin verlöre beim Umschalten seinen Text.
    func body(content: Content) -> some View {
        content.glassEffect(glass.isOn ? effect : .identity, in: shape)
            .background { if !glass.isOn { shape.fill(solid).overlay { shape.strokeBorder(Theme.solidEdge, lineWidth: 1) } } }
    }
}

private struct GlassButton: ViewModifier {
    @ActiveGlass private var glass
    func body(content: Content) -> some View {
        if glass.isOn { content.buttonStyle(.glass) } else { content.buttonStyle(SolidButtonStyle()) }
    }
}

/// Feste Kapsel statt des Glasknopfs von iOS.
private struct SolidButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    func makeBody(configuration: Configuration) -> some View {
        let isLarge = controlSize == .large || controlSize == .extraLarge
        configuration.label.padding(.horizontal, isLarge ? Theme.Space.l : Theme.Space.m).padding(.vertical, isLarge ? Theme.Space.m : 6)
            .frame(minHeight: isLarge ? 50 : 44)
            .background { Capsule().fill(Theme.cardStrong).overlay { Capsule().strokeBorder(Theme.solidEdge, lineWidth: 1) } }
            .contentShape(.capsule).opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.5).pressHaptic(nil, isPressed: configuration.isPressed)
    }
}

/// Farbwelt der Karten. Die Schlafseite stellt mit `.environment(\.cardSurface, .night)` auf Nachtblau um.
public enum CardSurface: Sendable {
    case graphite, night
    public var fill: Color { self == .night ? Theme.nightCard : Theme.card }
    public var edge: Color { self == .night ? Theme.nightLine : Theme.line }
    public var track: Color { self == .night ? Theme.nightTrack : Theme.track }
}
private struct CardSurfaceKey: EnvironmentKey { static let defaultValue = CardSurface.graphite }
public extension EnvironmentValues {
    var cardSurface: CardSurface { get { self[CardSurfaceKey.self] } set { self[CardSurfaceKey.self] = newValue } }
}

private struct Card: ViewModifier {
    let padding: CGFloat, radius: CGFloat, featured: Bool
    @Environment(\.cardSurface) private var surface
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { shape.fill(surface.fill).shadow(color: .black.opacity(featured ? 0.28 : 0.14), radius: featured ? 14 : 6, y: featured ? 6 : 2).overlay(alignment: .top) { GlassSheen.top(radius: radius) } }
            .overlay { GlassRim(shape: shape, line: surface.edge, strength: featured ? 0.62 : 0.46) }
            .contentShape(shape)
    }
}

private struct Rim: ViewModifier {
    let radius: CGFloat, line: Color?
    @Environment(\.cardSurface) private var surface
    func body(content: Content) -> some View {
        content.overlay {
            GlassRim(shape: RoundedRectangle(cornerRadius: radius, style: .continuous), line: line ?? surface.edge, strength: 0.46, keepsLine: line != nil)
                .overlay(alignment: .top) { GlassSheen.top(radius: radius) }.allowsHitTesting(false)
        }
    }
}

public extension View {
    /// Dieselbe Glaskante für Flächen, die ihren Grund oder Abstand selbst bestimmen, z. B. Kacheln. `line` ersetzt die ruhige Linie, etwa bei einer farbigen Karte.
    func glassRim(radius: CGFloat = Theme.Radius.card, line: Color? = nil) -> some View { modifier(Rim(radius: radius, line: line)) }

    /// Standardkarte aus Graphit. `featured` hebt sie mit mehr Licht und Schatten hervor, z. B. für Hinweise.
    func glassCard(padding: CGFloat = Theme.Space.l, radius: CGFloat = Theme.Radius.card, featured: Bool = false) -> some View {
        modifier(Card(padding: padding, radius: radius, featured: featured))
    }

    /// Flache Zeile für lange Listen, mindestens 50 Punkt hoch.
    func rowCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
        return padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.m).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background { shape.fill(Theme.cardFlat).overlay(alignment: .top) { GlassSheen.top(radius: Theme.Radius.row) } }
            .overlay { GlassRim(shape: shape, line: Theme.line, strength: 0.3) }
            .contentShape(.rect(cornerRadius: Theme.Radius.row))
    }

    /// Hintergrund jeder Seite: Graphit, oben ein Schein in der Farbe des Themas, rechts auf Wunsch in einem zweiten Ton.
    func pageBackground(_ glow: Color? = nil, trailing: Color? = nil, strength: Double = 0.20) -> some View {
        background {
            ZStack(alignment: .top) {
                Theme.page
                if let glow {
                    LinearGradient(colors: [glow.opacity(strength), (trailing ?? glow).opacity(strength)], startPoint: .leading, endPoint: .trailing)
                        .frame(height: 300).mask { LinearGradient(colors: [.black, .black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom) }
                }
            }.ignoresSafeArea()
        }
        .umbruchwache()
    }
}

/// Ruhige Sterne, bei jedem Öffnen gleich verteilt und nach unten auslaufend. Die Mitte bleibt für Titel und Zahlen frei.
public struct StarField: View {
    let count: Int
    public init(count: Int = 74) { self.count = count }
    public var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 7
            func next() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 40) / Double(1 << 24) }
            for _ in 0..<count {
                let across = next(), x = across * size.width, y = next(), radius = 0.5 + next() * 1.5, light = 0.12 + next() * 0.4
                if abs(across - 0.5) < 0.32, y > 0.08 { continue }
                context.fill(Path(ellipseIn: CGRect(x: x, y: y * size.height, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(light * (1 - y * 0.8))))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
#endif
