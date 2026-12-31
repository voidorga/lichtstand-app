import LichtstandUI
import SwiftUI

/// Konfetti nach dem Training: Es fällt von oben und kommt rund um Kugel und Titel zur Ruhe, dann sinkt es weiter und verblasst.
/// Die Zeit läuft gleichmäßig von 0 bis 1, am Anfang und am Ende ist nichts zu sehen.
struct KraftKonfetti: View, Animatable {
    static let duration = 3.2
    var time: Double

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    /// `across`: Anteil der Breite.
    private struct Piece { let across: Double, top: Double, turn: Double, delay: Double, tone: Int, isRound: Bool }

    /// Verteilung aus dem Entwurf. In der Mitte stehen Kugel und Titel, dort bleibt nichts liegen.
    private static let pieces: [Piece] = (0..<64).compactMap { index in
        let across = (4 + 37 * index) % 96, top = (4 + 29 * index) % 180
        guard top < 34 || !(24...70).contains(across) else { return nil }
        return Piece(across: Double(across) / 100, top: Double(top), turn: Double(47 * index % 360), delay: 0.07 * Double(index % 8), tone: index, isRound: index % 4 == 0)
    }
    private static let fall = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.7), endControlPoint: UnitPoint(x: 0.3, y: 1))

    var body: some View {
        Canvas { context, size in
            guard time > 0, time < 1 else { return }
            for piece in Self.pieces { draw(piece, width: size.width, in: context) }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        #if DEBUG
        // Damit der Bedientest merkt, wenn es ausbleibt.
        .overlay { if Pruefansicht.holdsConfetti, time > 0 { Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel("Konfetti fliegt").allowsHitTesting(false) } }
        #endif
    }

    private func draw(_ piece: Piece, width: Double, in context: GraphicsContext) {
        let age: Double = time * Self.duration - piece.delay
        guard age > 0 else { return }
        let fallen: Double = Self.fall.value(at: min(age / 1.5, 1)), end: Double = max(0, (time - 0.65) / 0.35)
        let size = piece.isRound ? CGSize(width: 6, height: 6) : CGSize(width: 9, height: 5)
        let halfWidth = Double(size.width) / 2, halfHeight = Double(size.height) / 2
        let above: Double = 190 * (1 - fallen), sunk: Double = 46 * end * end
        let x: Double = piece.across * width + halfWidth
        let y: Double = piece.top + halfHeight - above + sunk
        var copy = context
        copy.translateBy(x: x, y: y)
        let turned: Double = piece.turn + 220 * (1 - fallen) + 60 * end * end
        copy.rotate(by: .degrees(turned))
        copy.opacity = fallen * (1 - end)
        let box = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), colors = Theme.Fitness.confetti
        copy.fill(piece.isRound ? Path(ellipseIn: box) : Path(roundedRect: box, cornerRadius: 1.5), with: .color(colors[piece.tone % colors.count]))
    }
}
