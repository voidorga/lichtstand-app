import Foundation

/// Merkt sich je Messreihe die HRV mit ihren Kennzahlen und je älterer Nacht den Puls, damit jedes Laden nur Neues liest. Gelesen wird über `Reader`, HealthKit
/// kennt diese Datei nicht. Neuere Nächte liest das Laden mit, startet aber nach `patience` Sekunden nichts Neues mehr. Was dann noch
/// läuft, darf zu Ende gehen. Der Rest folgt im Hintergrund und meldet sich über `Reader.announce`.
public actor NightMemory {
    public struct Reader: Sendable {
        var series: @Sendable (UUID) async -> NightReading.Outcome<SeriesMeasure>
        var pulse: @Sendable (SleepSession) async -> NightReading.Outcome<Double?>
        var announce: @Sendable () -> Void
        public init(series: @escaping @Sendable (UUID) async -> NightReading.Outcome<SeriesMeasure>, pulse: @escaping @Sendable (SleepSession) async -> NightReading.Outcome<Double?>,
                    announce: @escaping @Sendable () -> Void) {
            self.series = series; self.pulse = pulse; self.announce = announce
        }
    }
    private static let chunk = 40

    private let file: URL, patience: TimeInterval
    private nonisolated let rounds = Rounds()
    private var saved: NightCache?
    private var later: Task<Void, Never>?
    private var setbacks = NightSetbacks()

    public init(file: URL, patience: TimeInterval = 1.5) { self.file = file; self.patience = patience }

    /// Zählt beim Löschen hoch. Wer liest, holt sie vorher: Was davor begonnen hat, speichert danach nichts mehr.
    public nonisolated var round: Int { rounds.current }

    /// Ergebnisse der Nächte, `series` zeitlich sortiert. Was noch fehlt, wird nachgelesen.
    public func values(for nights: [SleepSession], series: [SeriesStamp], recent: Date, readsPulse: Bool, round: Int, reader: Reader) async -> NightCache {
        guard round == self.round else { return NightCache() }
        var cache = saved ?? NightCache(saved: try? Data(contentsOf: file))
        cache.keep(nights: nights, series: series)
        saved = cache
        func open(_ cache: NightCache) -> NightCache.Work {
            let now = Date()
            return setbacks.without(cache.work(nights: nights, series: series, recent: recent, readsPulse: readsPulse, at: now), at: now)
        }
        // Läuft das Nachlesen schon, meldet es sich, und das Laden danach nimmt den Rest.
        guard later == nil else { return cache }
        var work = open(cache)
        if !work.now.isEmpty {
            let found = await NightReading.gather(work.now, until: Date().addingTimeInterval(patience), reader.series)
            guard round == self.round else { return NightCache() }
            _ = take(found)
            save()
            work = open(saved ?? cache)
        }
        if later == nil, work != NightCache.Work() {
            let rest = work
            later = Task(priority: .utility) { await self.finish(rest, reader: reader, round: round) }
        }
        return saved ?? cache
    }

    public func forget() {
        rounds.advance()
        later?.cancel(); later = nil
        saved = nil; setbacks = NightSetbacks()
        try? FileManager.default.removeItem(at: file)
    }

    /// Wartet auf das Nachlesen, für Tests.
    func settled() async { await later?.value }

    /// Zuerst die neueren Nächte, sie bilden den Vergleich für heute. Danach die älteren für Verlauf und Einblicke.
    /// Geht gerade nichts, etwa auf dem gesperrten Gerät, endet es hier, und das nächste Laden macht weiter.
    private func finish(_ work: NightCache.Work, reader: Reader, round: Int) async {
        var hasNews = false, isStopped = false
        for part in [work.now, work.later] {
            for ids in Self.chunks(part) where !isStopped {
                let found = await NightReading.gather(ids, reader.series)
                guard round == self.round else { return }
                if take(found) { hasNews = true }
                isStopped = found.count < ids.count
                save()
            }
            if hasNews { reader.announce(); hasNews = false }
        }
        for nights in Self.chunks(work.pulses) where !isStopped {
            let found = await NightReading.gather(nights, reader.pulse)
            guard round == self.round else { return }
            for (night, outcome) in found {
                switch outcome {
                case .value(let value): if saved?.setPulse(value, night: night, at: Date()) == true { hasNews = true }
                case .failed, .unavailable: setbacks.add(night, at: Date())
                }
            }
            isStopped = found.count < nights.count
            save()
        }
        later = nil
        if hasNews { reader.announce() }
    }

    /// Was unter „So wurde gemessen“ steht, jüngste Nacht zuerst. Liest nichts nach.
    public func measured(_ nights: [DayKey: SleepSession], series: [SeriesStamp], apple: MeasuredNight.AppleSamples, at now: Date) -> [MeasuredNight] {
        let cache = saved ?? NightCache(saved: try? Data(contentsOf: file))
        return nights.sorted { $0.key > $1.key }.map { MeasuredNight(day: $0.key, night: $0.value, series: series, cache: cache, apple: apple, at: now) }
    }

    /// Ob sich an einer Nacht etwas geändert haben kann. Auch eine Messreihe ohne Wert gibt ihre Nacht frei.
    private func take(_ found: [(job: UUID, outcome: NightReading.Outcome<SeriesMeasure>)]) -> Bool {
        var hasNews = false
        for (id, outcome) in found {
            switch outcome {
            case .value(let measure): saved?.setMeasure(measure, series: id); hasNews = true
            case .failed, .unavailable:
                setbacks.add(id, at: Date())
                if saved?.setFailure(series: id, at: Date()) == true { hasNews = true }
            }
        }
        return hasNews
    }

    private func save() {
        guard let saved, let data = try? JSONEncoder().encode(saved) else { return }
        #if os(Linux)
        try? data.write(to: file, options: .atomic)
        #else
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #endif
    }

    private static func chunks<Item>(_ items: [Item]) -> [[Item]] {
        stride(from: 0, to: items.count, by: chunk).map { Array(items[$0..<min($0 + chunk, items.count)]) }
    }

    /// Ohne Warten lesbar, damit kein Löschen zwischen Holen und Laden passt.
    private final class Rounds: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var current: Int { lock.withLock { value } }
        func advance() { lock.withLock { value += 1 } }
    }
}

