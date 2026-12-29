import LichtstandUI
import SwiftUI

/// Motiv, das unter dem Bild einer Seite leise bis ans Ende weiterläuft. Jedes Stück ist aus seiner Nummer gewürfelt: keine Kachel, keine Wiederholung, und beim Zurückrollen steht alles wieder da.
enum PagePattern: Equatable {
    /// Beginnt bei `from` Punkten unter dem Seitenanfang und wird über das erste Stück allmählich voll.
    case stars(from: CGFloat)

    /// Wo das erste Stück beginnt. Es liegt noch hinter dem auslaufenden Bild, so gibt es keinen Rand.
    private var start: CGFloat { switch self { case .stars(let from): from } }

    /// Abstand von Stück zu Stück und Höhe eines Stücks. Ist es höher als der Abstand, laufen die Stücke ineinander.
    var step: CGFloat { switch self { case .stars: 200 } }
    var height: CGFloat { switch self { case .stars: 200 } }

    /// Abstand der Stücke vom Seitenanfang.
    func top(of piece: Int) -> CGFloat { start + CGFloat(piece) * step }

    /// Die Deckkraft eines ganzen Stücks.
    func strength(of piece: Int) -> Double {
        switch self { case .stars: 1 }
    }

    /// Welche Stücke auf einem Ausschnitt der Seite liegen, mit je einem Stück Vorrat.
    func pieces(from top: CGFloat, height visible: CGFloat) -> ClosedRange<Int> {
        let first = max(0, Int(((top - start - height) / step).rounded(.down)) - 1)
        return first...max(first, Int(((top + visible - start) / step).rounded(.up)) + 1)
    }

    func draw(_ piece: Int, in context: GraphicsContext, size: CGSize, color: Color) {
        switch self { case .stars: Self.stars(piece, in: context, size: size) }
    }

    /// Kleine, matte Sterne. Menge, Größe und Helligkeit stehen nur hier.
    private static func stars(_ piece: Int, in context: GraphicsContext, size: CGSize) {
        var dice = Dice(piece, salt: 5)
        for _ in 0..<Int(dice.roll(34, 58)) {
            let x = dice.roll(0, size.width), y = dice.roll(1.5, size.height - 1.5), light = pow(dice.roll(0, 1), 4), radius = 0.5 + 0.8 * light
            let fade: Double = piece == 0 ? y / Double(size.height) : 1
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)), with: .color(Theme.text.opacity((0.18 + 0.37 * light) * fade)))
        }
    }

    /// Zufall, der zur selben Nummer immer dasselbe liefert (SplitMix64).
    struct Dice {
        private var state: UInt64
        init(_ piece: Int, salt: UInt64) { state = (UInt64(truncatingIfNeeded: piece) &+ 1) &* 0x9E37_79B9_7F4A_7C15 ^ (salt &* 0xBF58_476D_1CE4_E5B9) }
        mutating func roll(_ low: Double, _ high: Double) -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            mixed ^= mixed >> 31
            return low + (high - low) * Double(mixed >> 11) / Double(UInt64(1) << 53)
        }
    }
}

/// Wie weit eine Seite gerollt ist. Eigener Typ, damit beim Rollen nur der Hintergrund neu entsteht und nicht die Seite.
@Observable @MainActor final class ScrollPlace { var y: CGFloat = 0 }

/// Das Motiv unter dem Bild, in Blöcken fester Höhe. Jeder Block wird einmal gezeichnet und beim Rollen nur verschoben. Fehlt bei „Transparenz reduzieren“ und erhöhtem Kontrast.
/// Vier feste Plätze statt `ForEach` und `GeometryReader`: Damit hing die Schlafseite, SwiftUI rechnete neben dem `TimelineView` der funkelnden Sterne endlos. Das prüft `testRechenzeit`.
struct PagePatternLayer: View {
    let pattern: PagePattern, color: Color, place: ScrollPlace
    @Environment(\.accessibilityReduceTransparency) private var reducesTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var isHidden: Bool {
        #if DEBUG
        if Pruefansicht.reducesTransparency { return true }
        #endif
        return reducesTransparency || contrast == .increased
    }

    var body: some View {
        if !isHidden {
            Color.clear
                .overlay(alignment: .top) {
                    ZStack(alignment: .top) { block(at: 0); block(at: 1); block(at: 2); block(at: 3) }
                }
                .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// Der Block, der gerade auf diesem Platz liegt. Verlässt einer oben den Bildschirm, rückt sein Platz unten nach.
    private func block(at slot: Int) -> some View {
        let first = Int((place.y / PatternBlock.height).rounded(.down)), number = first + ((slot - first) % 4 + 4) % 4
        return PatternBlock(pattern: pattern, number: number, color: color).equatable()
            .frame(height: PatternBlock.height)
            .offset(y: CGFloat(number) * PatternBlock.height - place.y)
            // Ein Block, der unten nachrückt, fliegt nie sichtbar durchs Bild.
            .animation(nil, value: number)
    }
}

/// Ein Block der Seite mit allen Stücken, die hineinragen. Gleich, solange Nummer und Farbe gleich sind, dann zeichnet SwiftUI ihn nicht neu.
private struct PatternBlock: View, Equatable {
    /// Drei Blöcke sind höher als jedes iPhone, der vierte ist der angeschnittene am Rand.
    static let height: CGFloat = 340
    let pattern: PagePattern, number: Int, color: Color
    var body: some View {
        Canvas { context, size in
            let top = CGFloat(number) * Self.height
            for piece in pattern.pieces(from: top, height: Self.height) {
                let y = pattern.top(of: piece) - top
                guard y < Self.height, y + pattern.height > 0 else { continue }
                var part = context
                part.opacity = pattern.strength(of: piece)
                part.translateBy(x: 0, y: y)
                pattern.draw(piece, in: part, size: CGSize(width: size.width, height: pattern.height), color: color)
            }
        }
    }
}
