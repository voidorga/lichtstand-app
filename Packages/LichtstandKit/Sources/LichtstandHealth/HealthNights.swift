#if canImport(HealthKit)
import Foundation
import HealthKit
import LichtstandKit

extension HKHeartbeatSeriesSample {
    var stamp: SeriesStamp { SeriesStamp(id: uuid, start: startDate, end: endDate) }
}

extension HealthGateway {
    /// Nur die Liste der Messreihen, die Schläge selbst liest `NightMemory`.
    func heartbeatSeries(from: Date, to: Date) async throws -> [HKHeartbeatSeriesSample] {
        #if os(watchOS)
        return []
        #else
        return try await orEmpty([]) {
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let query = HKSampleQueryDescriptor(predicates: [.heartbeatSeries(predicate)], sortDescriptors: [SortDescriptor(\.startDate)], limit: nil)
            return try await query.result(for: self.store)
        }
        #endif
    }

    private func variability(of sample: HKHeartbeatSeriesSample) async -> NightReading.Outcome<SeriesMeasure> {
        await outcome {
            var beats: [Heartbeat] = []
            for try await beat in HKHeartbeatSeriesQueryDescriptor(sample).results(for: self.store) {
                beats.append(Heartbeat(beat.timeIntervalSinceStart, precededByGap: beat.precededByGap))
            }
            // Ein Abbruch beendet den Strom auch still. Ein Teil der Schläge ist kein Ergebnis.
            try Task.checkCancellation()
            return HeartbeatSeries.outcome(beats)
        }
    }

    /// Puls einer älteren Nacht in denselben 5-Minuten-Schritten wie bei neueren.
    private func pulse(of night: SleepSession) async -> NightReading.Outcome<Double?> {
        await outcome {
            let step = Double(NightValues.pulseMinutes) * 60
            let from = Date(timeIntervalSince1970: (night.start.timeIntervalSince1970 / step).rounded(.down) * step - step)
            let samples = try await self.statistics(.heartRate, unit: .perMinute, option: .discreteAverage, interval: DateComponents(minute: NightValues.pulseMinutes),
                                                    anchor: from, from: from, to: night.end.addingTimeInterval(step))
            return .value(NightValues.pulse(samples, in: night))
        }
    }

    private func outcome<Value>(_ work: () async throws -> NightReading.Outcome<Value>) async -> NightReading.Outcome<Value> {
        await NightReading.outcome(of: work) { error in
            if case HealthProblem.locked = error { return .unavailable }
            switch (error as? HKError)?.code {
            case .errorDatabaseInaccessible?, .errorUserCanceled?: return .unavailable
            default: return .failed
            }
        }
    }

    /// Liest eine Messreihe oder den Puls einer Nacht. Hält den Zugang fest, solange gelesen wird.
    private func reader(_ series: [HKHeartbeatSeriesSample]) -> NightMemory.Reader {
        let samples = Dictionary(series.map { ($0.uuid, $0) }, uniquingKeysWith: { first, _ in first })
        return NightMemory.Reader(
            series: { id in
                guard let sample = samples[id] else { return .failed }
                return await self.variability(of: sample)
            },
            pulse: { night in await self.pulse(of: night) },
            announce: { [news] in news.post() })
    }

    /// Ergebnisse der Nächte. Was noch fehlt, wird nachgelesen, siehe `NightMemory`.
    func finishedNights(_ nights: [SleepSession], series: [HKHeartbeatSeriesSample], recent: Date, readsPulse: Bool, round: Int) async -> NightCache {
        await self.nights.values(for: nights, series: series.map(\.stamp), recent: recent, readsPulse: readsPulse, round: round, reader: reader(series))
    }

    /// Für die Seite „So wurde gemessen“: was von den Messreihen dieser Nächte zählte und was nicht. Geht an nichts anderes (`Scripts/pruefe.sh`).
    public func measuredNights(_ nights: [DayKey: SleepSession]) async throws -> [MeasuredNight] {
        guard let from = nights.values.map(\.start).min(), let to = nights.values.map(\.end).max() else { return [] }
        let series = try await heartbeatSeries(from: from, to: to)
        var apple = MeasuredNight.AppleSamples(sdnn: try await milliseconds(HKQuantityType(.heartRateVariabilitySDNN), from: from, to: to))
        // Nur eine weitere Zeile zum Vergleich: Scheitert sie, bleibt die Seite trotzdem da.
        if let type = HealthTypes.appleRMSSD {
            do { apple.rmssd = try await milliseconds(type, from: from, to: to) } catch { apple.hasFailed = true }
        }
        return await self.nights.measured(nights, series: series.map(\.stamp), apple: apple, at: Date())
    }

    private func milliseconds(_ type: HKQuantityType, from: Date, to: Date) async throws -> [Sample] {
        try await orEmpty([]) {
            let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
            let query = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type, predicate: predicate)], sortDescriptors: [SortDescriptor(\.startDate)], limit: nil)
            return try await query.result(for: self.store).map { Sample($0.startDate, $0.quantity.doubleValue(for: .millisecond)) }
        }
    }

    /// Vor dem Laden holen und mitgeben, siehe `NightMemory.round`.
    public var nightRound: Int { nights.round }

    /// Löscht die gemerkten Nachtwerte vom Gerät.
    public func forgetNights() async { await nights.forget() }
}
#endif
