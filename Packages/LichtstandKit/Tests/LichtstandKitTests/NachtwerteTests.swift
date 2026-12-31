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
    private func rmssd(_ intervals: [Double], gaps: Set<Int> = []) -> Double? { HeartbeatSeries.measure(beats(intervals, gaps: gaps)).value }
    private func result(_ value: Double?) -> SeriesMeasure { SeriesMeasure(beats: 60, counted: 58, rmssd: value, problem: value == nil ? .tooFew : nil) }
    /// Gleichmäßiges Atmen: Abstände um `base` mit `swing` Millisekunden Schwankung, 60 Stück.
    private func breathing(_ base: Double, swing: Double) -> [Heartbeat] { beats((0..<60).map { base + swing * sin(2 * Double.pi * 0.25 * base / 1000 * Double($0)) }) }
    /// Falsch platzierte Schläge: Der Abstand davor wird länger, der danach kürzer.
    private func move(_ series: [Heartbeat], _ indices: [Int], by milliseconds: Double) -> [Heartbeat] {
        var series = series
        for index in indices { series[index].time += milliseconds / 1000 }
        return series
    }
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
        // Zu lang, zu kurz, weit neben den Nachbarn und eine Extrasystole mit Pause danach: Es bleibt bei 50. Die Grenze liegt hier bei 3,5 × 50 + 10 = 185 ms.
        for outlier in [[2100.0], [250], [1350], [700, 1300], [750, 1260]] {
            #expect(isClose(rmssd(steady(30) + outlier + steady(30)), 50), "\(outlier)")
        }
        // Der Puls bleibt schneller: Nur die beiden Abstände am Übergang fehlen. 28 × 50² und 28 × 35², durch 56, Wurzel: 43,16.
        let faster = (0..<30).map { $0 % 2 == 0 ? 700.0 : 735 }
        #expect(isClose(rmssd(steady(30) + faster), 43.16))
        // Ein Abstand innerhalb der Grenze zählt mit, 1190 liegt 140 über der Mitte der Nachbarn.
        #expect(isClose(rmssd(steady(30) + [1190] + steady(30)), 57.84))
    }

    @Test func ueberEineLueckeWirdNichtsVerglichen() {
        // Der Abstand 940 nach der Lücke ist keiner. Weder er noch die Unterschiede zu seinen Nachbarn zählen.
        let intervals = steady(30) + [940] + steady(30)
        #expect(isClose(rmssd(intervals, gaps: [30]), 50))
        #expect(!isClose(rmssd(intervals), 50))
    }

    @Test func zuWenigeSchlaege() {
        #expect(rmssd([]) == nil); #expect(HeartbeatSeries.measure([]) == SeriesMeasure(beats: 0, counted: 0, rmssd: nil, problem: .tooFew))
        #expect(rmssd(steady(20)) == nil)              // 19 Unterschiede
        #expect(isClose(rmssd(steady(21)), 50))
        #expect(rmssd(steady(40), gaps: Set(stride(from: 0, to: 40, by: 2))) == nil)       // nie zwei Abstände hintereinander
    }

    @Test func verschobeneSchlaege() throws {
        // Ruhiger Puls, niedrige HRV: 90 ms daneben sind nur 8 % des Abstands und trotzdem viermal so viel wie sonst.
        let clean = breathing(1200, swing: 20), expected = try #require(HeartbeatSeries.measure(clean).value)
        #expect(isClose(expected, 22.94))
        for (indices, by) in [([15, 40], 90.0), ([15], 180), ([15], -180)] {
            let measure = HeartbeatSeries.measure(move(clean, indices, by: by))
            #expect(measure.problem == nil && measure.rejected > 0); #expect(measure.value.map { abs($0 - expected) < 1.2 } == true, "\(indices) \(by)")
        }
    }

    @Test func zusaetzlicheUndFehlendeSchlaege() throws {
        for (base, swing) in [(1200.0, 20.0), (1200, 60), (800, 40), (800, 110)] {
            let clean = breathing(base, swing: swing), expected = try #require(HeartbeatSeries.measure(clean).value)
            var double = clean, extra = clean, missing = clean
            double.insert(Heartbeat(clean[20].time + 0.01), at: 21); extra.insert(Heartbeat((clean[20].time + clean[21].time) / 2), at: 21); missing.remove(at: 30)
            for (name, series) in [("doppelt", double), ("extra", extra), ("fehlt", missing)] {
                let measure = HeartbeatSeries.measure(series)
                #expect(measure.problem == nil && measure.rejected > 0, "\(name) \(base)")
                #expect(measure.value.map { abs($0 - expected) < 0.03 * expected } == true, "\(name) \(base) \(swing)")
            }
        }
    }

    /// Eine echte hohe HRV mit starker Atemschwankung ist keine Störung: Es zählt jeder Unterschied.
    @Test func hoheVariabilitaetBleibt() {
        for (base, swing, expected) in [(1200.0, 150.0, 172.07), (800, 110, 91.20), (1200, 180, 206.48), (800, 180, 149.23)] {
            let measure = HeartbeatSeries.measure(breathing(base, swing: swing))
            #expect(measure.rejected == 0 && measure.counted == 59); #expect(isClose(measure.value, expected), "\(base)")
        }
    }

    /// Ungleichmäßige Atemzüge: Jeder vierte ist doppelt so tief. Auch die tiefen sind echt und bleiben.
    @Test func tiefeAtemzuegeBleiben() {
        let intervals = (0..<60).map { index -> Double in
            let breaths = 0.22 * Double(index), depth = Int(breaths) % 4 == 3 ? 160.0 : 80
            return 1100 + depth * sin(2 * Double.pi * breaths)
        }
        let measure = HeartbeatSeries.measure(beats(intervals))
        #expect(measure.rejected == 0 && measure.counted == 59)
    }

    @Test func groesstenteilsGestoert() {
        // Jeder vierte Schlag sitzt falsch. Der Rest ist nicht verlässlich.
        let measure = HeartbeatSeries.measure(move(breathing(1200, swing: 20), Array(stride(from: 4, to: 58, by: 4)), by: 180))
        #expect(measure.problem == .tooDisturbed && measure.value == nil)
        // Bekannte Grenze: Bei mittlerer HRV hebt dieselbe Störung den Maßstab an und geht als hohe HRV durch.
        #expect(HeartbeatSeries.measure(move(breathing(1200, swing: 60), Array(stride(from: 4, to: 58, by: 4)), by: 180)).problem == nil)
        // Lücken, die die Uhr selbst meldet, sind keine Störung.
        var gaps = breathing(1200, swing: 20)
        for index in stride(from: 7, to: 60, by: 7) { gaps[index].precededByGap = true }
        let split = HeartbeatSeries.measure(gaps)
        #expect(split.problem == nil && split.gaps == 8 && split.rejected == 0)
        #expect(HeartbeatSeries.measure(beats(steady(5))).problem == .tooFew)
    }

    /// Jeder vierte, jeder zweite oder jeder Schlag sitzt verschieden weit daneben. Als einzige Messreihe der Nacht ergäbe das mehr als das Doppelte, also zählt sie nicht.
    @Test func sprunghafteMessreiheBestimmtKeineNacht() {
        for step in [4, 2, 1] { for (base, swing) in [(1200.0, 40.0), (1100, 60), (1000, 60)] {
            var series = breathing(base, swing: swing)
            for (number, index) in stride(from: 4, to: 58, by: step).enumerated() { series[index].time += [0.18, -0.09, 0.24, -0.14, 0.06][number % 5] }
            let measure = HeartbeatSeries.measure(series)
            #expect(measure.problem == .erratic && measure.rmssd! > 2 * HeartbeatSeries.measure(breathing(base, swing: swing)).rmssd!, "\(step) \(base)")
            #expect(NightValues.rmssd([measure.value]) == nil)
        } }
        // Bekannte Grenze: Bei höherer HRV geht dieselbe Störung noch durch.
        var hidden = breathing(1200, swing: 90)
        for (number, index) in stride(from: 4, to: 58, by: 4).enumerated() { hidden[index].time += [0.18, -0.09, 0.24, -0.14, 0.06][number % 5] }
        #expect(HeartbeatSeries.measure(hidden).problem == nil)
        // Gegenprobe: hohe HRV mit starker Atmung als einzige Messreihe, auch bei langsamem Puls, wo aufeinanderfolgende Unterschiede gegenläufig sind.
        for (base, swing, expected) in [(1400.0, 150.0, 189.95), (1200, 180, 206.48), (800, 180, 149.23)] {
            #expect(isClose(NightValues.rmssd([HeartbeatSeries.measure(breathing(base, swing: swing)).value]), expected), "\(base)")
        }
    }

    /// Vier Extrasystolen in einer Minute sind kurz und danach lang, also gegenläufig wie eine Störung. Sie fallen heraus, der Rest zählt unverändert.
    @Test func extrasystolenKostenNichtDieNacht() {
        for (base, swing, expected) in [(1200.0, 40.0, 45.88), (1000, 40, 40), (850, 60, 53.15)] {
            var series = breathing(base, swing: swing)
            for index in [10, 25, 40, 52] { series[index].time -= 0.3 * base / 1000 }
            let measure = HeartbeatSeries.measure(series)
            #expect(measure.rejected == 8 && isClose(NightValues.rmssd([measure.value]), expected), "\(base)")
        }
    }

    // MARK: Nacht

    @Test func mittelDerMessreihen() {
        #expect(NightValues.rmssd([40, 50, 63]) == 51); #expect(NightValues.rmssd([48, nil, 52]) == 50)
        // Eine schlechte unter guten fällt weg, das Mittel aller läge bei 84.
        #expect(NightValues.rmssd([48, 52, 50, 186]) == 50); #expect(NightValues.rmssd([48, 52, 50, 12]) == 50)
        // Bei zweien ist unklar, welche die falsche ist: Beide zählen, auch wenn sie weit auseinanderliegen.
        #expect(NightValues.rmssd([20, 100]) == 60); #expect(NightValues.rmssd([20, 100, nil]) == 60)
        // Genau das Doppelte und genau die Hälfte zählen noch, knapp daneben nicht mehr.
        #expect(NightValues.rmssd([25, 50, 100]) == 175.0 / 3); #expect(NightValues.rmssd([50, 50, 100.1]) == 50); #expect(NightValues.rmssd([24.9, 50, 50]) == 50)
        // Liegen zwei von dreien zu weit weg, bleibt die mittlere.
        #expect(NightValues.rmssd([20, 50, 120]) == 50)
        // Bekannte Grenze: Sind so viele gestört wie gut, können die guten wegfallen.
        #expect(NightValues.rmssd([48, 52, 160, 180]) == 170)
        // Eine gute reicht, ohne gute gibt es keinen Wert.
        #expect(NightValues.rmssd([50]) == 50); #expect(NightValues.rmssd([50, nil]) == 50); #expect(NightValues.rmssd([nil, nil]) == nil); #expect(NightValues.rmssd([]) == nil)
    }

    @Test func halbGeleseneNachtOhneWert() {
        let night = SleepSession(segments: [segment(0, 6)]), series = [stamp(1), stamp(3), stamp(5)], morning = at(lastDay, 7)
        var cache = NightCache()
        func value(_ now: Date) -> Double? { cache.variability(in: night, series: series, at: now) }
        cache.setMeasure(result(40), series: series[0].id); cache.setMeasure(result(60), series: series[1].id)
        #expect(value(morning) == nil)
        // Die Schläge der dritten sind noch nicht übertragen: Die Nacht wartet eine Stunde, nicht für immer.
        let first = cache.setFailure(series: series[2].id, at: morning), again = cache.setFailure(series: series[2].id, at: morning.addingTimeInterval(1800))
        #expect(first && !again)
        #expect(value(morning.addingTimeInterval(3599)) == nil); #expect(value(morning.addingTimeInterval(3600)) == 50)
        #expect(cache.work(nights: [night], series: series, recent: at(lastDay, -100), readsPulse: false, at: morning).now == [series[2].id])
        #expect(cache.measurements(in: night, series: series, at: morning) == nil && cache.measurements(in: night, series: series, at: morning.addingTimeInterval(3600)) == 2)
        cache.setMeasure(result(80), series: series[2].id)
        #expect(value(morning) == 60 && cache.measurements(in: night, series: series, at: morning) == 3)
        // Bei einer alten Nacht kommt nichts mehr nach.
        let old = SleepSession(segments: [segment(-48, -40)]), before = [-47.0, -45, -43].map { stamp($0) }
        for (item, found) in zip(before, [40.0, 60]) { cache.setMeasure(result(found), series: item.id) }
        #expect(cache.variability(in: old, series: before, at: morning) == nil)
        _ = cache.setFailure(series: before[2].id, at: morning)
        #expect(cache.variability(in: old, series: before, at: morning) == 50)
    }

    @Test func seiteSoWurdeGemessen() {
        let night = SleepSession(segments: [segment(0, 3), segment(3, 4, .awake), segment(4, 7)]), series = [stamp(-1), stamp(1), stamp(2), stamp(3.5), stamp(5), stamp(6), stamp(9)]
        var cache = NightCache()
        cache.setMeasure(result(40), series: series[1].id); cache.setMeasure(result(60), series: series[2].id)
        let bad = SeriesMeasure(beats: 57, gaps: 2, rejected: 14, counted: 24, rmssd: 180, problem: .tooDisturbed)
        cache.setMeasure(bad, series: series[4].id)
        func shown() -> MeasuredNight { MeasuredNight(day: lastDay, night: night, series: series, cache: cache, at: at(lastDay, 8)) }
        #expect(shown().isReading && shown().value == nil)
        _ = cache.setFailure(series: series[5].id, at: at(lastDay, 6.5))
        #expect(shown().value == 50 && !shown().isReading && shown().counted == 2 && shown().outside == 1)
        #expect(shown().series.map(\.measure) == [result(40), result(60), bad, nil]); #expect(shown().series.map(\.hasFailed) == [false, false, false, true])
        for number in 0..<12 {
            let demo = MeasuredNight.demo(DayKey(number: lastDay.number + number), value: 72, from: at(lastDay, 0))
            #expect(isClose(NightValues.rmssd(demo.series.map { $0.measure?.value }), 72) && isClose(demo.ownRMSSD.night.mean, 72), "\(number)")
        }
    }

    /// Was zu weit weg liegt, bleibt auf der Seite sichtbar, zählt aber nirgends mit. Wert, Anzahl und Seite nennen immer dasselbe.
    @Test func ausreisserStehtDaUndZaehltNicht() {
        let night = SleepSession(segments: [segment(0, 2, .deep), segment(2, 7)]), series = [stamp(1), stamp(3), stamp(5)]
        func shown(_ values: [Double?]) -> (night: MeasuredNight, count: Int?) {
            var cache = NightCache()
            for (item, value) in zip(series, values) { cache.setMeasure(result(value), series: item.id) }
            return (MeasuredNight(day: lastDay, night: night, series: series, cache: cache, at: at(lastDay, 8)), cache.measurements(in: night, series: series, at: at(lastDay, 8)))
        }
        let one = shown([120, 50, 48])
        #expect(one.night.value == 49 && one.night.counted == 2 && one.count == 2); #expect(one.night.series.count == 3 && one.night.series.map(one.night.isOutlier) == [true, false, false])
        #expect(one.night.ownRMSSD == .init(night: [50, 48], deep: []))
        // Es bleibt nur eine. Weniger sicher ist sie erst außerhalb des üblichen Bereichs.
        let two = shown([120, 50, 20])
        #expect(two.night.doubt(in: nil) == nil && two.night.doubt(in: 40...60) == nil && two.night.doubt(in: 60...90) == .single && one.night.doubt(in: 60...90) == nil)
        #expect(two.night.value == 50 && two.night.counted == 1 && two.count == 1); #expect(two.night.series.map(two.night.isOutlier) == [true, false, true])
        // Eine gestörte ist kein Ausreißer, und mit nur zwei guten gibt es keinen.
        let pair = shown([120, 50, nil])
        #expect(pair.night.doubt(in: 90...95) == nil && pair.night.value == 85 && pair.night.counted == 2 && pair.count == 2); #expect(!pair.night.series.contains(where: pair.night.isOutlier))
        // Solange eine fehlt, ist noch keine ein Ausreißer: Kommt eine vierte mit 32 dazu, zählt auch die 30.
        let more = series + [stamp(6)]
        var cache = NightCache()
        for (item, value) in zip(more, [30.0, 70, 75]) { cache.setMeasure(result(value), series: item.id) }
        func late() -> MeasuredNight { MeasuredNight(day: lastDay, night: night, series: more, cache: cache, at: at(lastDay, 8)) }
        #expect(late().isReading && late().value == nil && late().counted == 3 && !late().series.contains(where: late().isOutlier))
        cache.setMeasure(result(32), series: more[3].id)
        #expect(!late().isReading && late().value == 51.75 && late().counted == 4)
    }

    /// SDNN und RMSSD derselben Schläge, von Hand: Die Hälfte der 60 Abstände liegt bei 1000 ms, die andere bei 1050.
    @Test func sdnnDerselbenSchlaege() throws {
        let measure = HeartbeatSeries.measure(beats(steady(60)))
        #expect(isClose(measure.rmssd, 50)); #expect(isClose(measure.sdnn, 25.21))
        // Ein einzelner Ausreißer verfälscht auch die SDNN nicht.
        let sdnn = try #require(HeartbeatSeries.measure(beats(steady(30) + [700, 1300] + steady(30))).sdnn)
        #expect(abs(sdnn - 25.2) < 0.2)
    }

    @Test func vergleichMitAppleHealth() {
        let night = SleepSession(segments: [segment(0, 2, .deep), segment(2, 3, .awake), segment(3, 7)]), series = [stamp(1), stamp(4), stamp(6)]
        var cache = NightCache()
        for (item, value) in zip(series, [40.0, 60, 110]) { cache.setMeasure(result(value), series: item.id) }
        let sdnn = [(-1.0, 500.0), (0.5, 50), (1.5, 70), (2.5, 500), (5, 120), (8, 500)].map { Sample(at(lastDay, $0.0), $0.1) }
        func shown(_ apple: MeasuredNight.AppleSamples) -> MeasuredNight { MeasuredNight(day: lastDay, night: night, series: series, cache: cache, apple: apple, at: at(lastDay, 8)) }
        let found = shown(.init(sdnn: sdnn, rmssd: []))
        #expect(found.appleSDNN == .init(night: [50, 70, 120], deep: [50, 70])); #expect(found.appleSDNN.night.median == 70 && found.appleSDNN.night.mean == 80 && found.appleSDNN.deep.mean == 60)
        #expect(found.ownRMSSD == .init(night: [40, 60, 110], deep: [40])); #expect(found.value == 70 && found.value == found.ownRMSSD.night.mean)
        // Die Seite unterscheidet: Datenart unbekannt, da ohne Werte, da mit Werten, nicht lesbar.
        var broken = MeasuredNight.AppleSamples(sdnn: sdnn); broken.hasFailed = true
        #expect(shown(.init(sdnn: sdnn)).appleSource == .unknown); #expect(shown(.init(sdnn: sdnn, rmssd: [])).appleSource == .empty)
        #expect(shown(.init(sdnn: sdnn, rmssd: sdnn)).appleSource == .found(sdnn.count)); #expect(shown(broken).appleSource == .failed)
        // Die Datenart gibt es, aber keine Messung. Ohne die Datenart fehlt die Zeile.
        #expect(found.appleRMSSD?.night.count == 0 && found.appleRMSSD?.night.median == nil); #expect(shown(.init(sdnn: sdnn)).appleRMSSD == nil)
        #expect(found.series.map(\.stage) == [.deep, .core, .core])
    }

    /// Im Bereich und trotzdem merklich ungünstiger als das eigene Mittel: Dafür zieht die Erholung schon Punkte ab.
    @Test func satzUnterDeinemMittel() {
        func leaning(_ kind: VitalReport.Kind, _ value: Double?, _ low: Double, _ high: Double) -> String? {
            VitalReport(kind: kind, name: "", unit: "", value: value, low: low, high: high, standing: .good, history: []).leaning
        }
        // Eine Mitte für Satz und Pfeil: 100 liegt über dem Mittel von 48 bis 175, auch wenn die einfache Mitte 111,5 wäre.
        func usual(_ kind: VitalReport.Kind, _ low: Double?, _ high: Double?) -> Double? {
            VitalReport(kind: kind, name: "", unit: "", value: 100, low: low, high: high, standing: .good, history: []).usual
        }
        #expect(isClose(usual(.hrv, 48, 175), 91.65)); #expect(usual(.restingHeartRate, 48, 56) == 52); #expect(usual(.hrv, nil, 90) == nil)
        // Mitte auf der ln-Skala: √(40 × 90) = 60, merklich ab 3 ms.
        #expect(leaning(.hrv, 56.9, 40, 90) == "unter deinem Mittel"); #expect(leaning(.hrv, 57.1, 40, 90) == nil); #expect(leaning(.hrv, 80, 40, 90) == nil)
        #expect(leaning(.hrv, 39, 40, 90) == nil); #expect(leaning(.hrv, nil, 40, 90) == nil)
        #expect(leaning(.restingHeartRate, 53.1, 48, 56) == "über deinem Mittel"); #expect(leaning(.restingHeartRate, 52.9, 48, 56) == nil); #expect(leaning(.restingHeartRate, 49, 48, 56) == nil)
        #expect(leaning(.respiratoryRate, 15, 13, 15) == nil)
    }

    /// Ohne gute HRV gibt es keine Erholung und deshalb auch keine Abstufung, keine Obergrenze und keine Warnung.
    @Test func erholungOhneVariabilitaetWirdNichtAbgestuft() {
        func report(_ value: Double?) -> DayReport { run(history(40) { $1.overnightRMSSD = $0 == 0 ? value : 60 }).days[lastDay]! }
        let usual = report(60), low = report(30), none = report(nil)
        #expect(low.recovery!.score < usual.recovery!.score)
        #expect(none.recovery == nil && none.recoveryGap == .variability && !none.load!.isLimitOnly && none.unusualVitals.isEmpty)
        #expect(!none.briefings.contains { $0.topic == .recovery })
    }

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
        for (item, value) in zip(series, [40.0, 900, 60]) { cache.setMeasure(result(value), series: item.id) }
        #expect(cache.variability(in: night, series: series, at: at(lastDay, 12)) == 50)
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

    /// Eine Nacht mit nur einer guten Messreihe hat einen Wert, und die Seite des Werts sagt es dazu. Bei SDNN gibt es die Angabe nicht.
    @Test func ausEinerMessung() {
        let hrv = vital(.hrv, run(history(40) { $1.overnightRMSSD = 40; $1.overnightSeries = $0 == 0 ? 1 : 3 }))
        #expect(hrv.value == 40 && hrv.measurements == 1)
        #expect(vital(.hrv, run(history(40) { $1.overnightSeries = 1 })).measurements == nil)
    }

    /// Zwei Messungen, vier Stunden auseinander: Der Wert bleibt ihr Mittel, erst ab dem 2,5-Fachen steht „weniger sicher“ dabei.
    @Test func zweiWeitAuseinander() {
        let night = SleepSession(segments: [segment(0, 7)]), series = [stamp(1), stamp(5)], noon = at(lastDay, 12)
        func cache(_ values: [Double?]) -> NightCache {
            var cache = NightCache()
            for (item, value) in zip(series, values) { cache.setMeasure(result(value), series: item.id) }
            return cache
        }
        let cases: [(values: [Double?], value: Double?, isSpread: Bool?)] = [([40, 101], 70.5, true), ([40, 100], 70, false), ([101, 40], 70.5, true), ([40, nil], 40, false), ([nil, nil], nil, nil)]
        for (values, value, isSpread) in cases {
            #expect(cache(values).variability(in: night, series: series, at: noon) == value); #expect(cache(values).isSpread(in: night, series: series, at: noon) == isSpread, "\(values)")
            #expect((MeasuredNight(day: lastDay, night: night, series: series, cache: cache(values), at: noon).doubt(in: nil) == .spread) == (isSpread ?? false))
        }
    }

    /// Die Anzahl allein ist kein Hinweis, sonst stünde er bei manchen Uhren fast jede Nacht da.
    @Test func wenigerSicher() {
        func doubt(_ value: Double, _ count: Int?, isSpread: Bool = false, nights: Int = 40) -> NightDoubt? {
            vital(.hrv, run(history(nights) { $1.overnightRMSSD = $0 == 0 ? value : 60 + Double($0 % 7); $1.overnightSeries = $0 == 0 ? count : 2; $1.overnightIsSpread = $0 == 0 && isSpread })).doubt
        }
        #expect(doubt(63, 1) == nil && doubt(63, 2) == nil && doubt(130, 2) == nil); #expect(doubt(130, 1) == .single && doubt(30, 1) == .single)
        #expect(doubt(63, 2, isSpread: true) == .spread); #expect(doubt(130, nil) == nil)
        #expect(doubt(130, 1, nights: 3) == nil, "Ohne üblichen Bereich lässt sich nichts sagen")
    }

    /// Der Schnitt von Hand: nur Nächte mit Wert, jede zählt gleich, ab vier. Am letzten Tag zählt der achte Tag davor nicht mehr mit.
    @Test func schnittDerWoche() {
        func week(_ values: [Int: Double], substitute: Double? = 60) -> (WeekAverage?, VitalReport) {
            let hrv = vital(.hrv, run(history(40) { $1.overnightRMSSD = $0 < 8 ? values[$0] : 200; $1.overnightHRV = substitute; $1.overnightSeries = $0 == 1 ? 3 : 1 }))
            return (hrv.week(until: lastDay, calendar: berlin), hrv)
        }
        let four = week([0: 40, 1: 80, 3: 50, 6: 70, 7: 500])
        #expect(four.0?.nights == 4 && four.0?.value == 60)
        // Ohne Wert in der letzten Nacht bleibt der Schnitt, unter vier Nächten gibt es keinen.
        let without = week([1: 80, 3: 50, 5: 40, 6: 70])
        #expect(without.1.value == nil && without.0?.value == 60)
        let three = week([0: 40, 1: 80, 3: 50])
        #expect(three.0?.nights == 3 && three.0?.value == nil)
        #expect(vital(.restingHeartRate, run(history(40))).week(until: lastDay, calendar: berlin) == nil)
        // Die Linie beginnt am siebten Tag des Verlaufs und endet beim gezeigten Schnitt.
        let curve = four.1.weekCurve(until: lastDay, calendar: berlin)
        #expect(curve.first?.date == lastDay.adding(-23).start(berlin) && curve.first?.value == 200); #expect(curve.last?.date == lastDay.start(berlin) && curve.last?.value == 60)
    }

    /// Gilt SDNN, rechnet der Schnitt nur mit SDNN, auch wenn einzelne Nächte einen RMSSD haben.
    @Test func schnittMischtNie() {
        let hrv = vital(.hrv, run(history(40) { if $0 < 10 { $1.overnightRMSSD = 40 } }))
        #expect(hrv.week(until: lastDay, calendar: berlin)?.value == 60); #expect(hrv.weekCurve(until: lastDay, calendar: berlin).allSatisfy { $0.value == 60 })
    }

    /// Der Schnitt steht nur daneben: Mit denselben letzten Werten bleibt die Erholung gleich, egal ob Nächte „weit auseinander“ heißen.
    @Test func hinweisAendertDieErholungNicht() {
        func score(_ isSpread: Bool) -> Double? { run(history(40) { $1.overnightRMSSD = 60 + Double($0 % 7); $1.overnightSeries = 2; $1.overnightIsSpread = isSpread }).days[lastDay]?.recovery?.score }
        #expect(score(true) != nil && score(true) == score(false))
    }

    @Test func ohneZugriffBleibtEsBeiSDNN() {
        let output = run(history(40))
        #expect(output.basis.variability == .sdnn); #expect(vital(.hrv, output).value == 60)
    }

    @Test func umschaltenMischtNie() {
        // Erst ab 60 % der letzten 30 Tage gilt die neue Größe, dann für alle Tage.
        let cases: [(Int, NightBasis.Variability, Double)] = [(1, .sdnn, 60), (17, .sdnn, 60), (18, .rmssd, 40), (40, .rmssd, 40)]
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
        #expect(output.days[lastDay]!.recovery == nil && output.days[lastDay]!.recoveryGap == .variability)
    }

    @Test func ruhepulsMischtNie() {
        let apple = run(history(40) { $1.overnightHeartRate = nil })
        #expect(apple.basis.pulse == .appleHealth); #expect(vital(.restingHeartRate, apple).value == 54)
        let part = apple.days[lastDay]!.recovery!.parts.first { $0.id == "heartRate" }!
        #expect(part.name == RecoveryReport.PartName.restingHeartRate.rawValue && part.valueText == "54 S/min")
        // Eine Nacht ohne Uhr: kein Wert statt des Ruhepulses aus Apple Health.
        let missing = run(history(40) { if $0 == 0 { $1.overnightHeartRate = nil; $1.heartRate = [] } })
        #expect(missing.basis.pulse == .sleep); #expect(vital(.restingHeartRate, missing).value == nil)
        #expect(missing.days[lastDay]!.recovery == nil && missing.days[lastDay]!.recoveryGap == .pulse); #expect(run(history(40)).days[lastDay]!.recovery!.parts.filter { $0.id == "heartRate" }.count == 1)
    }

    @Test func wahlIstStabil() {
        // Nach einem klaren Wechsel gilt der neue Stand. Gibt es länger nichts, bleibt es beim letzten.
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

    /// Die Wahl an jedem Tag von `from` bis heute, so wie die App sie an dem Tag getroffen hätte. `loaded`: So viele Tage liest sie.
    private func choices(_ days: Int, from: Int, loaded: Int, _ change: @escaping (Int, inout DayRecord) -> Void) -> [NightBasis.Pulse] {
        let all = history(days) { offset, r in r.heartRate = []; r.hrv = []; change(days - 1 - offset, &r) }
        return (from..<days).map { index -> NightBasis.Pulse in
            let today = lastDay.number - (days - 1 - index)
            let read = all.filter { $0.key.number > today - loaded && $0.key.number <= today }
            return NightBasis(records: read, today: DayKey(number: today)).pulse
        }
    }

    @Test func seltenesTragenSpringtNicht() {
        for loaded in [60, 365] {
            // Eine oder zwei Nächte pro Woche mit Uhr.
            for nights in 1...2 {
                let found = choices(200, from: 21, loaded: loaded) { if $0 % 7 >= nights { $1.overnightHeartRate = nil } }
                #expect(Set(found) == [.appleHealth], "\(nights) \(loaded)")
            }
        }
    }

    /// Dazwischen (40 bis 60 %) entschiede sonst der erste geladene Tag, und der rückt täglich weiter.
    @Test func regelmaessigeLueckenSpringenNicht() {
        let worn: [(String, @Sendable (Int) -> Bool)] = [
            ("jede zweite", { $0 % 2 == 0 }), ("Montag, Mittwoch, Freitag", { [0, 2, 4].contains($0 % 7) }), ("drei am Stück", { $0 % 7 < 3 }), ("zwei an, zwei aus", { $0 % 4 < 2 }),
        ]
        for loaded in [60, 90, 365] {
            for (name, isWorn) in worn {
                let found = choices(160, from: 40, loaded: loaded) { if !isWorn($0) { $1.overnightHeartRate = nil } }
                #expect(Set(found) == [.appleHealth], "\(name) \(loaded)")
            }
        }
    }

    @Test func naechtlichesTragenSpringtNicht() {
        for loaded in [60, 365] {
            // Urlaub ohne Uhr: ganz ohne Werte oder nur tagsüber getragen.
            let away = choices(200, from: 1, loaded: loaded) { index, r in
                if (100..<107).contains(index) { r.overnightHeartRate = nil; r.restingHeartRate = nil }
                if (150..<157).contains(index) { r.overnightHeartRate = nil }
            }
            #expect(Set(away) == [.sleep], "\(loaded)")
        }
        // Wer die Uhr dauerhaft nur noch am Tag trägt, wechselt genau einmal.
        let changed = choices(200, from: 1, loaded: 365) { if $0 >= 100 { $1.overnightHeartRate = nil } }
        #expect(zip(changed, changed.dropFirst()).filter { $0 != $1 }.count == 1 && changed.last == .appleHealth)
    }

    @Test func einName() throws {
        let part = try #require(run(history(40)).days[lastDay]?.recovery?.parts.first { $0.id == "heartRate" })
        #expect(part.name == "Ruhepuls")
        func marker(_ name: BioAgeReport.Marker.Name) -> BioAgeReport.Marker {
            BioAgeReport.Marker(id: "", group: .fitness, name: name.rawValue, valueText: "", targetText: "", years: 0, isMeasured: true, missingTrust: 0)
        }
        #expect(marker(.restingHeartRate).title(NightBasis(pulse: .sleep)) == "Ruhepuls (Apple Health)")
        #expect(marker(.restingHeartRate).title(NightBasis(pulse: .appleHealth)) == "Ruhepuls"); #expect(marker(.steps).title(NightBasis()) == "Schritte")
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
        let recent = at(lastDay, -1000), now = at(lastDay, 12)
        func work(_ cache: NightCache, readsPulse: Bool = true) -> NightCache.Work { cache.work(nights: [old, night], series: series, recent: recent, readsPulse: readsPulse, at: now) }
        var cache = NightCache()
        #expect(work(cache) == .init(now: new.map(\.id), later: [before.id], pulses: [old]))
        #expect(work(cache, readsPulse: false).pulses.isEmpty)
        cache.setMeasure(result(50), series: new[0].id); cache.setMeasure(result(nil), series: new[1].id)      // auch „kein Wert“ ist fertig
        cache.setMeasure(result(30), series: before.id); _ = cache.setPulse(51, night: old, at: now)
        #expect(work(cache) == .init())
        #expect(cache.variability(in: night, series: series, at: now) == 50 && cache.measurements(in: night, series: series, at: now) == 1); #expect(cache.pulse(in: old) == 51)      // eine von zweien zählt, sie reicht
        _ = cache.setFailure(series: UUID(), at: now)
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
        let found = await NightReading.gather(Array(0..<60)) { job -> NightReading.Outcome<Double> in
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
        #expect(await NightReading.gather(Array(0..<20), until: .distantPast) { _ -> NightReading.Outcome<Double> in .value(1) }.isEmpty)
        // Gesperrtes Gerät: Der Rest bleibt offen statt als gescheitert zu gelten.
        let counter = Counter()
        let found = await NightReading.gather(Array(0..<200)) { _ -> NightReading.Outcome<Double> in await counter.enter(); return .unavailable }
        let started = await counter.started
        #expect(found.isEmpty && started <= 2 * NightReading.limit)
    }

    // MARK: Gedächtnis

    @Test func pulsWirdErneuert() {
        let night = SleepSession(segments: [segment(-2000, -1994)]), day = 86_400.0, start = at(lastDay, 12)
        var cache = NightCache()
        func isDue(_ days: Double) -> Bool {
            !cache.work(nights: [night], series: [], recent: at(lastDay, 0), readsPulse: true, at: start.addingTimeInterval(days * day)).pulses.isEmpty
        }
        // Leer: nach einem Tag wieder, jedes Mal.
        let first = cache.setPulse(nil, night: night, at: start)
        #expect(!first); #expect(!isDue(0.9)); #expect(isDue(1))
        let still = cache.setPulse(nil, night: night, at: start.addingTimeInterval(day))
        #expect(!still); #expect(!isDue(1.9)); #expect(isDue(2))
        // Der Puls ist da: nach 1, 2, 4 Tagen und so weiter, höchstens 30.
        let arrived = cache.setPulse(51, night: night, at: start)
        #expect(arrived); #expect(!isDue(0.9)); #expect(isDue(1))
        let same = cache.setPulse(51, night: night, at: start)
        #expect(!same); #expect(!isDue(1.9)); #expect(isDue(2))
        for _ in 0..<8 { _ = cache.setPulse(51, night: night, at: start) }
        #expect(!isDue(29.9)); #expect(isDue(30))
        let other = cache.setPulse(53, night: night, at: start)
        #expect(other); #expect(isDue(1)); #expect(isDue(-1)); #expect(cache.pulse(in: night) == 53)
    }

    @Test func abbruchIstKeinErgebnis() async {
        // Der Strom endet nach einem Abbruch still mit einem Teil oder mit irgendeinem Fehler.
        struct Wrapped: Error {}
        typealias Found = NightReading.Outcome<Double>
        let quiet = Task { await NightReading.outcome(of: { () -> Found in while !Task.isCancelled { await Task.yield() }; return .value(12) }, onError: { _ in .failed }) }
        let loud = Task { await NightReading.outcome(of: { () -> Found in while !Task.isCancelled { await Task.yield() }; throw Wrapped() }, onError: { _ in .failed }) }
        quiet.cancel(); loud.cancel()
        #expect(await quiet.value == .unavailable); #expect(await loud.value == .unavailable)
        #expect(await NightReading.outcome(of: { () -> Found in throw CancellationError() }, onError: { _ in .failed }) == .unavailable)
        #expect(await NightReading.outcome(of: { () -> Found in throw Wrapped() }, onError: { _ in .failed }) == .failed)
        #expect(await NightReading.outcome(of: { () -> Found in .value(12) }, onError: { _ in .failed }) == .value(12))
        // Noch keine Schläge da: später noch einmal. Zu wenige: fertig, ohne Wert.
        #expect(HeartbeatSeries.outcome([]) == .failed); #expect(HeartbeatSeries.outcome(beats(steady(5))) == .value(SeriesMeasure(beats: 6, counted: 4, rmssd: nil, problem: .tooFew)))
    }

    @Test func gescheitertesWartetKurz() {
        let id = UUID(), now = at(lastDay, 12), work = NightCache.Work(now: [id])
        var setbacks = NightSetbacks()
        setbacks.add(id, at: now)
        #expect(setbacks.without(work, at: now.addingTimeInterval(599)) == .init()); #expect(setbacks.without(work, at: now.addingTimeInterval(600)) == work)
    }

    private actor Reads {
        var series: [UUID] = [], pulses = 0
        func add(_ id: UUID) { series.append(id) }
        func addPulse() { pulses += 1 }
    }
    private var file: URL { FileManager.default.temporaryDirectory.appendingPathComponent("nachtwerte-\(UUID().uuidString).json") }

    @Test func gedaechtnisLiestJedeReiheEinmal() async {
        let night = SleepSession(segments: [segment(0, 6)]), old = SleepSession(segments: [segment(-2000, -1994)]), found = result(40)
        let early = SeriesStamp(id: UUID(), start: at(lastDay, -1999), end: at(lastDay, -1998.98)), again = SeriesStamp(id: UUID(), start: at(lastDay, -1997), end: at(lastDay, -1996.98)), series = [early, again, stamp(1), stamp(3)]
        let file = self.file, reads = Reads(), news = NightNews()
        defer { try? FileManager.default.removeItem(at: file) }
        let reader = NightMemory.Reader(series: { await reads.add($0); return .value(found) }, pulse: { _ in await reads.addPulse(); return .value(51) }, announce: { news.post() })
        func load(_ memory: NightMemory) async -> NightCache {
            await memory.values(for: [night, old], series: series, recent: at(lastDay, -1000), readsPulse: true, round: memory.round, reader: reader)
        }
        let memory = NightMemory(file: file, patience: 60)
        let first = await load(memory)
        #expect(first.variability(in: night, series: series, at: at(lastDay, 12)) == 40)      // Neuere Nächte liest das Laden mit.
        await memory.settled()
        let second = await load(memory)
        #expect(second.variability(in: old, series: series, at: at(lastDay, 12)) == 40 && second.pulse(in: old) == 51)
        // Auch nach einem Neustart wird nichts noch einmal gelesen.
        let third = await load(NightMemory(file: file, patience: 60))
        #expect(third == second)
        let seen = await reads.series, pulses = await reads.pulses
        #expect(seen.count == 4 && Set(seen) == Set(series.map(\.id)) && pulses == 1)
    }

    @Test func abgebrochenesLadenHoltNach() async {
        let night = SleepSession(segments: [segment(0, 6)]), series = [stamp(1), stamp(3)], file = self.file, found = result(40)
        defer { try? FileManager.default.removeItem(at: file) }
        let memory = NightMemory(file: file, patience: 60)
        let blocked = NightMemory.Reader(series: { _ in .unavailable }, pulse: { _ in .unavailable }, announce: {})
        let open = NightMemory.Reader(series: { _ in .value(found) }, pulse: { _ in .value(51) }, announce: {})
        let first = await memory.values(for: [night], series: series, recent: at(lastDay, -1000), readsPulse: true, round: memory.round, reader: blocked)
        await memory.settled()
        let second = await memory.values(for: [night], series: series, recent: at(lastDay, -1000), readsPulse: true, round: memory.round, reader: open)
        #expect(first.variability(in: night, series: series, at: at(lastDay, 12)) == nil); #expect(second.variability(in: night, series: series, at: at(lastDay, 12)) == 40)
    }

    @Test func loeschenGewinntGegenLaufendesLaden() async {
        let night = SleepSession(segments: [segment(0, 6)]), series = [stamp(1)], file = self.file, found = result(40)
        defer { try? FileManager.default.removeItem(at: file) }
        let memory = NightMemory(file: file, patience: 60), round = memory.round
        // Das Laden begann vor dem Löschen und kommt erst danach bei den Nächten an.
        await memory.forget()
        let reader = NightMemory.Reader(series: { _ in .value(found) }, pulse: { _ in .value(51) }, announce: {})
        let late = await memory.values(for: [night], series: series, recent: at(lastDay, -1000), readsPulse: true, round: round, reader: reader)
        #expect(late == NightCache()); #expect(!FileManager.default.fileExists(atPath: file.path))
        // Gelöscht, während gerade gelesen wird.
        let deleting = NightMemory.Reader(series: { _ in await memory.forget(); return .value(found) }, pulse: { _ in .value(51) }, announce: {})
        let during = await memory.values(for: [night], series: series, recent: at(lastDay, -1000), readsPulse: true, round: memory.round, reader: deleting)
        #expect(during == NightCache()); #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func meldungWartetAufZuhoerer() {
        final class Count: @unchecked Sendable { var value = 0 }
        let news = NightNews(), count = Count()
        news.post()
        let id = news.listen { count.value += 1 }
        #expect(count.value == 1)
        news.post(); #expect(count.value == 2)
        news.stop(id); news.post(); #expect(count.value == 2)
    }
}
