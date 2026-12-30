import Foundation
import Testing
@testable import LichtstandKit

@Suite struct StressEnergieTests {
    func raised(_ bpm: Double, from: Double = 10, to: Double = 14) -> (inout DayRecord) -> Void {
        { r in r.heartRate = r.heartRate.map { $0.date >= at(lastDay, from) && $0.date < at(lastDay, to) ? Sample($0.date, $0.value + bpm) : $0 } }
    }

    @Test func hoehererPulsHoehererStress() {
        let values = [0.0, 5, 10, 15].map { today(raisedDays: raised($0)).stress!.average }
        for (a, b) in zip(values, values.dropFirst()) { #expect(b > a) }
    }
    func today(raisedDays change: @escaping (inout DayRecord) -> Void) -> DayReport { LichtstandKitTests.today(40, change) }

    @Test func niedrigeHRVHoehererStress() {
        #expect(today(raisedDays: { $0.hrv = $0.hrv.map { Sample($0.date, 25) } }).stress!.average > today(raisedDays: { _ in }).stress!.average)
    }

    /// Jeden Tag schwanken die Einzelmessungen stark, das Tagesmittel ist immer gleich. Ein üblicher niedriger Einzelwert ist dann kein Stress.
    @Test func einzelneHRVMitStreuungEinzelnerMessungen() {
        let values = [40.0, 90, 40, 90], hours = [9.0, 13, 17, 21]
        func stress(_ hour: Double, hasHRV: Bool) -> Double {
            let out = run(history(40) { _, r in r.hrv = hasHRV ? zip(hours, values).map { Sample(at(r.day, $0), $1) } : [] })
            return out.days[lastDay]!.stress!.curve.first { $0.date == at(lastDay, hour) }!.value
        }
        let low = stress(9, hasHRV: true) - stress(9, hasHRV: false), high = stress(13, hasHRV: true) - stress(13, hasHRV: false)
        #expect(low > high && low < 10, "\(low), \(high)")
    }

    @Test func brauchtZweiVolleNaechte() {
        let out = run(history(4))
        #expect(out.days[DayKey(number: lastDay.number - 3)]!.stress == nil); #expect(out.days[DayKey(number: lastDay.number - 2)]!.stress == nil)
        #expect(out.days[lastDay]!.stress != nil)
        #expect(run(history(20) { $1.sleep = nil; $1.overnightHeartRate = nil }).days[lastDay]!.stress == nil)
    }

    @Test func trainingUndNachlaufAusgelassen() {
        let w = workout(.running, from: 17, minutes: 60, pulse: 160)
        let curve = today(raisedDays: { $0.workouts = [w] }).stress!.curve
        #expect(!curve.contains { $0.date >= at(lastDay, 17) && $0.date < at(lastDay, 18.5) })
        #expect(curve.contains { $0.date >= at(lastDay, 18.5) }); #expect(!curve.contains { $0.date < at(lastDay, 7) })
        #expect(zip(curve, curve.dropFirst()).allSatisfy { $1.date.timeIntervalSince($0.date) >= 900 })
    }

    @Test func gehenIstKeinStress() {
        let walking = (0..<4).map { Sample(at(lastDay, 12 + Double($0) / 4), 1500) }
        let r = today(raisedDays: { $0.stepSamples = walking; self.raised(25, from: 12, to: 13)(&$0) })
        #expect(!r.stress!.curve.contains { $0.date >= at(lastDay, 12) && $0.date < at(lastDay, 13) })
    }

    @Test func aktuellerWertNurWennFrisch() {
        let records = history(20)
        #expect(run(records, now: at(lastDay, 15)).days[lastDay]!.stress!.current != nil)
        var old = records; old[lastDay]!.heartRate.removeAll { $0.date > at(lastDay, 11) }
        #expect(run(old, now: at(lastDay, 15)).days[lastDay]!.stress!.current == nil)
        let s = run(records).days[lastDay]!.stress!
        #expect(s.lowest <= s.average && s.average <= s.highest)
        #expect(s.minutesLow + s.minutesMedium + s.minutesHigh == Double(s.curve.count) * 15)
    }

    /// Die Stufen der Aufteilung passen zu den drei Zeiten des Berichts, und jede gemessene Minute steht in genau einer.
    @Test func fuenfStufenPassenZuDenDrei() {
        let s = today(raisedDays: raised(15)).stress!
        #expect(s.minutes(in: .calm) + s.minutes(in: .low) == s.minutesLow)
        #expect(s.minutes(in: .medium) + s.minutes(in: .raised) == s.minutesMedium)
        #expect(s.minutes(in: .high) == s.minutesHigh)
        #expect(StressZone.allCases.reduce(0) { $0 + s.minutes(in: $1) } == s.measuredMinutes)
        #expect([0.0, 19.9, 20, 40, 55, 70, 100].map { StressZone($0) } == [.calm, .calm, .low, .medium, .raised, .high, .high])
        #expect(StressZone.allCases.map(\.end) == [20, 40, 55, 70, 100])
    }

    /// Null ist gemessen und bleibt in der Kurve. Eine fehlende Viertelstunde trennt nicht, eine längere Pause ist nur verbunden und hat keinen Wert.
    @Test func nullIstGemessen() {
        let start = at(lastDay, 9)
        func point(_ quarter: Int, _ value: Double) -> Sample { Sample(start.addingTimeInterval(Double(quarter) * 900), value) }
        let c = StressCourse(points: [point(0, 12), point(1, 0), point(3, 0), point(7, 50), point(8, 30)], events: [])
        #expect(c.runs.map(\.count) == [3, 2])
        #expect(c.bridges == [[point(3, 0), point(7, 50)]])
        #expect(c.point(at: start.addingTimeInterval(1000))?.value == 0)
        #expect(c.point(at: start.addingTimeInterval(2000))?.value == 0)
        #expect(c.point(at: start.addingTimeInterval(4 * 900 + 1)) == nil)
        #expect(c.point(at: start.addingTimeInterval(-60)) == nil && c.point(at: start.addingTimeInterval(9 * 900)) == nil)
        let empty = StressCourse(points: [], events: [])
        #expect(empty.runs.isEmpty && empty.bridges.isEmpty && empty.point(at: start) == nil && empty.event(at: start) == nil)
    }

    /// Ein Tag mit Schlaf, Training und Spaziergang hat für jede Viertelstunde mit Puls einen Wert. Die Kennzahlen ändert das nicht.
    @Test func verlaufOhneLuecken() {
        let run = workout(.running, from: 17, minutes: 60, pulse: 160)
        let steps = (0..<4).map { Sample(at(lastDay, 12 + Double($0) / 4), 1500) }
        let r = today(raisedDays: { $0.workouts = [run]; $0.stepSamples = steps; self.raised(90, from: 17, to: 18)(&$0); self.raised(35, from: 12, to: 13)(&$0) })
        let c = r.stressCourse!, s = r.stress!
        #expect(c.points.count == 89 && c.runs.count == 1 && c.bridges.isEmpty, "\(c.points.count)")   // bis 22 Uhr
        #expect(c.points.allSatisfy { (0...100).contains($0.value) })
        // Ruhige Viertelstunden stehen genau so in beiden Kurven.
        #expect(s.curve.allSatisfy { quiet in c.points.contains { $0.date == quiet.date && $0.value == quiet.value } })
        #expect(!s.curve.contains { $0.date >= at(lastDay, 17) && $0.date < at(lastDay, 18.5) } && s.highest < 60)
        func value(_ hour: Double) -> Double { c.point(at: at(lastDay, hour))!.value }
        #expect(value(3) < 15 && value(17.5) > 70 && value(12.5) > value(10) && value(12.5) < 65, "\(value(3)), \(value(17.5)), \(value(12.5))")
        #expect(c.event(at: at(lastDay, 3))?.kind == .sleep && c.event(at: at(lastDay, 12.5))?.kind == .walking)
        #expect(c.event(at: at(lastDay, 17.5))?.kind == .workout(.running) && c.event(at: at(lastDay, 18.25)) == nil && c.event(at: at(lastDay, 15)) == nil)
        #expect(c.events.count == 3 && c.events[0].start == at(lastDay, 0))
    }

    /// Ohne Messung gibt es keinen Wert, auch nicht im Schlaf oder Training.
    @Test func nichtGemessenBleibtOhneWert() {
        let r = today(raisedDays: { $0.workouts = [workout(.running, from: 12, minutes: 60, effort: 5)]; $0.heartRate.removeAll { $0.date >= at(lastDay, 11) && $0.date < at(lastDay, 14) } })
        let c = r.stressCourse!
        #expect(!c.points.contains { $0.date >= at(lastDay, 11) && $0.date < at(lastDay, 14) })
        #expect(c.runs.count == 2 && c.bridges.count == 1 && c.point(at: at(lastDay, 12.5)) == nil && c.event(at: at(lastDay, 12.5))?.kind == .workout(.running))
    }

    /// Den Puls eines Trainings kann auch nur das Training selbst kennen. Eine Kraftsitzung vom Vorabend reicht über Mitternacht, eine mit Training der Uhr steht einmal da.
    @Test func ereignisseEinmal() {
        let lift = workout(.strength, from: 12, minutes: 60, pulse: 130)
        var late = session(lastDay, hour: -1), same = session(lastDay, hour: 12)
        late.end = at(lastDay, 0.5); same.end = at(lastDay, 13)
        let records = history(40) { day, r in if day == 0 { r.workouts = [lift]; r.heartRate.removeAll { $0.date >= at(lastDay, 12) && $0.date < at(lastDay, 13) } } }
        let c = LichtstandKitTests.run(records, strength: [late, same]).days[lastDay]!.stressCourse!
        #expect(c.point(at: at(lastDay, 12.5)) != nil)
        #expect(c.events.filter { $0.kind == .workout(.strength) }.map(\.start) == [at(lastDay, 0), at(lastDay, 12)])
        #expect(c.event(at: at(lastDay, 0.25))?.kind == .workout(.strength))   // das kürzere gewinnt gegen den Schlaf
    }

    /// Der Lauf beginnt mitten in der Viertelstunde: Auch die ersten Minuten davor sind Bewegung, keine Stressspitze.
    @Test func keineSpitzeVorDemLauf() {
        for minute in [1.0, 8, 10, 14] {
            let start = 17 + minute / 60, run = workout(.running, from: start, minutes: 60, pulse: 150)
            let steps: [Sample] = (0..<5).map { (quarter: Int) -> Sample in Sample(at(lastDay, 17 + Double(quarter) / 4), quarter == 0 ? 900 : 2300) }
            let c = today(raisedDays: { $0.workouts = [run]; $0.stepSamples = steps; self.raised(80, from: start, to: start + 1)(&$0) }).stressCourse!
            let edge = c.point(at: at(lastDay, 17))!.value, middle = c.point(at: at(lastDay, 17.5))!.value
            #expect(edge <= middle, "Minute \(minute): \(edge), \(middle)")
        }
    }

    /// Ein Training kurz vor Mitternacht wirkt bis in den neuen Tag, auch wenn es dort keinen Bereich mehr hat.
    @Test func nachlaufUeberMitternacht() {
        let before = lastDay.adding(-1, calendar: berlin)
        func value(_ workouts: [Workout]) -> Double {
            let records = history(40) { day, r in
                if day == 1 { r.workouts = workouts }
                if day == 0 { r.sleep = sleep(until: at(lastDay, 7), hours: 6); r.heartRate = r.heartRate.map { $0.date < at(lastDay, 0.25) ? Sample($0.date, 95) : $0 } }
            }
            let c = LichtstandKitTests.run(records).days[lastDay]!.stressCourse!
            #expect(c.event(at: at(lastDay, 0.1)) == nil)
            return c.points.first!.value
        }
        #expect(value([workout(.running, before, from: 22.8, minutes: 60, effort: 6)]) < 60)
    }

    /// Eine Radfahrt, die in die Kraftsitzung ragt, verdrängt sie nicht.
    @Test func kraftNachDerRadfahrt() {
        let ride = workout(.cycling, from: 16, minutes: 62, pulse: 130), lift = session(lastDay, hour: 17)
        let records = history(40) { day, r in if day == 0 { r.workouts = [ride]; self.raised(50, from: 16, to: 18)(&r) } }
        let c = LichtstandKitTests.run(records, strength: [lift]).days[lastDay]!.stressCourse!
        #expect(c.events.contains { $0.kind == .workout(.strength) && $0.start == at(lastDay, 17) } && c.events.contains { $0.kind == .workout(.cycling) })
        #expect(c.point(at: at(lastDay, 17.75))!.value < 75)
    }

    /// Ein kurzes Training zwischen den Mitten zweier Viertelstunden hat beim Streichen trotzdem einen Namen, auch bei Puls alle 30 Minuten.
    @Test func kurzesTrainingHatEinenNamen() {
        func minute(_ value: Double) -> Date { at(lastDay, 17 + value / 60) }
        let run = StressCourse.Event(kind: .workout(.running), start: minute(9), end: minute(21))
        let dense = StressCourse(points: [Sample(minute(0), 40), Sample(minute(15), 50), Sample(minute(30), 30)], events: [run])
        func name(_ course: StressCourse, _ value: Double) -> StressCourse.Event? { course.point(at: minute(value)).flatMap { course.event(of: $0, touchedAt: minute(value)) } }
        #expect(name(dense, 3) == run && name(dense, 20) == run && name(dense, 31) == nil)
        let late = StressCourse.Event(kind: .walking, start: minute(16), end: minute(28))
        let sparse = StressCourse(points: [Sample(minute(0), 40), Sample(minute(30), 30)], events: [late])
        #expect(name(sparse, 20) == late && name(sparse, 5) == nil)
    }

    /// Mehr Anstrengung ist nie weniger Stress, und Bewegung allein erreicht erst ganz oben 100.
    @Test func bewegungHatEineGrenze() {
        let values = stride(from: -0.1, through: 1.1, by: 0.05).map { StressModel.moving($0) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 } && values.first == 20 && values.last == 100)
        #expect(StressModel.moving(0.3) == 50)
    }

