import Foundation
import Testing
@testable import LichtstandKit

/// Nachgestellte Messreihen, von Hand nachgerechnet. Keine echten Messwerte.
@Suite struct NachtwerteTests {
    /// Schläge aus Abständen in Millisekunden. Vor den Schlägen aus `gaps` fehlen welche.
    private func beats(_ intervals: [Double], gaps: Set<Int> = []) -> [Heartbeat] {
        var time = 0.0, result = [Heartbeat(0)]
        for (index, interval) in intervals.enumerated() {
            time += interval / 1000
            result.append(Heartbeat(time, precededByGap: gaps.contains(index)))
        }
        return result
    }
    private func rmssd(_ intervals: [Double], gaps: Set<Int> = []) -> Double? { HeartbeatSeries.rmssd(beats(intervals, gaps: gaps)) }
    private func isClose(_ value: Double?, _ expected: Double) -> Bool { value.map { abs($0 - expected) < 0.01 } ?? false }
    /// 1000, 1050, 1000, 1050 …: Jeder Unterschied ist 50 ms, der RMSSD also 50.
    private func steady(_ count: Int) -> [Double] { (0..<count).map { $0 % 2 == 0 ? 1000 : 1050 } }

    @Test func vonHandGerechnet() {
        #expect(isClose(rmssd(steady(41)), 50))
        // 1000, 1030, 1070: Unterschiede 30, 40, −70. Quadrate 900 + 1600 + 4900 = 7400, durch 3, Wurzel: 49,67.
        let pattern = (0..<31).map { [1000.0, 1030, 1070][$0 % 3] }
        #expect(isClose(rmssd(pattern), 49.67))
        #expect(isClose(rmssd(Array(repeating: 900, count: 40)), 0))
    }

    @Test func ausreisserZaehlenNicht() {
        // Zu lang, zu kurz, zu großer Sprung und eine Extrasystole mit Pause danach: Es bleibt bei 50.
        for outlier in [[2100.0], [250], [1300], [700, 1300], [750, 1260]] {
            #expect(isClose(rmssd(steady(30) + outlier + steady(30)), 50), "\(outlier)")
        }
        // Ein Sprung innerhalb der Grenze zählt mit.
        #expect(rmssd(steady(30) + [1190] + steady(30))! > 50.5)
    }

    @Test func ueberEineLueckeWirdNichtsVerglichen() {
        // Der Abstand 940 nach der Lücke ist keiner. Weder er noch die Unterschiede zu seinen Nachbarn zählen.
        let intervals = steady(30) + [940] + steady(30)
        #expect(isClose(rmssd(intervals, gaps: [30]), 50))
        #expect(!isClose(rmssd(intervals), 50))
    }

    @Test func zuWenigeSchlaege() {
        #expect(rmssd([]) == nil); #expect(HeartbeatSeries.rmssd([]) == nil)
        #expect(rmssd(steady(20)) == nil)              // 19 Unterschiede
        #expect(isClose(rmssd(steady(21)), 50))
        #expect(rmssd(steady(40), gaps: Set(stride(from: 0, to: 40, by: 2))) == nil)       // nie zwei Abstände hintereinander
    }

    // MARK: Nacht

    private func segment(_ from: Double, _ to: Double, _ stage: SleepStage = .core, _ day: DayKey = lastDay) -> SleepSegment {
        SleepSegment(start: at(day, from), end: at(day, to), stage: stage)
    }
    /// Alle 5 Minuten ein Wert.
    private func samples(_ from: Double, _ to: Double, _ day: DayKey = lastDay, _ value: (Double) -> Double) -> [Sample] {
        let count = Int(((to - from) * 12).rounded())
        return (0..<count).map { index -> Sample in
            let hour: Double = from + Double(index) / 12
            return Sample(at(day, hour), value(hour))
        }
    }
    private func stamp(_ from: Double, minutes: Double = 1) -> SeriesStamp { SeriesStamp(id: UUID(), start: at(lastDay, from), end: at(lastDay, from + minutes / 60)) }

    @Test func wacheZeitZaehltNicht() {
        let night = SleepSession(segments: [segment(-1, 0, .inBed), segment(0, 2), segment(2, 2.5, .awake), segment(2.5, 7, .deep)])
        func isAwake(_ hour: Double) -> Bool { hour < 0 || hour >= 7 || (hour >= 2 && hour < 2.5) }
        let values = samples(-2, 9) { isAwake($0) ? 90 : 50 }
        #expect(NightValues.pulse(values, in: night) == 50)
        #expect(NightValues.sdnn(values, in: night) == 50)
        // Ganz im Schlaf, im Übergang, wach, im Bett.
        let series = [stamp(-0.5), stamp(1), stamp(1.99, minutes: 3), stamp(2.2)]
        #expect(NightCache.asleep(series, in: night) == [series[1]])
    }

