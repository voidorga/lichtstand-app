import Foundation

/// Kennung und Zeit einer Messreihe mit Einzelherzschlägen, ohne die Schläge selbst.
public struct SeriesStamp: Sendable, Equatable {
    public var id: UUID, start: Date, end: Date
    public init(id: UUID, start: Date, end: Date) { self.id = id; self.start = start; self.end = end }
}

/// Fertige Ergebnisse aus dem Lesen einzelner Nächte. Eine Messreihe ändert sich nie, sie wird deshalb nur einmal gelesen.
/// Der Speicher ist nur eine Abkürzung: Fehlt er oder ist er unlesbar, liest die App neu.
public struct NightCache: Codable, Sendable, Equatable {
    /// `wait`: So lange gilt der Puls nach dem Lesen am `read` ungeprüft.
    private struct Pulse: Codable, Equatable { var value: Double?, read: Date, wait: TimeInterval }
    private static let day: TimeInterval = 86_400, longestWait = 30 * day, hour: TimeInterval = 3600
    /// Erhöhen, wenn sich `HeartbeatSeries.measure` oder `NightValues.pulse` ändert. Alte Ergebnisse gelten dann nicht mehr.
    static let current = 4
    private var version = NightCache.current
    private var series: [String: SeriesMeasure] = [:], pulses: [String: Pulse] = [:]
    /// Wann eine Messreihe zum ersten Mal ohne Ergebnis blieb.
    private var failures: [String: Date] = [:]

    public init() {}
    public init(saved: Data?) {
        guard let saved, let cache = try? JSONDecoder().decode(NightCache.self, from: saved), cache.version == Self.current else { return }
        self = cache
    }

    public mutating func setMeasure(_ measure: SeriesMeasure, series id: UUID) { series[id.uuidString] = measure; failures[id.uuidString] = nil }
    /// Liefert, ob es das erste Mal war.
    public mutating func setFailure(series id: UUID, at now: Date) -> Bool {
        guard failures[id.uuidString] == nil else { return false }
        failures[id.uuidString] = now
        return true
    }
    func measure(of id: UUID) -> SeriesMeasure? { series[id.uuidString] }
    func hasFailed(_ id: UUID) -> Bool { failures[id.uuidString] != nil }
    /// Pulswerte können nachkommen, etwa auf einem neuen iPhone, das den Schlaf schon kennt und den Puls noch nicht. Deshalb wird jeder nach einem
    /// Tag noch einmal gelesen. Bleibt er gleich, verdoppelt sich die Frist bis auf 30 Tage, ein leerer bleibt bei einem Tag.
    /// Liefert, ob sich der Wert geändert hat.
    public mutating func setPulse(_ value: Double?, night: SleepSession, at now: Date) -> Bool {
        let key = Self.key(night), old = pulses[key], isSame = old?.value == value
        let wait = old.map { isSame && value != nil ? min($0.wait * 2, Self.longestWait) : Self.day } ?? Self.day
        pulses[key] = Pulse(value: value, read: now, wait: wait)
        return !isSame
    }

    /// RMSSD einer Nacht. Erst wenn alle ihre Messreihen gelesen sind, sonst spränge der Wert beim Nachlesen.
    public func variability(in night: SleepSession, series stamps: [SeriesStamp], at now: Date) -> Double? {
        guard isComplete(night, series: stamps, at: now) else { return nil }
        return NightValues.rmssd(Self.asleep(stamps, in: night).map { measure(of: $0.id)?.value })
    }
    /// Aus wie vielen Messreihen dieser Wert entstand.
    public func measurements(in night: SleepSession, series stamps: [SeriesStamp], at now: Date) -> Int? {
        counted(in: night, series: stamps, at: now)?.count
    }
    /// Ob sie weit auseinanderliegen (`NightDoubt.spread`).
    public func isSpread(in night: SleepSession, series stamps: [SeriesStamp], at now: Date) -> Bool? {
        counted(in: night, series: stamps, at: now).map(NightValues.isSpread)
    }
    private func counted(in night: SleepSession, series stamps: [SeriesStamp], at now: Date) -> [Double]? {
        guard variability(in: night, series: stamps, at: now) != nil else { return nil }
        let values = Self.asleep(stamps, in: night).compactMap { measure(of: $0.id)?.value }
        return values.filter(NightValues.usual(values).contains)
    }
    func isComplete(_ night: SleepSession, series stamps: [SeriesStamp], at now: Date) -> Bool {
        Self.asleep(stamps, in: night).allSatisfy { isSettled($0, at: now) }
    }
    /// Lässt sich eine Messreihe nicht lesen, sind ihre Schläge vielleicht noch nicht übertragen. Die Nacht wartet darauf eine Stunde, bei einer
    /// Messreihe von vor über einem Tag gar nicht. Gelesen wird sie trotzdem weiter.
    private func isSettled(_ stamp: SeriesStamp, at now: Date) -> Bool {
        if series[stamp.id.uuidString] != nil { return true }
        guard let failed = failures[stamp.id.uuidString] else { return false }
        return now.timeIntervalSince(stamp.end) > Self.day || abs(now.timeIntervalSince(failed)) >= Self.hour
    }
    public func pulse(in night: SleepSession) -> Double? { pulses[Self.key(night)]?.value }

