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

    private func variability(of sample: HKHeartbeatSeriesSample) async -> NightReading.Outcome {
        await outcome {
            var beats: [Heartbeat] = []
            for try await beat in HKHeartbeatSeriesQueryDescriptor(sample).results(for: self.store) {
                beats.append(Heartbeat(beat.timeIntervalSinceStart, precededByGap: beat.precededByGap))
            }
            return HeartbeatSeries.rmssd(beats)
        }
    }

    /// Puls einer älteren Nacht in denselben 5-Minuten-Schritten wie bei neueren.
    private func pulse(of night: SleepSession) async -> NightReading.Outcome {
        await outcome {
            let step = Double(NightValues.pulseMinutes) * 60
            let from = Date(timeIntervalSince1970: (night.start.timeIntervalSince1970 / step).rounded(.down) * step - step)
            let samples = try await self.statistics(.heartRate, unit: .perMinute, option: .discreteAverage, interval: DateComponents(minute: NightValues.pulseMinutes),
                                                    anchor: from, from: from, to: night.end.addingTimeInterval(step))
            return NightValues.pulse(samples, in: night)
        }
    }

    private func outcome(_ work: () async throws -> Double?) async -> NightReading.Outcome {
        do { return .value(try await work()) }
        catch let error as HKError where error.code == .errorNoData { return .value(nil) }
        catch let error as HKError where error.code == .errorDatabaseInaccessible { return .unavailable }
        catch HealthProblem.locked { return .unavailable }
        catch { return .failed }
    }

    /// Liest eine Messreihe oder den Puls einer Nacht. Hält den Zugang fest, solange gelesen wird.
    fileprivate func reader(_ series: [HKHeartbeatSeriesSample]) -> NightMemory.Reader {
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
    func finishedNights(_ nights: [SleepSession], series: [HKHeartbeatSeriesSample], recent: Date, readsPulse: Bool) async -> NightCache {
        await self.nights.values(for: nights, series: series.map(\.stamp), recent: recent, readsPulse: readsPulse, reader: reader(series))
    }

    /// Löscht die gemerkten Nachtwerte vom Gerät.
    public func forgetNights() async { await nights.forget() }
}

/// Merkt sich je Messreihe die HRV und je älterer Nacht den Puls, damit jedes Laden nur Neues liest.
/// Neuere Nächte liest das erste Laden höchstens `patience` Sekunden lang mit. Der Rest folgt im Hintergrund und meldet sich über `NightNews`.
actor NightMemory {
    struct Reader: Sendable {
        var series: @Sendable (UUID) async -> NightReading.Outcome
        var pulse: @Sendable (SleepSession) async -> NightReading.Outcome
        var announce: @Sendable () -> Void
    }
    private static let patience: TimeInterval = 1.5, chunk = 40
    private static let file = URL.cachesDirectory.appending(path: "nachtwerte.json")

    private var saved: NightCache?
    private var later: Task<Void, Never>?
    /// In diesem Lauf gescheitert: nicht bei jedem Laden erneut versuchen.
    private var failedSeries: Set<UUID> = [], failedNights: Set<Date> = []
    /// Zählt beim Löschen hoch. Was davor begonnen hat, speichert nichts mehr.
    private var round = 0

    func values(for nights: [SleepSession], series: [SeriesStamp], recent: Date, readsPulse: Bool, reader: Reader) async -> NightCache {
        let round = self.round
        var cache = saved ?? NightCache(saved: try? Data(contentsOf: Self.file))
        cache.keep(nights: nights, series: series)
        saved = cache
        // Läuft das Nachlesen schon, meldet es sich, und das Laden danach nimmt den Rest.
        guard later == nil else { return cache }
        var work = unread(cache.work(nights: nights, series: series, recent: recent, readsPulse: readsPulse))
        if !work.now.isEmpty {
            let found = await NightReading.gather(work.now, until: Date().addingTimeInterval(Self.patience), reader.series)
            guard round == self.round else { return NightCache() }
            _ = take(found)
            save()
            let current = saved ?? cache
            work = unread(current.work(nights: nights, series: series, recent: recent, readsPulse: readsPulse))
        }
        if later == nil, !(work.now.isEmpty && work.later.isEmpty && work.pulses.isEmpty) {
            let rest = work
            later = Task(priority: .utility) { await self.finish(rest, reader: reader, round: round) }
        }
        return saved ?? cache
    }

    func forget() {
        round += 1
        later?.cancel(); later = nil
        saved = nil; failedSeries = []; failedNights = []
        try? FileManager.default.removeItem(at: Self.file)
    }

    /// Zuerst die neueren Nächte, sie bilden den Vergleich für heute. Danach die älteren für Verlauf und Einblicke.
    private func finish(_ work: NightCache.Work, reader: Reader, round: Int) async {
        var hasNews = false
        for part in [work.now, work.later] {
            for ids in Self.chunks(part) {
                let found = await NightReading.gather(ids, reader.series)
                guard round == self.round else { return }
                if take(found) { hasNews = true }
                save()
            }
            if hasNews { reader.announce(); hasNews = false }
        }
        for nights in Self.chunks(work.pulses) {
            let found = await NightReading.gather(nights, reader.pulse)
            guard round == self.round else { return }
            for (night, outcome) in found {
                if case .value(let value) = outcome { saved?.setPulse(value, night: night); if value != nil { hasNews = true } } else { failedNights.insert(night.start) }
            }
            save()
        }
        later = nil
        if hasNews { reader.announce() }
    }

    private func take(_ found: [(job: UUID, outcome: NightReading.Outcome)]) -> Bool {
        var hasNews = false
        for (id, outcome) in found {
            if case .value(let value) = outcome { saved?.setVariability(value, series: id); if value != nil { hasNews = true } } else { failedSeries.insert(id) }
        }
        return hasNews
    }

    private func unread(_ work: NightCache.Work) -> NightCache.Work {
        var work = work
        work.now.removeAll { failedSeries.contains($0) }
        work.later.removeAll { failedSeries.contains($0) }
        work.pulses.removeAll { failedNights.contains($0.start) }
        return work
    }

    private func save() {
        guard let saved, let data = try? JSONEncoder().encode(saved) else { return }
        try? data.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static func chunks<Item>(_ items: [Item]) -> [[Item]] {
        stride(from: 0, to: items.count, by: chunk).map { Array(items[$0..<min($0 + chunk, items.count)]) }
    }
}

/// Sagt der Beobachtung Bescheid, dass Nächte nachgelesen sind. Hört noch niemand zu, wartet die Meldung.
final class NightNews: @unchecked Sendable {
    private let lock = NSLock()
    private var listeners: [UUID: @Sendable () -> Void] = [:], isWaiting = false

    func listen(_ listener: @escaping @Sendable () -> Void) -> UUID {
        let id = UUID()
        let waited = lock.withLock {
            listeners[id] = listener
            defer { isWaiting = false }
            return isWaiting
        }
        if waited { listener() }
        return id
    }
    func stop(_ id: UUID) { lock.withLock { listeners[id] = nil } }
    func post() {
        let current = lock.withLock { () -> [@Sendable () -> Void] in
            if listeners.isEmpty { isWaiting = true }
            return Array(listeners.values)
        }
        for listener in current { listener() }
    }
}
#endif
