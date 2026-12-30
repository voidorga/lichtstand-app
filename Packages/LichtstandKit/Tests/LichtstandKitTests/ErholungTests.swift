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

    /// Sicher erst mit fünf Nächten zum Vergleich. Was vorher gilt, steht in `RingeTests`.
    @Test func sicherAbFuenfVergleichsnaechten() {
        let out = run(history(7)), days = (0..<7).map { out.days[DayKey(number: lastDay.number - 6 + $0)]! }
        #expect(days.map { $0.recovery != nil } == [false, false, false, false, false, true, true])
        #expect(abs(days[6].recovery!.baselineCoverage - 0.2) < 1e-9)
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

    /// Ohne HRV oder ohne Puls kein Wert, dafür der Grund. Der Rest des Tages steht trotzdem da.
    @Test func ohneHRVOderPulsKeinWert() {
        let cases: [((inout DayRecord) -> Void, RecoveryGap)] = [
            ({ $0.overnightHRV = nil; $0.hrv = [] }, .variability),
            ({ $0.overnightHeartRate = nil; $0.heartRate = [] }, .pulse),
            ({ $0.overnightHRV = nil; $0.hrv = []; $0.overnightHeartRate = nil; $0.heartRate = [] }, .heart),
            ({ $0.sleep = nil }, .night),
        ]
        for (change, gap) in cases {
            let report = today(40, change)
            #expect(report.recovery == nil && report.recoveryGap == gap && report.load != nil && !report.vitals.isEmpty, "\(gap)")
        }
        #expect(today().recoveryGap == nil)
        #expect(today(1).recoveryGap == .comparison(5)); #expect(today(2).recoveryGap == .comparison(4)); #expect(today(6).recovery != nil)
    }

    /// Fehlen Atmung, Temperatur und Sauerstoff, zählen sie wie in einer normalen Nacht. HRV, Puls und Schlaf behalten ihr Gewicht.
    @Test func fehlendeKleineWerteVerschiebenNichts() {
        for hrv in [30.0, 56, 60, 90] {
            let full = today { $0.overnightHRV = hrv; $0.oxygenSaturation = 0.965 }.recovery!
            let bare = today { $0.overnightHRV = hrv; $0.respiratoryRate = nil; $0.wristTemperature = nil; $0.oxygenSaturation = nil }.recovery!
            #expect(abs(full.score - bare.score) < 0.5, "\(hrv)"); #expect(bare.parts.map(\.id) == ["hrv", "heartRate", "sleep"])
            #expect(bare.parts.map(\.weight) == Array(full.parts.map(\.weight).prefix(3)) && abs(totalWeight(full.parts) - 1) < 1e-9)
        }
    }

    @Test func hrvUndPulsZaehlenGleich() {
        let parts = today().recovery!.parts, hrv = parts.first { $0.id == "hrv" }!, pulse = parts.first { $0.id == "heartRate" }!
        #expect(hrv.weight == pulse.weight && hrv.weight + pulse.weight > 0.5)
    }

    /// Eine ganz normale Nacht liegt klar über der Stufengrenze 70, auch mit etwas schwächerem oder sehr gutem Schlaf.
    @Test func normaleNachtLiegtNichtAufDerGrenze() {
        for sleep in [70.0, 78, 85, 95] {
            let heart = RecoveryModel.Weight.hrv + RecoveryModel.Weight.heartRate, small = 1 - heart - RecoveryModel.Weight.sleep
            let score = heart * RecoveryModel.points(z: 0) + RecoveryModel.Weight.sleep * sleep + small * RecoveryModel.normal
            #expect(score > 71.5 && score < 83, "\(sleep): \(score)")
        }
    }

    /// Je weniger Messungen, desto schwächer zählt dieselbe Abweichung, für beide Maße. Ohne bekannte Anzahl zählt sie voll.
    @Test func wenigeMessungenDaempfen() {
        func points(_ count: Int?, _ value: Double) -> Double {
            run(history(40) { $1.overnightRMSSD = $0 == 0 ? value : 60 + Double($0 % 7); $1.overnightSeries = $0 == 0 ? count : 4 }).days[lastDay]!.recovery!.parts.first { $0.id == "hrv" }!.points
        }
        let low = [1, 2, 4, 8, nil].map { points($0, 57) }, high = [1, 2, 4, 8, nil].map { points($0, 70) }
        #expect(zip(low, low.dropFirst()).allSatisfy { $0 > $1 }, "\(low)"); #expect(zip(high, high.dropFirst()).allSatisfy { $0 < $1 }, "\(high)")
        #expect(RecoveryModel.damped(-3, measurements: 1) == -1); #expect(RecoveryModel.damped(-3, measurements: 0) == -3)
        func sdnn(_ hours: [Double]) -> Double {
            today { r in r.overnightHRV = 50; r.hrv = hours.map { Sample(at(r.day, $0), 50) } }.recovery!.parts.first { $0.id == "hrv" }!.points
        }
        #expect(sdnn([3]) > sdnn([1, 2, 3, 4, 5])); #expect(sdnn([1, 2, 3, 4, 5]) > sdnn([]))
    }

    /// Der Puls im Schlaf zählt nur einmal: Die Pulsabsenkung ändert den Schlafwert, aber nicht die Erholung.
    @Test func pulsabsenkungZaehltNichtDoppelt() {
        func report(waking: Double) -> DayReport {
            run(history(40) { offset, r in if offset <= 1 { let own = record(r.day, wakingPulse: waking); r.heartRate = own.heartRate } }).days[lastDay]!
        }
        let strong = report(waking: 75), weak = report(waking: 54)
        #expect(strong.sleep!.score! > weak.sleep!.score! + 2); #expect(abs(strong.recovery!.score - weak.recovery!.score) < 1e-9)
        #expect(weak.recovery!.parts.first { $0.id == "sleep" }!.valueText == "\(Text.number(weak.sleep!.score!)) %")
    }

    /// Einzelne gestörte Nächte in den 60 Tagen davor verschieben Vergleich und Bereich kaum.
    @Test func gestoerteNaechteVerschiebenDenVergleichKaum() {
        func night(_ disturbed: Set<Int>) -> DayReport {
            run(history(61) { offset, r in r.overnightHRV = offset == 0 ? 52 : disturbed.contains(offset) ? 190 : 60 * exp(0.15 * sin(Double(offset) * 1.7)) }).days[lastDay]!
        }
        let clean = night([]), bad = night([5, 21, 40])
        #expect(abs(clean.recovery!.score - bad.recovery!.score) < 3, "\(clean.recovery!.score) \(bad.recovery!.score)")
        let a = clean.vitals.first { $0.kind == .hrv }!, b = bad.vitals.first { $0.kind == .hrv }!
        #expect(abs(a.usual! - b.usual!) < 2 && abs(a.low! - b.low!) < 3, "\(a.low!) \(b.low!)")
        #expect(Stats.robust([], prior: 1) == nil); #expect(Stats.robust([7], prior: 1) == Stats(count: 1, mean: 7, deviation: 0))
    }

    @Test func gleicheWerteErgebenNormalwert() {
        // Streuung 0: z = 0, also 67 Punkte statt Division durch 0.
        #expect(abs(today().recovery!.parts.first { $0.id == "hrv" }!.points - 67) < 1e-6)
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
        guard case .estimated(let early) = today(4).ratedRecovery else { Issue.record("nicht geschätzt"); return }
        #expect(early.parts.first { $0.id == "oxygen" }!.comparison == "üblich ab 95 %")
    }

    @Test func stuetzeBrauchtPunkte() {
        let high = today { $0.overnightHRV = 70 }.recovery!
        #expect(high.support?.id == "hrv")                     // über dem Bereich, trotzdem die stärkste Stütze
        let low = today { $0.overnightHRV = 56 }.recovery!
        #expect(low.support?.id != "hrv")                      // im Bereich, kostet aber Punkte
    }

    @Test func pulsImSchlafFolgtDerselbenRegel() {
        func pulse(_ count: Int, _ value: Double) -> Standing {
            let report = today(count) { $0.overnightHeartRate = value }
            let parts = if case .estimated(let early) = report.ratedRecovery { early.parts } else { report.recovery?.parts ?? [] }
            return parts.first { $0.id == "heartRate" }!.standing
        }
        #expect(pulse(40, 53) == .good); #expect(pulse(40, 60) == .attention); #expect(pulse(40, 45) == .okay)
        #expect(pulse(4, 60) == .unknown)      // Bereich entsteht noch, wie bei den Vitalwerten
    }

    @Test func auffaelligeWerteVerweisenAufFachleute() {
        let b = today { $0.respiratoryRate = 18; $0.wristTemperature = 37 }.briefings
        #expect(b.first?.topic == .vitals)
        #expect(b.first!.text.contains("kein Medizinprodukt") && b.first!.text.contains("Arztpraxis"))
    }
}
