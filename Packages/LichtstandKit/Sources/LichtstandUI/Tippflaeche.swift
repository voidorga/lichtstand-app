#if canImport(SwiftUI)
import SwiftUI

// Tippflächen von mindestens 44 × 44 Punkt, auch in einem niedrigen Blatt.

private struct TapSizeKey: EnvironmentKey { static let defaultValue: CGFloat = 44 }
private struct InfoAlignmentKey: EnvironmentKey { static let defaultValue = Alignment.center }

public extension EnvironmentValues {
    /// Kleinste Tippfläche. iOS zeichnet ein Blatt, das nicht den ganzen Bildschirm füllt, auf rund 0,957 verkleinert:
    /// Aus 44 Punkt werden dort 42. `blattHoehe` setzt den Wert deshalb höher.
    var tapSize: CGFloat { get { self[TapSizeKey.self] } set { self[TapSizeKey.self] = newValue } }
    /// Wo das Zeichen eines `InfoButton` in seiner Tippfläche steht. Gesetzt mit `infoAtEdge()`.
    internal var infoAlignment: Alignment { get { self[InfoAlignmentKey.self] } set { self[InfoAlignmentKey.self] = newValue } }
}

private struct TapArea: ViewModifier {
    @Environment(\.tapSize) private var size
    let isWide: Bool, isSquare: Bool, maxWidth: CGFloat?, alignment: Alignment

    @ViewBuilder func body(content: Content) -> some View {
        if isSquare { content.frame(width: size, height: size, alignment: alignment).contentShape(.rect) } else {
            content.frame(minWidth: isWide ? size : nil, maxWidth: maxWidth, minHeight: size, alignment: alignment).contentShape(.rect)
        }
    }
}

public extension View {
    /// Mindestens so hoch wie eine Tippfläche, mit `isWide` auch so breit. Gehört in den Knopf hinein, außen vergrößert es nichts.
    func tapArea(isWide: Bool = false, maxWidth: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(TapArea(isWide: isWide, isSquare: false, maxWidth: maxWidth, alignment: alignment))
    }
    /// Genau eine Tippfläche groß, für Zeichen.
    func tapSquare(alignment: Alignment = .center) -> some View { modifier(TapArea(isWide: true, isSquare: true, maxWidth: nil, alignment: alignment)) }
    /// Für ein „i“ ganz rechts in einer Zeile: Das Zeichen schließt mit dem Rand der Karte ab, die Tippfläche bleibt. `SectionHeader` macht es von selbst.
    func infoAtEdge() -> some View { environment(\.infoAlignment, .trailing) }

    /// Höhe eines Blatts, einziger Weg dorthin. In niedrigen Blättern sind die Tippflächen um so viel höher, wie iOS sie verkleinert.
    func blattHoehe(_ detents: Set<PresentationDetent>) -> some View {
        environment(\.tapSize, detents == [.large] ? 44 : 47).presentationDetents(detents)
    }
}
#endif
