import Foundation
import Testing
@testable import LichtstandKit

@Suite struct SchlafTests {
    func score(_ s: SleepSession) -> Double { today { $0.sleep = s }.sleep!.score! }

    @Test func mehrSchlafGibtMehrPunkte() {
        let scores = [3.0, 4, 5, 6, 7, 7.5, 8].map { score(sleep(until: at(lastDay, 7), hours: $0)) }
        for (a, b) in zip(scores, scores.dropFirst()) { #expect(b > a) }
        #expect(scores[0] < 50); #expect(scores[6] > 85)
    }

    @Test func wachphasenTiefUndREMWirken() {
        let calm = score(sleep(until: at(lastDay, 7), hours: 7.5))
        #expect(score(sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 60, awakenings: 4)) < calm)
        #expect(score(sleep(until: at(lastDay, 7), hours: 7.5, deep: 3)) < calm)
        #expect(score(sleep(until: at(lastDay, 7), hours: 7.5, rem: 4)) < calm)
    }

    @Test func gewichteErgebenImmerEins() {
        for (s, count) in [(sleep(until: at(lastDay, 7), hours: 7), 7), (sleep(until: at(lastDay, 7), hours: 7, stages: false), 3)] {
            let parts = today { $0.sleep = s }.sleep!.allParts
            #expect(parts.count == count)
            #expect(abs(totalWeight(parts) - 1) < 1e-9)
        }
    }

    @Test func pulsabsenkungFehltOhneWachpuls() {
        let r = run([lastDay: record(lastDay, samples: false)]).days[lastDay]!
        #expect(!r.sleep!.parts.contains { $0.id == "dip" })
    }

    @Test func pulsabsenkungVonHand() {
        // Wachpuls rund 70, Schlafpuls 52: (70 − 52) / 70 = 26 %.
        let night = today().sleep!.parts.first { $0.id == "dip" }
        #expect(night?.valueText == "26 %")
    }

    /// Auch 10 % geben nicht alle Punkte. Im üblichen Bereich steht der Teil trotzdem nicht unter „Das kostet dich am meisten“.
    @Test func ueblichePulsabsenkungBremstNicht() throws {
        let dip = try #require(today().sleep?.parts.first { $0.id == "dip" })
        #expect(dip.isUsual)
        let low = ScorePart(id: "dip", name: dip.name, points: 60, weight: dip.weight, valueText: "8 %", comparison: "unter den üblichen 10 %", standing: .okay)
        #expect(!low.isUsual)
    }

    @Test func trainingsZaehlenNichtZumWachpuls() {
        let plain = run(history(3)).days[lastDay]!.sleep!.parts.first { $0.id == "dip" }!.valueText
        let trained = run(history(3) { offset, r in
            guard offset == 1 else { return }
            r.workouts = [workout(.running, r.day, from: 18, minutes: 60, pulse: 170)]
            r.heartRate = r.heartRate.map { $0.date >= at(r.day, 18) && $0.date < at(r.day, 19) ? Sample($0.date, 170) : $0 }
        }).days[lastDay]!.sleep!.parts.first { $0.id == "dip" }!.valueText
        #expect(plain == trained)
    }

    @Test func nickerchenSenkenDefizitUndBedarfAberNichtDenScore() {
        func out(_ nap: Bool) -> SleepReport {
            run(history(20) { offset, r in
                r.sleep = sleep(until: at(r.day, 7), hours: 6.5)
                if nap, offset == 0 { r.naps = [SleepSession(segments: [SleepSegment(start: at(r.day, 14), end: at(r.day, 15), stage: .asleep)], isNap: true)] }
            }).days[lastDay]!.sleep!
        }
        let a = out(false), b = out(true)
        #expect(a.score == b.score)
        #expect(b.napMinutes == 60)
        #expect(b.debtMinutes < a.debtMinutes)
        #expect(b.tonight.needMinutes < a.tonight.needMinutes)
        #expect(b.tonight.reasons.contains { $0.contains("Nickerchen") })
    }

    @Test func bedarfNachAlterUndEigenemWert() {
        #expect(SleepGoal(age: 16).recommended == 540); #expect(SleepGoal(age: nil).recommended == 480); #expect(SleepGoal(age: 70).recommended == 450)
        var p = adult; p.sleepNeedOverride = 510
        #expect(today(1, profile: p).sleep!.needMinutes == 510)
    }

    /// Nur die letzten 7 Tage zählen, die neueren mehr.
    @Test func defizitAusSiebenTagen() {
        func need(short offset: Int) -> Double { run(history(20) { if $0 == offset { $1.sleep = sleep(until: at($1.day, 7), hours: 6) } }).days[lastDay]!.sleep!.tonight.needMinutes }
        #expect(need(short: 0) == 510 && need(short: 3) == 495 && need(short: 7) == 480)
        let always = run(history(20) { $1.sleep = sleep(until: at($1.day, 7), hours: 4) }).days[lastDay]!.sleep!
        #expect(always.needMinutes == 570)
    }

    /// Ein Nickerchen zählt einmal: 60 Min. weniger Defizit sind auf vier Nächte 15 Min. weniger Bedarf, nicht mehr.
    @Test func nickerchenZaehltEinmal() {
        func need(_ nap: Double) -> Double {
            run(history(20) { offset, r in
                if offset == 0 { r.sleep = sleep(until: at(r.day, 7), hours: 6) }
                if offset == 0, nap > 0 { r.naps = [SleepSession(segments: [SleepSegment(start: at(r.day, 14), end: at(r.day, 14 + nap / 60), stage: .asleep)], isNap: true)] }
            }).days[lastDay]!.sleep!.tonight.needMinutes
        }
        #expect(need(0) == 510 && need(60) == 495 && need(120) == 480)
    }

    @Test func stufen() {
        let steps: [(Double, Standing)] = [(69.4, .attention), (69.5, .okay), (70, .okay), (85, .okay), (85.4, .okay), (85.5, .good), (100, .good)]
        for (score, standing) in steps { #expect(SleepScore.standing(score) == standing, "\(score)") }
    }

    /// Dauernd kurze Nächte senken weder Ziel noch Vorschlag unter die Empfehlung, lange heben den Vorschlag höchstens bis zum Ende des Bereichs.
    @Test func vorschlagFuerDasSchlafziel() {
        func suggestion(_ hours: Double, nights: Int = 40, pulse: Bool = true) -> Double? {
            run(history(nights) { _, r in
                r.sleep = sleep(until: at(r.day, 7), hours: hours)
                if !pulse { r.overnightHRV = nil; r.overnightHeartRate = nil; r.restingHeartRate = nil; r.heartRate = []; r.hrv = [] }
            }).suggestedSleepGoal
        }
        #expect(suggestion(6) == 480 && suggestion(8.5) == 510 && suggestion(11) == 540)
        #expect(suggestion(8.5, pulse: false) == 510)
        #expect(suggestion(8.5, nights: 13) == nil && suggestion(8.5, nights: 14) == 510)
        #expect(run(history(40) { $1.sleep = sleep(until: at($1.day, 7), hours: 6) }).days[lastDay]!.sleep!.goalMinutes == 480)
        #expect(SleepGoal(age: 30).suggestion(from: []) == nil)
    }

    /// Der Vorschlag allein ändert nichts, und ein gewähltes Ziel bleibt.
    @Test func zielAendertSichNichtVonSelbst() {
        var own = adult; own.sleepNeedOverride = 435
        let records = history(40) { $1.sleep = sleep(until: at($1.day, 7), hours: 8.5) }
        #expect(run(records).days[lastDay]!.sleep!.goalMinutes == 480 && run(records, profile: own).days[lastDay]!.sleep!.goalMinutes == 435)
    }

    @Test func schritteBeimSchlafziel() {
        #expect(SleepGoal.stepped(480, up: true) == 495 && SleepGoal.stepped(480, up: false) == 465)
        #expect(SleepGoal.stepped(487, up: true) == 495 && SleepGoal.stepped(487, up: false) == 480)
        #expect(SleepGoal.stepped(660, up: true) == 660 && SleepGoal.stepped(300, up: false) == 300)
    }

    /// Langes Wachliegen kostet deutlich, ein paar Minuten nichts, und eine kurze Wachphase zählt nicht doppelt.
    @Test func wachliegenKostet() {
        func report(_ minutes: Double, _ count: Int, birth: Int = 1996) -> SleepReport {
            var person = adult; person.birthDate = at(DayKey(year: birth, month: 6, day: 1), 0); person.sleepNeedOverride = 480
            return today(profile: person) { $0.sleep = sleep(until: at(lastDay, 7), hours: 8, awakeMinutes: minutes, awakenings: count) }.sleep!
        }
        func points(_ report: SleepReport, _ id: String) -> Double { report.parts.first { $0.id == id }?.points ?? -1 }
        let short = report(20, 1), long = report(90, 1), broken = report(90, 5), calm = report(0, 1)
        #expect(points(short, "efficiency") > 99.9 && points(short, "continuity") > 99.9)
        #expect(points(long, "efficiency") < 25 && points(long, "continuity") > 99.9)
        #expect(calm.score! - broken.score! > 18)
        // Ab 65 Jahren sind 30 Minuten und zwei Wachphasen normal.
        let older = report(30, 2, birth: 1950), younger = report(30, 2)
        #expect(points(older, "efficiency") > 99.9 && points(older, "continuity") > 99.9)
        #expect(points(younger, "efficiency") < 95 && points(younger, "continuity") < 80)
    }

    /// Bis zu 30 Minuten zum Einschlafen kosten nichts. Uhren messen sie nicht, sonst stünde schlechter da, wer genauer misst.
    @Test func einschlafenKostetNichts() {
        let night = sleep(until: at(lastDay, 7), hours: 8)
        let withLatency = SleepSession(segments: [SleepSegment(start: night.start.addingTimeInterval(-1500), end: night.start, stage: .awake)] + night.segments)
        let points = today { $0.sleep = withLatency }.sleep!.parts.first { $0.id == "efficiency" }?.points ?? 0
        #expect(points > 99.9)
    }

    @Test func belastungErhoehtDenBedarfDerFolgenacht() {
        func out(_ hard: Bool) -> EngineOutput { run(history(20) { if $0 == 1, hard { $1.workouts = [workout(.running, $1.day, from: 17, minutes: 90, pulse: 165)] } }) }
        let calm = out(false), hard = out(true), before = DayKey(number: lastDay.number - 1)
        #expect(hard.days[lastDay]!.sleep!.needMinutes > calm.days[lastDay]!.sleep!.needMinutes)
        // Der Plan vom Vorabend ist genau der Bedarf, an dem die Nacht gemessen wird.
        #expect(hard.days[before]!.sleep!.tonight.needMinutes == hard.days[lastDay]!.sleep!.needMinutes)
    }

    @Test func planPasstZurAufstehzeit() {
        let t = today().sleep!.tonight
        #expect(t.wakeTime == at(DayKey(number: lastDay.number + 1), 7))
        #expect(t.wakeTime.timeIntervalSince(t.bedtime) / 60 >= t.needMinutes)
        #expect(!t.reasons.isEmpty)
    }

    @Test func einschlafzeitNurWennGemessen() {
        #expect(today().sleep!.latencyMinutes == nil)
        let s = sleep(until: at(lastDay, 7), hours: 7)
        let withLatency = SleepSession(segments: [SleepSegment(start: s.start.addingTimeInterval(-900), end: s.start, stage: .awake)] + s.segments)
        #expect(today { $0.sleep = withLatency }.sleep!.latencyMinutes == 15)
    }

    @Test func nurImBettIstKeinSchlaf() {
        let r = today { $0.sleep = SleepSession(segments: [SleepSegment(start: at(lastDay, 0), end: at(lastDay, 7), stage: .inBed)]) }
        #expect(r.sleep == nil); #expect(r.recovery == nil)
    }
}

/// Regelmäßigkeit: Einschlafen und Aufwachen gegen die eigenen üblichen Zeiten.
@Suite struct RegelmaessigkeitTests {
    /// Aufwachzeit je Tag, `offset` 0 ist der letzte Tag.
    private func report(_ count: Int = 20, _ wake: @escaping (Int) -> Double) -> SleepReport {
        run(history(count) { offset, r in r.sleep = sleep(until: at(r.day, wake(offset)), hours: 8) }).days[lastDay]!.sleep!
    }

    private func points(_ report: SleepReport) -> Double { report.regularity?.points ?? -1 }

    @Test func abweichungKostet() {
        let same = report { _ in 7 }, late = report { $0 == 0 ? 8 : 7 }, far = report { $0 == 0 ? 10 : 7 }
        #expect(points(same) > 99.9 && abs(points(late) - 65) < 0.1 && abs(points(far)) < 0.1)
        #expect(late.regularity?.valueText == "1 Std." && same.score! > late.score! && late.score! > far.score!)
        // Eine einzelne späte Nacht davor verschiebt die übliche Zeit nicht.
        let outlier = report { $0 == 3 ? 10 : 7 }
        #expect(points(outlier) > 99.9)
    }

    /// Um Mitternacht zählt der kürzere Weg, nicht 23 Stunden.
    @Test func ueberMitternacht() {
        let around = report { $0 == 0 ? 8.25 : $0 % 2 == 0 ? 7.75 : 8.25 }
        #expect(points(around) >= 90)
    }

    @Test func fehltBeiWenigenNaechten() {
        let few = report(5) { _ in 7 }, enough = report(6) { _ in 7 }
        #expect(few.regularity == nil && enough.regularity != nil)
        #expect(abs(totalWeight(few.parts) - 1) < 1e-9)
    }

    /// Schichtarbeit: Wer wechselt, hat keine übliche Zeit und verliert dafür keine Punkte.
    @Test func fehltBeiSchichten() {
        let shifts = report(28) { ($0 / 5) % 2 == 0 ? 7 : 15 }, steady = report(28) { _ in 15 }
        #expect(shifts.regularity == nil && shifts.score! > 85)
        #expect(points(steady) > 99.9)
    }

    /// Wöchentlicher Wechsel: Im Fenster stehen immer sieben gegen sieben Nächte. Gilt für jeden Abstand der Schichten und jeden Tag der Woche.
    @Test(arguments: [4.0, 7, 8], [0, 3, 6]) func fehltBeimWochenwechsel(gap: Double, start: Int) {
        let shifts = report(28) { (($0 + start) / 7) % 2 == 0 ? 7 : 7 + gap }
        #expect(shifts.regularity == nil && shifts.score! > 85)
    }

    /// Fehlt eine Nacht, überwiegt eine Schicht. Der Wechsel bleibt trotzdem erkannt.
    @Test(arguments: [3.0, 3.5, 4], [3, 10]) func fehltBeimWochenwechselMitLuecke(gap: Double, missing: Int) {
        let shifts = run(history(28) { offset, r in r.sleep = offset == missing ? nil : sleep(until: at(r.day, (offset / 7) % 2 == 0 ? 7 : 7 + gap), hours: 8) }).days[lastDay]!.sleep!
        #expect(shifts.regularity == nil)
    }

    /// Am Wochenende zwei Stunden später ist keine Schichtarbeit: Beide Arten von Nächten werden bewertet.
    @Test func wochenendeZaehltNormal() {
        let workday = report(28) { $0 % 7 == 3 || $0 % 7 == 4 ? 9 : 7 }, weekend = report(28) { $0 % 7 < 2 ? 9 : 7 }
        #expect(points(workday) > 99.9 && abs(points(weekend) - 25) < 0.1)
    }

    /// Ohne Schlafphasen zählt sie genauso viel wie sonst.
    @Test func gewichtBleibtGleich() {
        for stages in [true, false] {
            let r = run(history(20) { $1.sleep = sleep(until: at($1.day, 7), hours: 8, stages: stages) }).days[lastDay]!.sleep!
            #expect(abs((r.regularity?.weight ?? 0) - 0.11) < 1e-9 && abs(totalWeight(r.allParts) - 1) < 1e-9)
        }
    }

    /// Kostet nur die Verschiebung, nennt die Überschrift keinen anderen Grund.
    @Test(arguments: [7.75, 8, 9]) func ueberschriftOhneFalschenGrund(hours: Double) {
        let night = run(history(20) { offset, r in
            r.sleep = sleep(until: at(r.day, offset == 0 ? 10 + hours - 8 : 7), hours: offset == 0 ? hours : 8)
            r.heartRate = []
        }).days[lastDay]!.sleep!
        #expect(night.headline == (hours < 8 ? "Solide Nacht" : "Sehr guter Schlaf"), "\(night.score ?? -1)")
        for word in ["kurz", "wenig", "wach"] { #expect(!night.headline.contains(word), "\(night.headline)") }
        #expect(SleepScore.headline(82, parts: night.parts, missing: 0) == "Solide Nacht" && SleepScore.headline(60, parts: night.parts, missing: 0) == "Schwache Nacht")
    }

    @Test func ueberschriftNenntDenGrund() {
        let short = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 5) }.sleep!, awake = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 100, awakenings: 2) }.sleep!
        #expect(short.headline == "Zu wenig Schlaf" && awake.headline.hasSuffix("lange wach"), "\(awake.headline)")
    }

    /// Eine Stunde unter dem Bedarf und trotzdem über 85: Die Überschrift lobt nicht, was der Satz darunter einschränkt.
    @Test func ueberschriftBeiHohemBedarf() {
        for (missing, headline) in [(60.0, "Guter Schlaf, etwas kurz"), (20, "Guter Schlaf, etwas kurz"), (19, "Sehr guter Schlaf"), (-30, "Sehr guter Schlaf")] {
            #expect(SleepScore.headline(89, parts: [], missing: missing) == headline, "\(missing)")
        }
    }

    /// Sie zählt im Wert, steht aber in keinem Teil und keiner Überschrift, die nach außen gehen können.
    @Test func bleibtAufDerSchlafseite() {
        let far = report { $0 == 0 ? 10 : 7 }
        #expect(far.regularity != nil && !far.parts.contains { $0.name == "Regelmäßigkeit" } && far.allParts.count == far.parts.count + 1)
        #expect(!far.headline.contains("egelm") && abs(far.allParts.score - far.score!) < 1e-9)
    }
}

