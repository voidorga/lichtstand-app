import Foundation
import Testing
@testable import LichtstandKit

struct KachelwertTests {
    @Test(arguments: [("62 ms", "62", "ms"), ("14,2/min", "14,2", "/min"), ("+0,2 °C", "+0,2", "°C"), ("97 %", "97", "%"), ("12 Min. wach", "12", "Min. wach")])
    func zahlUndEinheitGetrennt(text: String, number: String, unit: String) {
        let value = TileValue(text)
        #expect(value.number == number && value.unit == unit)
    }

    @Test(arguments: ["6 Std. 25 Min.", "1 Std. 5 Min. wach", "42", "–"]) func zweiZahlenBleibenZusammen(text: String) {
        #expect(TileValue(text).number == text && TileValue(text).unit == nil)
    }

    @Test func pulsImSchlafIstKeinRuhepuls() {
        func part(_ name: RecoveryReport.PartName) -> ScorePart { ScorePart(id: "heartRate", name: name.rawValue, points: 50, weight: 0.2, valueText: "52 S/min", standing: .good) }
        #expect(part(.restingHeartRate).vital == .restingHeartRate)
        #expect(part(.sleepingHeartRate).vital == nil)
    }
}
