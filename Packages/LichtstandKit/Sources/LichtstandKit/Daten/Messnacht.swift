import Foundation

/// Eine Nacht für die Seite „So wurde gemessen“: welche Messreihen zählten und warum andere nicht. Entsteht erst beim Öffnen der Seite und bleibt
/// auf dem Gerät. Deshalb lässt sie sich nicht speichern oder verschicken (kein `Codable`), und `Scripts/pruefe.sh` nennt die einzigen Dateien,
/// die sie kennen dürfen.
public struct MeasuredNight: Sendable, Equatable, Identifiable {
    public struct Series: Sendable, Equatable, Identifiable {
        public var id: UUID, start: Date
        /// Schlafphase zu Beginn.
        public var stage: SleepStage?
        /// `nil`: noch nicht gelesen oder, mit `hasFailed`, nicht lesbar.
        public var measure: SeriesMeasure?
        public var hasFailed = false
    }
    /// Mitte und Durchschnitt von Einzelwerten. RMSSD und SDNN bekommen je eigene und werden nie zusammengerechnet.
    public struct Figures: Sendable, Equatable {
        public var count: Int, median: Double?, mean: Double?
        init(_ values: [Double]) { count = values.count; median = Maths.quantile(values, 0.5); mean = Maths.mean(values) }
    }
    /// Ein Maß in der ganzen Nacht und nur im Tiefschlaf.
    public struct Comparison: Sendable, Equatable {
        public var night: Figures, deep: Figures
        init(night: [Double], deep: [Double]) { self.night = Figures(night); self.deep = Figures(deep) }
        /// Messungen aus Apple Health, die im Schlaf beginnen, zeitlich sortiert.
        init(_ samples: [Sample], in session: SleepSession) {
            let asleep = samples.within(session.start, session.end, by: \.date).filter { session.isAsleep(at: $0.date) }
            self.init(night: asleep.map(\.value), deep: asleep.filter { session.stage(at: $0.date) == .deep }.map(\.value))
        }
    }
    /// Werte aus Apple Health, nur zum Vergleich. `rmssd` ist `nil`, wo es diese Datenart nicht gibt.
    public struct AppleSamples: Sendable {
        public var sdnn: [Sample], rmssd: [Sample]?
        /// Das Lesen der RMSSD ist gescheitert. Dann sagt eine leere Liste nichts aus.
        public var hasFailed = false
        public var source: AppleSource { hasFailed ? .failed : rmssd.map { $0.isEmpty ? .empty : .found($0.count) } ?? .unknown }
        public init(sdnn: [Sample] = [], rmssd: [Sample]? = nil) { self.sdnn = sdnn; self.rmssd = rmssd }
    }
    /// Was Apple Health über die eigene RMSSD verrät, für den ganzen gelesenen Zeitraum. Ob eine Freigabe fehlt, sagt es nie, das sieht aus wie `empty`.
    public enum AppleSource: Sendable, Equatable { case unknown, failed, empty, found(Int) }
    public var day: DayKey
    /// RMSSD der Nacht, derselbe Wert wie in der Rechnung. Gilt gerade SDNN (`NightBasis`), zeigt die übrige App einen anderen, das sagt die Seite dazu.
    public var value: Double?
    /// Messreihen im Schlaf.
    public var series: [Series]
    /// Messreihen zwischen Einschlafen und Aufwachen, die nicht ganz im Schlaf liegen.
    public var outside: Int
    /// SDNN und RMSSD, wie Apple Health sie liefert.
    public var appleSDNN = Comparison(night: [], deep: []), appleRMSSD: Comparison?
    public var appleSource = AppleSource.unknown
    /// Eine Messreihe ist noch nicht gelesen, vorerst gibt es keinen Wert.
    public var isReading: Bool
    public var id: DayKey { day }

