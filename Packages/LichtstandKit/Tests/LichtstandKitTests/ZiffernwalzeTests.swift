import Foundation
import Testing
@testable import LichtstandKit

@Suite struct ZiffernwalzeTests {
    private func wheels(_ reel: DigitReel) -> [DigitReel.Wheel] { reel.signs.compactMap(\.wheel) }

    @Test(arguments: ["36,9", "30,0", "18,1", "99,9", "104,5"]) func endetGenauAufDerZahl(text: String) {
        let reel = DigitReel(text)
        let shown = reel.signs.map { sign in
            switch sign {
            case .mark(let mark): mark
            case .digit(let wheel): String(Int(wheel.position(at: 1)) % 10)
            }
        }
        #expect(shown.joined() == text)
        #expect(wheels(reel).allSatisfy { $0.position(at: 1) == $0.position(at: 1).rounded() && $0.speed(at: 1) == 0 })
        #expect(reel.progress(at: 0) == 0 && reel.progress(at: 1) == 1)
    }

    @Test func wirdLangsamerUndHaeltVonLinks() {
        let all = wheels(DigitReel("36,9"))
        for wheel in all {
            let places = (0...100).map { wheel.position(at: Double($0) / 100) }, steps = zip(places.dropFirst(), places).map(-)
            #expect(steps.allSatisfy { $0 >= 0 }); #expect(zip(steps.dropFirst(), steps).allSatisfy { $0 <= $1 + 1e-9 })
        }
        let stops = all.map { wheel in (0...100).first { wheel.speed(at: Double($0) / 100) == 0 }! }
        #expect(stops == stops.sorted() && Set(stops).count == 3 && stops.last == 100)
    }

    /// Zu spüren ist es nie dichter als vorher, und nichts fällt mit dem Schluss zusammen.
    @Test(arguments: ["36,9", "30,0", "104,5"]) func haptikWirdLangsamer(text: String) {
        let reel = DigitReel(text), gaps = zip(reel.ticks.dropFirst(), reel.ticks).map(-)
        #expect(reel.ticks.count > 15 && reel.ticks.first! >= 0 && reel.ticks.last! < 0.85)
        #expect(zip(gaps.dropFirst(), gaps).allSatisfy { $0 >= $1 - 1e-9 }); #expect(gaps.last! > 3 * gaps.first!)
        #expect(reel.tickCount(at: 1) == reel.ticks.count)
    }

    @Test func ohneZiffer() { #expect(DigitReel("–").progress(at: 0) == 1 && DigitReel("–").tickCount(at: 1) == 0) }
}
