import Foundation
import Testing
@testable import LichtstandKit

struct NeigungTests {
    /// Nimmt die Messungen auf und zählt, wie oft neu gezeichnet wird.
    private func redraws(_ tilt: inout GlassTilt, _ values: [Double]) -> Int {
        var count = 0
        for value in values where tilt.take(gravityX: value) { count += 1 }
        return count
    }

    @Test func lichtBleibtOben() {
        #expect(GlassTilt.target(gravityX: 0) == 0)
        // Rechte Seite tiefer: Das Licht wandert nach links, und umgekehrt genauso weit.
        #expect(GlassTilt.target(gravityX: 0.2) < -0.4)
        #expect(GlassTilt.target(gravityX: -0.2) == -GlassTilt.target(gravityX: 0.2))
        // Mehr Neigung schiebt es weiter, aber nie über den Rand.
        #expect(GlassTilt.target(gravityX: 0.5) < GlassTilt.target(gravityX: 0.2))
        #expect(GlassTilt.target(gravityX: 1) > -1)
    }

    @Test func stelleAufDerKarte() {
        #expect(GlassTilt.center(0) == 0.5)
        #expect(GlassTilt.center(-1) > 0 && GlassTilt.center(1) < 1)
        #expect(GlassTilt.center(9) == GlassTilt.center(1))
    }

    @Test(arguments: [GlassLevel.weakest, .standard, .strongest]) func ruhigeHandZeichnetNichtsNeu(level: GlassLevel) {
        var tilt = GlassTilt(level: level)
        let hand: [Double] = (0..<500).map { 0.012 * sin(Double($0)) }
        let count = redraws(&tilt, hand)
        #expect(count == 0)
        #expect(tilt.place == 0)
    }

    @Test(arguments: [GlassLevel.weakest, .standard, .strongest]) func wandertSanftUndKommtZurRuhe(level: GlassLevel) {
        var tilt = GlassTilt(level: level)
        let goal = GlassTilt.target(gravityX: 0.3, level: level)
        var last = 0.0, steps: [Double] = []
        for _ in 0..<100 {
            _ = tilt.take(gravityX: 0.3)
            steps.append(abs(tilt.place - last)); last = tilt.place
        }
        // Kein Sprung, kein Überschwingen, nach einer halben Sekunde fast da.
        #expect(steps.allSatisfy { $0 <= abs(goal) * GlassTilt.share + 0.0001 })
        #expect(steps.prefix(Int(GlassTilt.rate / 2)).reduce(0, +) > abs(goal) * 0.9)
        #expect(tilt.place >= goal && abs(tilt.place - goal) <= tilt.calm)
        // Danach steht es, solange die Hand ruhig bleibt.
        let count = redraws(&tilt, [Double](repeating: 0.303, count: 100))
        #expect(count == 0)
    }

    @Test func langsamesKippenGehtNichtVerloren() {
        var tilt = GlassTilt()
        let slow: [Double] = (0...1000).map { 0.4 * Double($0) / 1000 }
        let count = redraws(&tilt, slow)
        #expect(count > 0)
        #expect(abs(tilt.place - GlassTilt.target(gravityX: 0.4)) <= tilt.threshold)
    }

    @Test func unbrauchbareMessung() {
        var tilt = GlassTilt()
        let count = redraws(&tilt, [.nan, .infinity, -.infinity])
        #expect(count == 0)
        #expect(tilt.place == 0 && GlassTilt.target(gravityX: .nan) == 0)
    }
}