/// Was sich nicht lesen ließ, etwa eine Messreihe, deren Schläge noch nicht übertragen sind. Es wartet, statt jede Minute neu zu scheitern.
struct NightSetbacks {
    static let pause: TimeInterval = 600
    private var series: [UUID: Date] = [:], nights: [String: Date] = [:]

    mutating func add(_ id: UUID, at now: Date) { series[id] = now }
    mutating func add(_ night: SleepSession, at now: Date) { nights[NightCache.key(night)] = now }

    func without(_ work: NightCache.Work, at now: Date) -> NightCache.Work {
        func waits(_ since: Date?) -> Bool { since.map { now.timeIntervalSince($0) < Self.pause } ?? false }
        var work = work
        work.now.removeAll { waits(series[$0]) }
        work.later.removeAll { waits(series[$0]) }
        work.pulses.removeAll { waits(nights[NightCache.key($0)]) }
        return work
    }
}

/// Sagt der Beobachtung Bescheid, dass Nächte nachgelesen sind. Hört noch niemand zu, wartet die Meldung.
public final class NightNews: @unchecked Sendable {
    private let lock = NSLock()
    private var listeners: [UUID: @Sendable () -> Void] = [:], isWaiting = false
    public init() {}

    public func listen(_ listener: @escaping @Sendable () -> Void) -> UUID {
        let id = UUID()
        let waited: Bool = lock.withLock {
            listeners[id] = listener
            defer { isWaiting = false }
            return isWaiting
        }
        if waited { listener() }
        return id
    }
    public func stop(_ id: UUID) { lock.withLock { listeners[id] = nil } }
    public func post() {
        let current: [@Sendable () -> Void] = lock.withLock {
            if listeners.isEmpty { isWaiting = true }
            return Array(listeners.values)
        }
        for listener in current { listener() }
    }
}
