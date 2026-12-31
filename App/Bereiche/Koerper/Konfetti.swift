import LichtstandUI
import SwiftUI

/// Ein kurzer Schub Konfetti, beim biologischen Alter aus der Mitte der Zahl, nach dem Training aus der Kugel. Die Zeit läuft gleichmäßig von 0 bis 1, am Anfang und am Ende ist nichts zu sehen.
struct Konfetti: View, Animatable {
    static let duration = 2.8
    var time: Double
    /// Höhe, aus der es kommt. Fehlt sie, ist es die Zahl beim biologischen Alter.
    var top: CGFloat?
    var colors: [Color] = [Theme.accent, Theme.recovery, Theme.load, Theme.today, Theme.text]

    nonisolated var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    private struct Piece { let angle: Double, speed: Double, spin: Double, tilt: Double, size: Double, delay: Double, tone: Int, isRound: Bool }

    /// Immer dieselbe Verteilung, sonst sprängen die Teile bei jedem Bild.
    private static let pieces: [Piece] = {
        var state: UInt64 = 0x9E37_79B9
        func next(_ range: ClosedRange<Double>) -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return range.lowerBound + Double(state >> 40) / Double(1 << 24) * (range.upperBound - range.lowerBound)
        }
        return (0..<90).map { index in
            Piece(angle: next(-1.25...1.25), speed: next(330...980), spin: next(-7...7), tilt: next(0...(2 * .pi)), size: next(5...9), delay: next(0...0.12), tone: index, isRound: index % 4 == 0)
        }
    }()

    var body: some View {
        Canvas { context, size in
            guard time > 0, time < 1 else { return }
            // Dort steht die Zahl.
            let start = CGPoint(x: size.width / 2, y: top ?? min(size.height * 0.33, 300))
            for piece in Self.pieces { draw(piece, from: start, in: context) }
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
        #if DEBUG
        // Damit der Bedientest merkt, wenn es ausbleibt.
        .overlay { if Pruefansicht.holdsConfetti, time > 0 { Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel("Konfetti fliegt").allowsHitTesting(false) } }
        #endif
    }

    /// Schneller Schub nach oben und zur Seite, die Luft bremst, dann sinken die Teile und verblassen.
    private func draw(_ piece: Piece, from start: CGPoint, in context: GraphicsContext) {
        let age = time * Self.duration - piece.delay
        guard age > 0 else { return }
        let way = piece.speed * (1 - exp(-2.6 * age)) / 2.6
        var copy = context
        let across: Double = way * sin(piece.angle), up: Double = way * cos(piece.angle), fall: Double = 95 * age * age
        copy.translateBy(x: start.x + across, y: start.y - up + fall)
        copy.rotate(by: .radians(piece.tilt + piece.spin * age))
        // Dreht sich im Raum: mal breit, mal schmal.
        copy.scaleBy(x: 1, y: piece.isRound ? 1 : max(0.15, abs(cos(piece.tilt + 1.6 * piece.spin * age))))
        copy.opacity = min(age / 0.08, 1) * min((1 - time) / 0.35, 1)
        let box = CGRect(x: -piece.size / 2, y: -piece.size * 0.35, width: piece.size, height: piece.isRound ? piece.size : piece.size * 0.7)
        copy.fill(piece.isRound ? Path(ellipseIn: box) : Path(roundedRect: box, cornerRadius: 1.5), with: .color(colors[piece.tone % colors.count]))
    }
}