    /// Alte Dateien ohne den Verlauf bleiben lesbar.
    @Test func berichtOhneVerlaufLesbar() throws {
        var old = today(raisedDays: { _ in })
        let full = try JSONDecoder().decode(DayReport.self, from: JSONEncoder().encode(old))
        #expect(full.stressCourse?.points == old.stressCourse?.points && full.stressCourse?.events == old.stressCourse?.events)
        old.stressCourse = nil
        let data = try JSONEncoder().encode(old)
        #expect(!String(decoding: data, as: UTF8.self).contains("stressCourse"))
        #expect(try JSONDecoder().decode(DayReport.self, from: data).stress != nil)
    }

    @Test func energieLaedtImSchlafUndUebertraegt() {
        let out = run(history(20)), e = out.days[lastDay]!.energy!, before = out.days[DayKey(number: lastDay.number - 1)]!.energy!
        #expect(e.curve.first!.value == before.current)
        #expect(e.atWake > e.curve.first!.value); #expect(e.current < e.atWake)
        #expect(e.charged > 0 && e.drained > 0); #expect(e.start == before.current)
        #expect(e.forecast.first?.value == e.current); #expect(e.forecast.last?.date == at(DayKey(number: lastDay.number + 1), 0))
        #expect(before.forecast.isEmpty)
    }