    @Test func nachtUeberZweiBloecke() {
        let night = SleepSession(segments: [segment(-1.5, 1), segment(3, 7)])
        let values = samples(-2, 8) { ($0 >= -1.5 && $0 < 1) ? 48 : $0 >= 3 && $0 < 7 ? 56 : 88 }
        // 2,5 Stunden mit 48 und 4 Stunden mit 56.
        #expect(isClose(NightValues.pulse(values, in: night), (2.5 * 48 + 4 * 56) / 6.5))
        let series = [stamp(0), stamp(2), stamp(5)]
        var cache = NightCache()
        for (item, value) in zip(series, [40.0, 900, 60]) { cache.setVariability(value, series: item.id) }
        #expect(cache.variability(in: night, series: series) == 50)
    }

    @Test func zuWenigPulsInDerNacht() {
        let night = SleepSession(segments: [segment(0, 6)])
        #expect(NightValues.pulse(samples(0, 1.9) { _ in 50 }, in: night) == nil)
        #expect(NightValues.pulse(samples(0, 2) { _ in 50 }, in: night) == 50)
        #expect(NightValues.pulse([], in: night) == nil); #expect(NightValues.sdnn([], in: night) == nil)
    }

    /// In der Nacht zum 25. Oktober 2026 gibt es die Stunde von 2 bis 3 Uhr zweimal. `at` zählt echte Stunden ab Mitternacht.
    @Test func zeitumstellung() throws {
        let day = DayKey(year: 2026, month: 10, day: 25)
        let records = history(40, until: day) { offset, r in
            guard offset == 0 else { return }
            r.sleep = SleepSession(segments: [segment(-1, 8, .core, day)])
            r.overnightHeartRate = nil
            r.heartRate = samples(0, 25, day) { $0 < 8 ? 52 : 80 }
        }
        let report = try #require(run(records, now: at(day, 22)).days[day])
        #expect(report.sleep?.asleepMinutes == 540)
        #expect(berlin.component(.hour, from: at(day, 8)) == 7)
        #expect(report.vitals.first { $0.kind == .restingHeartRate }?.value == 52)
    }

    // MARK: Eine Größe für alle Tage

    private func vital(_ kind: VitalReport.Kind, _ output: EngineOutput) -> VitalReport { output.days[lastDay]!.vitals.first { $0.kind == kind }! }

    @Test func einzelherzschlaegeFuerAlleTage() {
        let output = run(history(40) { $1.overnightRMSSD = 40 })
        #expect(output.basis == NightBasis(variability: .rmssd, pulse: .sleep))
        let hrv = vital(.hrv, output), part = output.days[lastDay]!.recovery!.parts.first { $0.id == "hrv" }!
        #expect(hrv.value == 40); #expect(hrv.history.allSatisfy { $0.value == 40 })
        #expect(part.valueText == "40 ms")
        #expect(vital(.restingHeartRate, output).value == 52)
    }

    @Test func ohneZugriffBleibtEsBeiSDNN() {
        let output = run(history(40))
        #expect(output.basis.variability == .sdnn); #expect(vital(.hrv, output).value == 60)
    }

    @Test func umschaltenMischtNie() {
        // Wenige Nächte mit Einzelherzschlägen kippen nichts, ab fünf gilt die neue Größe für alle Tage.
        let cases: [(Int, NightBasis.Variability, Double)] = [(1, .sdnn, 60), (4, .sdnn, 60), (5, .rmssd, 40), (40, .rmssd, 40)]
        for (nights, expected, value) in cases {
            let output = run(history(40) { if $0 < nights { $1.overnightRMSSD = 40 } })
            #expect(output.basis.variability == expected, "\(nights)")
            let hrv = vital(.hrv, output)
            #expect(hrv.value == value); #expect(hrv.history.allSatisfy { $0.value == value }, "\(nights)")
            #expect(hrv.history.count == (expected == .rmssd ? min(nights, 30) : 30))
        }
        // Fehlt heute die neue Größe, springt die alte nicht ein.
        let output = run(history(40) { if $0 > 0 { $1.overnightRMSSD = 40 } })
        #expect(vital(.hrv, output).value == nil)
        let ids = output.days[lastDay]!.recovery!.parts.map(\.id)
        #expect(!ids.contains("hrv"))
    }

    @Test func ruhepulsMischtNie() {
        let apple = run(history(40) { $1.overnightHeartRate = nil })
        #expect(apple.basis.pulse == .appleHealth); #expect(vital(.restingHeartRate, apple).value == 54)
        let part = apple.days[lastDay]!.recovery!.parts.first { $0.id == "heartRate" }!
        #expect(part.name == RecoveryReport.PartName.restingHeartRate.rawValue && part.valueText == "54 S/min")
        // Eine Nacht ohne Uhr: kein Wert statt des Ruhepulses aus Apple Health.
        let missing = run(history(40) { if $0 == 0 { $1.overnightHeartRate = nil; $1.heartRate = [] } })
        #expect(missing.basis.pulse == .sleep); #expect(vital(.restingHeartRate, missing).value == nil)
        let counted = missing.days[lastDay]!.recovery!.parts.filter { $0.id == "heartRate" }.count
        #expect(counted == 0); #expect(run(history(40)).days[lastDay]!.recovery!.parts.filter { $0.id == "heartRate" }.count == 1)
    }