    /// Die Messreihen, aus denen der Wert der Nacht entsteht. Solange noch eine fehlt, steht nicht fest, welche zu weit weg liegt.
    public var used: [Series] {
        let good = series.filter { $0.measure?.value != nil }
        if isReading { return good }
        let range = NightValues.usual(good.compactMap { $0.measure?.value })
        return good.filter { $0.measure?.value.map(range.contains) ?? false }
    }
    public var counted: Int { used.count }
    /// Warum der Wert weniger sicher ist. `range`: üblicher Bereich des RMSSD an diesem Tag, `nil`, solange es keinen gibt.
    public func doubt(in range: ClosedRange<Double>?) -> NightDoubt? {
        NightDoubt(value: value, count: counted, isSpread: !isReading && NightValues.isSpread(used.compactMap { $0.measure?.value }), range: range)
    }
    /// Für sich genommen gut, aber zu weit weg von den anderen dieser Nacht.
    public func isOutlier(_ item: Series) -> Bool { item.measure?.value != nil && !used.contains { $0.id == item.id } }
    /// Unsere RMSSD aus den Messreihen, die zählen. Das Mittel der Nacht ist `value`, sobald alles gelesen ist und mindestens eine zählt.
    public var ownRMSSD: Comparison {
        Comparison(night: used.compactMap { $0.measure?.value }, deep: used.filter { $0.stage == .deep }.compactMap { $0.measure?.value })
    }

    init(day: DayKey, value: Double?, series: [Series], outside: Int, isReading: Bool = false) {
        self.day = day; self.value = value; self.series = series; self.outside = outside; self.isReading = isReading
    }

    init(day: DayKey, night: SleepSession, series stamps: [SeriesStamp], cache: NightCache, apple: AppleSamples = AppleSamples(), at now: Date) {
        let asleep = NightCache.asleep(stamps, in: night), all = stamps.within(night.start, night.end, by: \.start)
        self.init(day: day, value: cache.variability(in: night, series: stamps, at: now),
                  series: asleep.map { Series(id: $0.id, start: $0.start, stage: night.stage(at: $0.start), measure: cache.measure(of: $0.id), hasFailed: cache.hasFailed($0.id)) },
                  outside: all.count - asleep.count, isReading: !cache.isComplete(night, series: stamps, at: now))
        appleSDNN = Comparison(apple.sdnn, in: night)
        appleRMSSD = apple.rmssd.map { Comparison($0, in: night) }
        appleSource = apple.source
    }

    #if DEBUG
    /// Für die Beispieldaten, passend zum gezeigten Wert der Nacht. In jeder dritten Nacht zählt eine gestörte Messreihe nicht. Reihum bleiben
    /// dann zwei weit auseinander, eine einzige, oder eine weitere liegt zu weit weg von den anderen.
    public static func demo(_ day: DayKey, value: Double, from start: Date) -> MeasuredNight {
        func series(_ hours: Double, _ stage: SleepStage, _ measure: SeriesMeasure) -> Series { Series(id: UUID(), start: start.addingTimeInterval(hours * 3600), stage: stage, measure: measure) }
        var all = [
            series(1.4, .deep, SeriesMeasure(beats: 61, counted: 59, rmssd: value * 0.93, sdnn: value * 0.88)),
            series(3.2, .core, SeriesMeasure(beats: 58, gaps: 1, rejected: 2, counted: 49, rmssd: value, sdnn: value * 0.97)),
            series(5.3, .rem, SeriesMeasure(beats: 63, counted: 61, rmssd: value * 1.07, sdnn: value * 1.1)),
        ]
        let isDisturbed = day.number % 3 == 0
        if day.number % 12 == 0 {
            all[0].measure?.rmssd = value * 0.5; all[0].measure?.sdnn = value * 0.48; all[2].measure?.rmssd = value * 1.5; all[2].measure?.sdnn = value * 1.4
            all = [all[0], all[2]]
        } else if day.number % 6 == 0 { all = [all[1]] } else if isDisturbed {
            all.append(series(5.8, .core, SeriesMeasure(beats: 60, gaps: 1, rejected: 5, counted: 47, rmssd: value * 2.4, sdnn: value * 1.9)))
        }
        if isDisturbed { all.append(series(6.1, .core, SeriesMeasure(beats: 57, gaps: 2, rejected: 14, counted: 24, rmssd: value * 1.7, sdnn: value * 1.4, problem: .tooDisturbed))) }
        var night = MeasuredNight(day: day, value: value, series: all, outside: isDisturbed ? 1 : 0)
        night.appleSDNN = Comparison(night: [0.9, 0.95, 1.08].map { $0 * value }, deep: [0.9 * value])
        night.appleSource = .empty
        return night
    }
    #endif
}