    @Test func energieReagiertAufSchlafStressUndTraining() {
        let normal = today(raisedDays: { _ in }).energy!
        #expect(today(raisedDays: { $0.sleep = sleep(until: at(lastDay, 7), hours: 4) }).energy!.atWake < normal.atWake)
        #expect(today(raisedDays: raised(15)).energy!.current < normal.current)
        #expect(today(raisedDays: { $0.workouts = [workout(.football, from: 18, minutes: 90, effort: 8)] }).energy!.current < normal.current)
    }

    @Test func energieNichtlinearAnDenRaendern() {
        #expect(EnergyModel.asleep(95, hours: 1, quality: 1) - 95 < EnergyModel.asleep(40, hours: 1, quality: 1) - 40)
        #expect(3 - EnergyModel.awake(3, hours: 1, stress: 80, load: 0) < 60 - EnergyModel.awake(60, hours: 1, stress: 80, load: 0))
        #expect(EnergyModel.awake(1, hours: 10, stress: 100, load: 900) >= 0); #expect(EnergyModel.asleep(99, hours: 30, quality: 1.15) <= 100)
    }

    @Test(arguments: [0.2, 7.5, 13, 22]) func energieLaesstSichNachrechnen(hour: Double) {
        let day = DayKey(year: 2026, month: 12, day: 22), now = at(day, hour)
        let reports = Engine.run(DemoData.make(now: now, calendar: berlin).input, now: now, calendar: berlin).days.values.compactMap(\.energy)
        #expect(reports.count > 190)
        for e in reports {
            #expect(abs(e.start + e.charged - e.drained - e.current) < 1e-6)
            let b = e.balance
            #expect(b.start + b.charged - b.drained == b.current && b.charged >= 0 && b.drained >= 0)
            #expect(b.start == Int(e.start.rounded()) && b.current == Int(e.current.rounded()))
            #expect(abs(Double(b.charged) - e.charged) <= 1.5 && abs(Double(b.drained) - e.drained) <= 1.5)
        }
    }

    @Test func energieOhneNachtIstGekennzeichnet() {
        let r = today(raisedDays: { $0.sleep = nil })
        #expect(r.energy!.headline.contains("geschätzt"))
    }
}
