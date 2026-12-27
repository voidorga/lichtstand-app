import Foundation

/// Kennung und Zeit einer Messreihe mit Einzelherzschlägen, ohne die Schläge selbst.
public struct SeriesStamp: Sendable, Equatable {
    public var id: UUID, start: Date, end: Date
    public init(id: UUID, start: Date, end: Date) { self.id = id; self.start = start; self.end = end }
}

/// Fertige Ergebnisse aus dem Lesen einzelner Nächte. Eine Messreihe ändert sich nie, sie wird deshalb nur einmal gelesen.
/// Der Speicher ist nur eine Abkürzung: Fehlt er oder ist er unlesbar, liest die App neu.
public struct NightCache: Codable, Sendable, Equatable {
    private struct Entry: Codable, Equatable { var value: Double? }
    /// Erhöhen, wenn sich `HeartbeatSeries.rmssd` oder `NightValues.pulse` ändert. Alte Ergebnisse gelten dann nicht mehr.
    static let current = 1
    private var version = NightCache.current
    private var series: [String: Entry] = [:], pulses: [String: Entry] = [:]

    public init() {}
    public init(saved: Data?) {
        guard let saved, let cache = try? JSONDecoder().decode(NightCache.self, from: saved), cache.version == Self.current else { return }
        self = cache
    }

    public mutating func setVariability(_ value: Double?, series id: UUID) { series[id.uuidString] = Entry(value: value) }
    public mutating func setPulse(_ value: Double?, night: SleepSession) { pulses[Self.key(night)] = Entry(value: value) }

    /// RMSSD einer Nacht aus den Messreihen, die schon gelesen sind.
    public func variability(in night: SleepSession, series stamps: [SeriesStamp]) -> Double? {
        NightValues.rmssd(Self.asleep(stamps, in: night).map { series[$0.id.uuidString]?.value })
    }
    public func pulse(in night: SleepSession) -> Double? { pulses[Self.key(night)]?.value }

    /// Was noch zu lesen ist. `now`: Nächte ab `recent`, sie bilden den Vergleich für heute. `later`: ältere, jüngste zuerst.
    public struct Work: Sendable, Equatable { public var now: [UUID] = [], later: [UUID] = [], pulses: [SleepSession] = [] }
    /// `stamps` zeitlich sortiert. Der Puls neuerer Nächte kommt aus dem Tagesverlauf und steht deshalb nicht hier.
    /// `readsPulse` ist falsch, solange es gar keinen Puls gibt: Ein fehlender Zugriff darf nicht als „kein Wert“ gemerkt werden.
    public func work(nights: [SleepSession], series stamps: [SeriesStamp], recent: Date, readsPulse: Bool) -> Work {
        var work = Work()
        for night in nights.sorted(by: { $0.start > $1.start }) {
            let missing = Self.asleep(stamps, in: night).map(\.id).filter { series[$0.uuidString] == nil }
            if night.start >= recent { work.now += missing } else {
                work.later += missing
                if readsPulse, pulses[Self.key(night)] == nil { work.pulses.append(night) }
            }
        }
        return work
    }

    /// Vergisst, was es in Apple Health nicht mehr gibt oder nicht mehr gelesen werden darf.
    public mutating func keep(nights: [SleepSession], series stamps: [SeriesStamp]) {
        let ids = Set(stamps.map(\.id.uuidString)), keys = Set(nights.map(Self.key))
        series = series.filter { ids.contains($0.key) }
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
    public enum Outcome: Sendable, Equatable {
        case value(Double?), failed
        /// Gerade geht nichts, z. B. weil das Gerät gesperrt ist. Der Rest wartet auf das nächste Laden.
        case unavailable
    }
    public static let limit = 8

    /// Startet nach `deadline` und nach einem Abbruch nichts mehr. Was nicht im Ergebnis steht, ist noch offen.
    public static func gather<Job: Sendable>(_ jobs: [Job], until deadline: Date = .distantFuture,
                                             _ read: @escaping @Sendable (Job) async -> Outcome) async -> [(job: Job, outcome: Outcome)] {
        await withTaskGroup(of: (Job, Outcome).self) { group in
            var found: [(job: Job, outcome: Outcome)] = [], next = 0, running = 0, isStopped = false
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
