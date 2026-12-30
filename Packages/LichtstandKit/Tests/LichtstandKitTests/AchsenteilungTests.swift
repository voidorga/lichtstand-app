import Foundation
import Testing
@testable import LichtstandKit

/// Issue 13: An keinen zwei Linien der Achse steht dieselbe Zahl.
struct AchsenteilungTests {
    private func labels(_ scale: AxisScale) -> [String] { scale.values.map { String(format: "%.\(scale.digits)f", $0) } }

    @Test(arguments: [0.1, 0.17, 0.2, 0.25, 0.4, 1, 2, 2.9, 3, 7, 20, 400, 12_000])
    func jedeLinieTraegtEineAndereZahl(height: Double) {
        for low in [0, 0.03, 7.42, 35.55, 71.3, 9_876.5] {
            for maximum in [4, 5] {
                let scale = AxisScale(low...(low + height), maximum: maximum), shown = labels(scale)
                #expect(Set(shown).count == shown.count && shown.count <= maximum && !shown.isEmpty, "\(low), \(height): \(shown)")
                if maximum == 5 { #expect(shown.count >= 2, "\(low), \(height): \(shown)") }
                #expect(!shown.contains { $0.hasPrefix("-") }, "\(low), \(height): \(shown)")
                // Die Zahl an der Linie ist ihr wirklicher Wert, nicht gerundet.
                for (value, text) in zip(scale.values, shown) { #expect(abs((Double(text) ?? .nan) - value) < 1e-6) }
            }
        }
    }

    @Test func minutenOhneNachkommastelle() {
        let still = AxisScale(29...31, wholeSteps: true), zero = AxisScale(0...2, wholeSteps: true)
        #expect(still.values == [29, 30, 31] && still.digits == 0)
        #expect(zero.values == [0, 1, 2] && zero.digits == 0)
    }

    /// Eine −0 stünde als „-0“ an der Achse.
    @Test(arguments: [0, -0.3, -2.4]) func nullOhneVorzeichen(low: Double) {
        let zeros = AxisScale(low...2).values.filter { $0 == 0 }
        #expect(zeros.count == 1 && zeros.allSatisfy { $0.sign == .plus })
    }

    @Test func ohneHoehe() {
        #expect(AxisScale(5...5).values.isEmpty)
        #expect(AxisScale(0...Double.infinity).values.isEmpty)
    }
}
