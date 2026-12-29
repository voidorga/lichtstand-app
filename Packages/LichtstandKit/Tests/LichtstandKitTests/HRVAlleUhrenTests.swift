import Foundation
import Testing
@testable import LichtstandKit

/// Derselbe Weg für jede Uhr, vom einzelnen Schlag bis zum Bericht: ältere liefern 1 bis 3 Messreihen je Nacht, neuere wohl alle 5 Minuten eine.
/// Alle Schläge sind nachgestellt.
@Suite struct HRVAlleUhrenTests {
    private static let many = 90

    private struct Night { var day: DayKey, stamps: [SeriesStamp] = [], beats: [[Heartbeat]] = [] }
    private struct Loaded { var records: [DayKey: DayRecord], memory: NightMemory, stamps: [SeriesStamp] }

    /// Gleichmäßiges Atmen. Bei 1000 ms Abstand ist jeder Unterschied genau `swing`, der RMSSD also auch.
    private func breathing(_ base: Double, swing: Double, minutes: Double = 1) -> [Heartbeat] {
        var time = 0.0, beats = [Heartbeat(0)]
        for index in 0..<Int(minutes * 60) {
            let phase: Double = 2 * Double.pi * 0.25 * base / 1000 * Double(index)
            time += (base + swing * sin(phase)) / 1000
            beats.append(Heartbeat(time))
        }
        return beats
    }

    /// Jeder `step`-te Schlag sitzt falsch. Bei jedem zweiten fällt es auf, bei jedem vierten und hoher HRV nicht.
    private func disturbed(swing: Double, step: Int) -> [Heartbeat] {
        var beats = breathing(1200, swing: swing)
        let errors = [0.18, -0.09, 0.24, -0.14, 0.06]
        for (number, index) in stride(from: 4, to: 58, by: step).enumerated() { beats[index].time += errors[number % 5] }
        return beats
    }

    /// Der RMSSD steigt über die Nacht um bis zu 20 %, Mittel und Median sind bei jeder Anzahl genau `value`.
    private func night(_ day: DayKey, value: Double, count: Int, minutes: Double = 1) -> Night {
        var night = Night(day: day)
        let step: Double = count > 3 ? 5 : 120, middle = Double(count - 1) / 2
        for index in 0..<count {
            let start = at(day, -1).addingTimeInterval((5 + Double(index) * step) * 60)
            night.stamps.append(SeriesStamp(id: UUID(), start: start, end: start.addingTimeInterval(minutes * 60)))
            let share: Double = 0.2 * (Double(index) - middle) / Double(count)
            night.beats.append(breathing(1000, swing: value * (1 + share), minutes: minutes))
        }
        return night
    }

    /// Wert der Nacht vor `offset` Tagen, in jeder Welt derselbe.
    private func usual(_ offset: Int) -> Double { 50 + [-6.0, 3, 0, 5, -4, 2, -1][offset % 7] }
    private func nights(_ count: Int, series: (Int) -> Int) -> [Night] {
        (0..<count).map { night(DayKey(number: lastDay.number - $0), value: usual($0), count: series($0)) }
    }