    /// Was noch zu lesen ist. `now`: Nächte ab `recent`, sie bilden den Vergleich für heute. `later`: ältere, jüngste zuerst.
    public struct Work: Sendable, Equatable { public var now: [UUID] = [], later: [UUID] = [], pulses: [SleepSession] = [] }
    /// `stamps` zeitlich sortiert. Der Puls neuerer Nächte kommt aus dem Tagesverlauf und steht deshalb nicht hier.
    /// `readsPulse` ist falsch, solange es gar keinen Puls gibt: Ein fehlender Zugriff darf nicht als „kein Wert“ gemerkt werden.
    public func work(nights: [SleepSession], series stamps: [SeriesStamp], recent: Date, readsPulse: Bool, at now: Date) -> Work {
        /// Auch nach einer zurückgestellten Uhr wird neu gelesen.
        func isDue(_ pulse: Pulse?) -> Bool { pulse.map { now < $0.read || now.timeIntervalSince($0.read) >= $0.wait } ?? true }
        var work = Work()
        for night in nights.sorted(by: { $0.start > $1.start }) {
            let missing = Self.asleep(stamps, in: night).map(\.id).filter { series[$0.uuidString] == nil }
            if night.start >= recent { work.now += missing } else {
                work.later += missing
                if readsPulse, isDue(pulses[Self.key(night)]) { work.pulses.append(night) }
            }
        }
        return work
    }

    /// Vergisst, was es in Apple Health nicht mehr gibt oder nicht mehr gelesen werden darf.
    public mutating func keep(nights: [SleepSession], series stamps: [SeriesStamp]) {
        let ids = Set(stamps.map(\.id.uuidString)), keys = Set(nights.map(Self.key))
        series = series.filter { ids.contains($0.key) }
        failures = failures.filter { ids.contains($0.key) }
        pulses = pulses.filter { keys.contains($0.key) }
    }

    /// Nur Messreihen, die ganz im Schlaf liegen.
    static func asleep(_ stamps: [SeriesStamp], in night: SleepSession) -> [SeriesStamp] {
        stamps.within(night.start, night.end, by: \.start).filter { night.isAsleep(from: $0.start, to: $0.end) }
    }

    /// Ändern sich die Schlafzeiten, gilt der alte Wert nicht mehr.
    static func key(_ night: SleepSession) -> String {
        "\(Int(night.start.timeIntervalSince1970))-\(Int(night.end.timeIntervalSince1970))-\(Int((night.asleepMinutes * 60).rounded()))"
    }
}

/// Liest viele kleine Dinge mit wenigen Abfragen gleichzeitig, damit Apple Health und die Anzeige nicht warten müssen.
public enum NightReading {
    public enum Outcome<Value: Sendable & Equatable>: Sendable, Equatable {
        case value(Value), failed
        /// Gerade geht nichts, z. B. weil das Gerät gesperrt ist oder das Laden abgebrochen wurde. Der Rest wartet auf das nächste Laden.
        case unavailable
    }

    /// Führt eine Abfrage aus. Nach einem Abbruch zählt nichts davon: Der Strom endet dann manchmal still, das Ergebnis wäre nur ein Teil,
    /// und der Fehler kann jede Gestalt haben.
    public static func outcome<Value>(of work: () async throws -> Outcome<Value>, onError: (any Error) -> Outcome<Value>) async -> Outcome<Value> {
        do {
            let found = try await work()
            return Task.isCancelled ? .unavailable : found
        } catch { return Task.isCancelled || error is CancellationError ? .unavailable : onError(error) }
    }
    public static let limit = 8

    /// Startet nach `deadline` und nach einem Abbruch nichts mehr. Was nicht im Ergebnis steht, ist noch offen.
    public static func gather<Job: Sendable, Value>(_ jobs: [Job], until deadline: Date = .distantFuture,
                                             _ read: @escaping @Sendable (Job) async -> Outcome<Value>) async -> [(job: Job, outcome: Outcome<Value>)] {
        await withTaskGroup(of: (Job, Outcome<Value>).self) { group in
            var found: [(job: Job, outcome: Outcome<Value>)] = [], next = 0, running = 0, isStopped = false
            while true {
                while running < limit, next < jobs.count, !isStopped, !Task.isCancelled, Date() < deadline {
                    let job = jobs[next]
                    next += 1; running += 1
                    group.addTask { (job, await read(job)) }
                }
                guard let (job, outcome) = await group.next() else { return found }
                running -= 1
                if outcome == .unavailable { isStopped = true } else { found.append((job, outcome)) }
            }
        }
    }
}