@Suite struct AnteileTests {
    /// Gerundete Teile ergeben zusammen genau die ganze Zahl.
    @Test func teileErgebenDasGanze() {
        #expect(WholeShares.split([1, 1, 1], total: 100) == [34, 33, 33])
        #expect(WholeShares.split([22.6, 17.5, 20, 12.4, 9.4], total: 82).reduce(0, +) == 82)
        #expect(WholeShares.split([0, 5], total: 10) == [0, 10] && WholeShares.split([0, 0], total: 10) == [0, 0] && WholeShares.split([], total: 10).isEmpty)
        #expect(WholeShares.split([.nan, 3, -2], total: 7) == [0, 7, 0])
    }

    /// Wer durchschläft, sieht 0 Minuten Wachzeit. Ohne gemessene Phasen steht nirgends eine erfundene 0.
    @Test func wachzeitStehtImmerDa() {
        let calm = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5) }.sleep!
        #expect(calm.shownStages == [.awake, .rem, .core, .deep] && calm.stageMinutes[.awake] == nil && calm.stageShares[.awake] == nil)
        let restless = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 40, awakenings: 2) }.sleep!
        #expect(restless.shownStages == calm.shownStages && abs((restless.stageMinutes[.awake] ?? 0) - 40) < 0.01)
        let plain = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, stages: false) }.sleep!
        #expect(plain.shownStages == [.asleep])
        let plainAwake = today { $0.sleep = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 40, stages: false) }.sleep!
        #expect(plainAwake.shownStages == [.awake, .asleep])
    }

    /// Fehlt die Wachphase und steht nur eine Lücke da, war man trotzdem wach.
    @Test func lueckeZaehltAlsWachzeit() {
        var night = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 40, awakenings: 2)
        night.segments.removeAll { $0.stage == .awake }
        let report = today { $0.sleep = night }.sleep!
        #expect(abs((report.stageMinutes[.awake] ?? 0) - 40) < 0.01 && report.stageShares.values.reduce(0, +) == 100)
        // Nur eine der beiden Wachphasen ist gemessen, die andere ist eine Lücke.
        var mixed = sleep(until: at(lastDay, 7), hours: 7.5, awakeMinutes: 40, awakenings: 2)
        if let first = mixed.segments.firstIndex(where: { $0.stage == .awake }) { mixed.segments.remove(at: first) }
        let both = today { $0.sleep = mixed }.sleep!
        #expect(abs((both.stageMinutes[.awake] ?? 0) - 40) < 0.01)
    }

    /// Das Konto kennt Minus und Plus, das Defizit ist nur sein Minus.
    @Test func schlafkontoHatBeideRichtungen() {
        func report(_ hours: Double) -> SleepReport {
            var profile = adult; profile.sleepNeedOverride = 480
            return run(history(20) { offset, r in r.sleep = sleep(until: at(r.day, 7), hours: hours) }, profile: profile).days[lastDay]!.sleep!
        }
        let short = report(7), exact = report(8), long = report(9)
        // 60 Min. je Tag, sieben Tage mit 7/7 bis 1/7: 60 · 4.
        let sum = 240.0
        // Auf vier Nächte verteilt sind das wieder 60 Min. mehr Bedarf.
        #expect(short.goalMinutes == 480 && short.needMinutes == 540 && short.tonight.needMinutes == 540)
        #expect(abs(short.accountMinutes + sum) < 0.01 && short.debtMinutes == -short.accountMinutes)
        #expect(abs(exact.accountMinutes) < 0.01 && exact.debtMinutes < 0.01)
        #expect(abs(long.accountMinutes - sum) < 0.01 && long.debtMinutes == 0)
    }

    /// Die Schlafphasen samt Wachzeit ergeben in jeder Nacht 100 %.
    @Test func schlafphasenErgeben100Prozent() {
        let demo = DemoData.make()
        let nights = Engine.run(demo.input).days.values.compactMap(\.sleep).filter { !$0.stageMinutes.isEmpty }
        #expect(nights.count > 20)
        for night in nights { #expect(night.stageShares.values.reduce(0, +) == 100) }
    }
}