    @Test func wahlIstStabil() {
        // Nur die letzten 30 Tage entscheiden. Gibt es dort nichts, zählen alle.
        #expect(NightBasis(records: history(200) { if $0 < 30 { $1.overnightRMSSD = 40 } }, today: lastDay).variability == .rmssd)
        #expect(NightBasis(records: history(200) { if $0 >= 30 { $1.overnightRMSSD = 40 } }, today: lastDay).variability == .sdnn)
        let old = history(40, until: DayKey(number: lastDay.number - 60))
        #expect(NightBasis(records: old, today: lastDay).variability == .sdnn)
        #expect(NightBasis(records: [:], today: lastDay) == NightBasis())
        // Ein neuer Nutzer: Ab der ersten Nacht gilt, was sie hergibt.
        #expect(NightBasis(records: history(1) { $1.overnightRMSSD = 40 }, today: lastDay).variability == .rmssd)
        // Tage nach dem gewählten Stand zählen nicht mit.
        #expect(NightBasis(records: history(10) { if $0 < 5 { $1.overnightRMSSD = 40 } }, today: DayKey(number: lastDay.number - 5)).variability == .sdnn)
    }

    /// Belastung, Stress und biologisches Alter hängen an anderen Größen und ändern sich mit den Einzelherzschlägen nicht.
    @Test func andereRechnungenBleiben() {
        let before = run(history(60)), after = run(history(60) { $1.overnightRMSSD = 25 + Double($0 % 7) })
        let old = before.days[lastDay]!, new = after.days[lastDay]!
        #expect(after.basis.variability == .rmssd)
        #expect(old.stress?.average == new.stress?.average); #expect(old.load?.cardio == new.load?.cardio && old.load?.everyday == new.load?.everyday)
        #expect(before.bioAge?.biological == after.bioAge?.biological)
    }

    // MARK: Nur Neues lesen

    @Test func speicherLiestNurNeues() throws {
        let night = SleepSession(segments: [segment(0, 6)]), old = SleepSession(segments: [segment(-2000, -1994)])
        let new = [stamp(1), stamp(3)], before = SeriesStamp(id: UUID(), start: at(lastDay, -1999), end: at(lastDay, -1998.98)), series = [before] + new + [stamp(12)]
        let recent = at(lastDay, -1000)
        func work(_ cache: NightCache, readsPulse: Bool = true) -> NightCache.Work { cache.work(nights: [old, night], series: series, recent: recent, readsPulse: readsPulse) }
        var cache = NightCache()
        #expect(work(cache) == .init(now: new.map(\.id), later: [before.id], pulses: [old]))
        #expect(work(cache, readsPulse: false).pulses.isEmpty)
        cache.setVariability(50, series: new[0].id); cache.setVariability(nil, series: new[1].id)      // auch „kein Wert“ ist fertig
        cache.setVariability(30, series: before.id); cache.setPulse(51, night: old)
        #expect(work(cache) == .init())
        #expect(cache.variability(in: night, series: series) == 50); #expect(cache.pulse(in: old) == 51)
        let saved = try JSONEncoder().encode(cache)
        #expect(NightCache(saved: saved) == cache)
        #expect(NightCache(saved: Data("kaputt".utf8)) == NightCache()); #expect(NightCache(saved: nil) == NightCache())
        let text = try #require(String(data: saved, encoding: .utf8))
        let other = text.replacingOccurrences(of: "\"version\":\(NightCache.current)", with: "\"version\":0")
        #expect(other != text); #expect(NightCache(saved: Data(other.utf8)) == NightCache())
        // Andere Schlafzeiten: Der Puls wird neu gelesen. Gelöschte Messreihen und entzogener Zugriff lassen nichts zurück.
        #expect(cache.pulse(in: SleepSession(segments: [segment(-2000, -1995)])) == nil)
        cache.keep(nights: [night], series: [])
        #expect(cache == NightCache())
    }

    private actor Counter {
        var running = 0, most = 0, started = 0
        func enter() { running += 1; started += 1; most = max(most, running) }
        func leave() { running -= 1 }
    }

    @Test func liestBegrenztGleichzeitig() async {
        let counter = Counter()
        let found = await NightReading.gather(Array(0..<60)) { job in
            await counter.enter()
            for _ in 0..<20 { await Task.yield() }
            await counter.leave()
            return job % 10 == 0 ? .failed : .value(Double(job))
        }
        let most = await counter.most
        #expect(most <= NightReading.limit && most > 1); #expect(Set(found.map(\.job)) == Set(0..<60))
        #expect(found.filter { $0.outcome == .failed }.count == 6)
    }

    @Test func liestNichtUeberDieZeit() async {
        #expect(await NightReading.gather(Array(0..<20), until: .distantPast) { _ in .value(1) }.isEmpty)
        // Gesperrtes Gerät: Der Rest bleibt offen statt als gescheitert zu gelten.
        let counter = Counter()
        let found = await NightReading.gather(Array(0..<200)) { _ in await counter.enter(); return .unavailable }
        let started = await counter.started
        #expect(found.isEmpty && started <= 2 * NightReading.limit)
    }
}