    /// Liest wie die App: Schläge über `NightMemory`, daraus Wert und Anzahl der Nacht. SDNN gibt es jede Nacht dazu (60 ms), sie darf nie einspringen.
    private func load(_ nights: [Night]) async -> Loaded {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("alle-uhren-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        var found: [UUID: [Heartbeat]] = [:]
        for night in nights { for (stamp, beats) in zip(night.stamps, night.beats) { found[stamp.id] = beats } }
        let known = found, stamps = nights.flatMap(\.stamps).sorted { $0.start < $1.start }
        var records = history(nights.count)
        let reader = NightMemory.Reader(series: { HeartbeatSeries.outcome(known[$0] ?? []) }, pulse: { _ in .failed }, announce: {})
        let memory = NightMemory(file: file, patience: 86_400)      // darf auf einem langsamen Rechner nicht ablaufen
        let cache = await memory.values(for: records.values.compactMap(\.sleep), series: stamps, recent: at(lastDay, -5000), readsPulse: false, round: memory.round, reader: reader)
        for (day, record) in records {
            guard let main = record.sleep else { continue }
            records[day]?.overnightRMSSD = cache.variability(in: main, series: stamps, at: at(lastDay, 12))
            records[day]?.overnightSeries = cache.measurements(in: main, series: stamps, at: at(lastDay, 12))
        }
        return Loaded(records: records, memory: memory, stamps: stamps)
    }

    private func vital(_ output: EngineOutput, _ day: DayKey = lastDay) throws -> VitalReport { try #require(output.days[day]?.vitals.first { $0.kind == .hrv }) }
    private func isClose(_ value: Double?, _ expected: Double?) -> Bool {
        guard let value, let expected else { return false }
        return abs(value - expected) < 0.01
    }

    @Test func einBisDreiMessreihen() async throws {
        for count in 1...3 {
            let output = run(await load(nights(40) { $0 == 0 ? count : 1 + $0 % 3 }).records), hrv = try vital(output)
            #expect(output.basis.variability == .rmssd)
            #expect(isClose(hrv.value, usual(0)) && hrv.measurements == count, "\(count)")
        }
    }

    @Test func alleFuenfMinuten() async throws {
        let hrv = try vital(run(await load(nights(20) { _ in Self.many }).records))
        #expect(isClose(hrv.value, usual(0)) && hrv.measurements == Self.many); #expect(hrv.low != nil && hrv.standing == .good)
        // Messreihen von 5 Minuten schließen direkt aneinander an.
        let long = try vital(run(await load([night(lastDay, value: 50, count: Self.many, minutes: 5)]).records))
        #expect(isClose(long.value, 50) && long.measurements == Self.many)
    }

    /// Fünf erkannte Störungen fallen weg und fünf unerkannte, weil sie zu weit von den anderen weg liegen. Ein Mittel über alle wäre zu hoch.
    @Test func gestoerteUnterVielen() async throws {
        var only = night(lastDay, value: 50, count: Self.many)
        for index in [5, 23, 41, 59, 77] { only.beats[index] = disturbed(swing: 40, step: 2) }
        for index in [14, 32, 50, 68, 86] { only.beats[index] = disturbed(swing: 90, step: 4) }
        #expect(HeartbeatSeries.measure(only.beats[5]).problem == .erratic && HeartbeatSeries.measure(only.beats[14]).problem == nil)
        let record = try #require(await load([only]).records[lastDay]), value = try #require(record.overnightRMSSD)
        #expect(record.overnightSeries == Self.many - 10); #expect(abs(value - 50) < 1)
        let counted = only.beats.compactMap { HeartbeatSeries.measure($0).value }, mean = try #require(Maths.mean(counted))
        #expect(mean - 50 > 3)
    }

    /// Neue Uhr vor 20 Nächten: Größe, Werte und üblicher Bereich sind an jedem Tag dieselben, als hätte niemand gewechselt. Mehr Messungen
    /// lassen dieselbe Abweichung in der Erholung nur stärker zählen, nie in die andere Richtung.
    @Test func wechselZurNeuenUhr() async throws {
        let old = await load(nights(50) { 1 + $0 % 3 }).records, new = await load(nights(50) { $0 < 20 ? Self.many : 1 + $0 % 3 }).records
        let before = run(old), after = run(new)
        #expect(before.basis == after.basis && after.basis.variability == .rmssd)
        for offset in 0..<30 {
            let day = DayKey(number: lastDay.number - offset), expected = try vital(before, day), hrv = try vital(after, day)
            #expect(NightBasis(records: new, today: day).variability == .rmssd, "\(offset)")
            #expect(isClose(hrv.value, usual(offset)) && hrv.standing == .good, "\(offset)")
            #expect(isClose(hrv.low, expected.low) && isClose(hrv.high, expected.high), "\(offset)")
            func shift(_ output: EngineOutput) throws -> Double { try #require(output.days[day]?.recovery?.parts.first { $0.id == "hrv" }).points - RecoveryModel.points(z: 0) }
            let few = try shift(before), many = try shift(after)
            #expect(offset < 20 ? abs(many) >= abs(few) - 0.01 && many * few >= -0.01 : isClose(many, few), "\(offset)")
            #expect(hrv.measurements == (offset < 20 ? Self.many : 1 + offset % 3), "\(offset)")
        }
    }

    /// Apples eigener RMSSD steht nur daneben, auch wenn er ganz anders ist. In `DayRecord` gibt es dafür kein Feld (`Scripts/pruefe.sh`).
    @Test func appleWertRechnetNichtMit() async throws {
        let loaded = await load([night(lastDay, value: 50, count: Self.many)]), main = try #require(loaded.records[lastDay]?.sleep)
        let samples = loaded.stamps.map { Sample($0.start, 150) }
        let with = await loaded.memory.measured([lastDay: main], series: loaded.stamps, apple: .init(rmssd: samples), at: at(lastDay, 12))
        let without = await loaded.memory.measured([lastDay: main], series: loaded.stamps, apple: .init(), at: at(lastDay, 12))
        #expect(with.first?.appleRMSSD?.night.median == 150 && without.first?.appleRMSSD == nil)
        #expect(isClose(with.first?.value, 50) && with.first?.value == without.first?.value && with.first?.ownRMSSD == without.first?.ownRMSSD)
        #expect(loaded.records[lastDay]?.overnightRMSSD == with.first?.value)
    }

    /// Alle Messreihen von 70 Nächten kommen an die Reihe, die letzte Nacht zuerst: Ihr Wert wartet nicht auf die anderen.
    @Test func letzteNachtZuerst() {
        var stamps: [SeriesStamp] = []
        for offset in (0..<70).reversed() {
            for index in 0..<Self.many {
                let start = at(DayKey(number: lastDay.number - offset), -1).addingTimeInterval(Double(5 + index * 5) * 60)
                stamps.append(SeriesStamp(id: UUID(), start: start, end: start.addingTimeInterval(60)))
            }
        }
        let work = NightCache().work(nights: history(70).values.compactMap(\.sleep), series: stamps, recent: at(lastDay, -5000), readsPulse: false, at: at(lastDay, 12))
        #expect(work.now.count == 70 * Self.many && work.later.isEmpty)
        #expect(Array(work.now.prefix(Self.many)) == stamps.suffix(Self.many).map(\.id))
    }
}
