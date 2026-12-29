import Foundation
import Testing
@testable import LichtstandKit

@Suite struct ErholungTests {
    @Test func hoehereHRVUndNiedrigererPulsSindBesser() {
        let hrv = [54.0, 57, 60, 63, 66].map { v in today { $0.overnightHRV = v }.recovery!.score }
        for (a, b) in zip(hrv, hrv.dropFirst()) { #expect(b > a) }
        let pulse = [50.5, 51.3, 52, 52.8, 53.6].map { v in today { $0.overnightHeartRate = v }.recovery!.score }
        for (a, b) in zip(pulse, pulse.dropFirst()) { #expect(b < a) }
    }

    @Test func fieberUndSchnelleAtmungSenken() {
        let normal = today().recovery!.score
        #expect(today { $0.wristTemperature = 36.5 }.recovery!.score < normal)
        #expect(today { $0.respiratoryRate = 17 }.recovery!.score < normal)
        #expect(today { $0.oxygenSaturation = 0.91 }.recovery!.score < normal)
    }

    @Test func brauchtZweiNaechteBasis() {
        let out = run(history(4))
        let days = (0..<4).map { out.days[DayKey(number: lastDay.number - 3 + $0)]! }
        #expect(days[0].recovery == nil); #expect(days[1].recovery == nil)
        #expect(days[2].recovery != nil)
        #expect(abs(days[3].recovery!.baselineCoverage - 0.1) < 1e-9)
        #expect(today(70).recovery!.baselineCoverage == 1)
    }

    @Test func bleibtAmTagGleich() {
        let records = history(30), scores = [8.0, 12, 18, 23.9].map { h in run(records, now: at(lastDay, h)).days[lastDay]!.recovery!.score }
        #expect(Set(scores).count == 1)
        // Der Ruhepuls aus Health ändert sich tagsüber und darf den Morgenwert nicht verschieben.
        var changed = records; changed[lastDay]!.restingHeartRate = 63
        #expect(run(changed).days[lastDay]!.recovery!.score == scores[0])
    }

    @Test func ohneUhrInDerNachtKeinWert() {
        let r = today { $0.overnightHRV = nil; $0.overnightHeartRate = nil; $0.restingHeartRate = nil; $0.heartRate = []; $0.hrv = [] }
        #expect(r.recovery == nil); #expect(r.sleep != nil)
    }

    @Test func fehlendeHRVWirdUmverteilt() {
        let parts = today { $0.overnightHRV = nil; $0.hrv = [] }.recovery!.parts
        #expect(!parts.contains { $0.id == "hrv" })
        #expect(abs(totalWeight(parts) - 1) < 1e-9)
    }

    @Test func gleicheWerteErgebenNormalwert() {
        // Streuung 0: z = 0, also 58 Punkte statt Division durch 0.
        #expect(abs(today().recovery!.parts.first { $0.id == "hrv" }!.points - 58) < 1e-6)
    }

    /// Was selbst „wie üblich“ sagt, steht im Gespräch nicht unter „Das kostet dich am meisten“.
    @Test func ueblicherWertBremstNicht() {
        let usual = today().recovery!.parts.first { $0.id == "hrv" }!, low = today { $0.overnightHRV = 40 }.recovery!.parts.first { $0.id == "hrv" }!
        #expect(usual.isUsual); #expect(!low.isUsual)
    }

    @Test func vitalwerteMitNormalbereich() {
        let v = today { $0.respiratoryRate = 18 }.vitals
        #expect(v.count == VitalReport.Kind.allCases.count)
        let rr = v.first { $0.kind == .respiratoryRate }!
        #expect(rr.standing == .attention); #expect(rr.low! < 14 && rr.high! > 14); #expect(rr.history.count == 30)
        #expect(v.first { $0.kind == .oxygenSaturation }!.value == 97)
        #expect(today(4).vitals.first { $0.kind == .hrv }!.standing == .unknown)
        #expect(today { $0.wristTemperature = nil }.vitals.first { $0.kind == .wristTemperature }!.value == nil)
    }

    /// Issue 24: Derselbe Wert steht in „Erholung“ und unter „Vitalwerte“ nie verschieden eingeordnet da.
    @Test func eineEinordnungJeVitalwert() {
        let cases: [(part: String, kind: VitalReport.Kind, values: [Double], set: (inout DayRecord, Double) -> Void)] = [
            ("hrv", .hrv, [30, 40, 50, 54, 56, 58, 60, 62, 65, 70, 90], { $0.overnightHRV = $1 }),
            ("heartRate", .restingHeartRate, [44, 48, 50, 52, 53, 54, 55, 56, 57, 60, 70], { $0.overnightHeartRate = $1 }),
            ("respiration", .respiratoryRate, [11, 13, 13.8, 14, 14.2, 14.4, 15, 18], { $0.respiratoryRate = $1 }),
            ("temperature", .wristTemperature, [34.8, 35.4, 35.5, 35.6, 35.7, 36, 37], { $0.wristTemperature = $1 }),
            ("oxygen", .oxygenSaturation, [0.88, 0.91, 0.93, 0.95, 0.96, 0.97, 0.99], { $0.oxygenSaturation = $1 }),
        ]
        for item in cases {
            var seen: Set<Standing> = []
            for value in item.values {
                let report = today { item.set(&$0, value) }
                let part = report.recovery!.parts.first { $0.id == item.part }!, vital = report.vitals.first { $0.kind == item.kind }!
                #expect(part.standing == vital.standing, "\(item.part) \(value)")
                seen.insert(part.standing)
            }
            #expect(seen.contains(.good) && seen.contains(.attention), "\(item.part)")
        }
        // Ohne Nächte mit Uhr gilt dasselbe für den Ruhepuls aus Apple Health.
        for value in [44.0, 52, 54, 57, 70] {
            let report = run(history(40) { offset, r in r.overnightHeartRate = nil; r.heartRate = []; if offset == 0 { r.restingHeartRate = value } }).days[lastDay]!
            let part = report.recovery!.parts.first { $0.id == "heartRate" }!, vital = report.vitals.first { $0.kind == .restingHeartRate }!
            #expect(part.standing == vital.standing && vital.value == value, "\(value)")
        }
    }

    /// Im üblichen Bereich, aber unter dem Schnitt: drückt den Wert, gilt aber nicht als auffällig.
    @Test func imBereichDruecktOhneAuffaelligZuSein() {
        let part = today { $0.overnightHRV = 56 }.recovery!.parts.first { $0.id == "hrv" }!
        #expect(part.points < 45); #expect(part.standing == .good); #expect(!part.isUsual)
    }

    /// Der Text neben dem Sauerstoff nennt nie eine Grenze, unter der die feste Schwelle schon warnt.
    @Test func sauerstoffNenntDieGrenzeDieGilt() {
        let records = history(40) { $1.oxygenSaturation = $0 == 0 ? 0.91 : 0.92 }
        let part = run(records).days[lastDay]!.recovery!.parts.first { $0.id == "oxygen" }!
        #expect(part.standing == .attention); #expect(part.comparison == "dein Bereich ab 92 %")
        #expect(today(4).recovery!.parts.first { $0.id == "oxygen" }!.comparison == "üblich ab 95 %")
    }

    @Test func stuetzeBrauchtPunkte() {
        let high = today { $0.overnightHRV = 70 }.recovery!
        #expect(high.support?.id == "hrv")                     // über dem Bereich, trotzdem die stärkste Stütze
        let low = today { $0.overnightHRV = 56 }.recovery!
        #expect(low.support?.id != "hrv")                      // im Bereich, kostet aber Punkte
    }

    @Test func pulsImSchlafFolgtDerselbenRegel() {
        func pulse(_ count: Int, _ value: Double) -> Standing { today(count) { $0.overnightHeartRate = value }.recovery!.parts.first { $0.id == "heartRate" }!.standing }
        #expect(pulse(40, 53) == .good); #expect(pulse(40, 60) == .attention); #expect(pulse(40, 45) == .okay)
        #expect(pulse(4, 60) == .unknown)      // Bereich entsteht noch, wie bei den Vitalwerten
    }

    @Test func auffaelligeWerteVerweisenAufFachleute() {
        let b = today { $0.respiratoryRate = 18; $0.wristTemperature = 37 }.briefings
        #expect(b.first?.topic == .vitals)
        #expect(b.first!.text.contains("kein Medizinprodukt") && b.first!.text.contains("Arztpraxis"))
    }
}
