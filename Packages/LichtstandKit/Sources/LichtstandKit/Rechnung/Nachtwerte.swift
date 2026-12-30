import Foundation

/// Ein einzelner Herzschlag einer Messreihe der Uhr.
public struct Heartbeat: Sendable, Equatable {
    /// Sekunden seit Beginn der Messreihe.
    public var time: TimeInterval
    /// Davor fehlen Schläge: Der Abstand zum vorigen Schlag ist dann keiner.
    public var precededByGap: Bool
    public init(_ time: TimeInterval, precededByGap: Bool = false) { self.time = time; self.precededByGap = precededByGap }
}

/// Ergebnis einer Messreihe mit den Zahlen dahinter. Bleibt auf dem Gerät und erscheint nur unter „So wurde gemessen“ (`Scripts/pruefe.sh`).
public struct SeriesMeasure: Codable, Sendable, Equatable {
    public enum Problem: String, Codable, Sendable {
        case tooFew
        /// So viel aussortiert, dass auch der Rest nicht verlässlich ist. Sehr unregelmäßige Schläge können auch echt sein.
        case tooDisturbed
        /// Die Abstände springen hin und her: So sehen viele falsch erkannte Schläge aus, nicht tiefes Atmen.
        case erratic
    }
    /// `gaps`: Lücken, die die Uhr meldet. `rejected`: gestörte und unmögliche Abstände. `counted`: Unterschiede, aus denen `rmssd` entsteht.
    public var beats: Int, gaps: Int, rejected: Int, counted: Int
    /// In Millisekunden, auch wenn die Messreihe nicht zählt. `nil` unter 20 Unterschieden.
    public var rmssd: Double?
    /// Standardabweichung derselben gültigen Abstände. Nur zum Vergleich unter „So wurde gemessen“, geht in keine Rechnung ein.
    public var sdnn: Double?
    public var problem: Problem?
    public init(beats: Int, gaps: Int = 0, rejected: Int = 0, counted: Int, rmssd: Double?, sdnn: Double? = nil, problem: Problem? = nil) {
        self.beats = beats; self.gaps = gaps; self.rejected = rejected; self.counted = counted; self.rmssd = rmssd; self.sdnn = sdnn; self.problem = problem
    }
    /// Was in die Nacht eingeht.
    public var value: Double? { problem == nil ? rmssd : nil }
}

/// Herzfrequenzvariabilität einer Messreihe als RMSSD: Wurzel aus dem Mittel der quadrierten Unterschiede benachbarter Abstände.
/// Grenzen und Mindestzahl sind eigene Festlegungen, begründet in `docs/BERECHNUNG.md`.
public enum HeartbeatSeries {
    /// Mögliche Abstände in Sekunden, 30 bis 200 Schläge pro Minute.
    static let intervals = 0.3...2.0
    /// Ein Abstand ist gestört, wenn er vom örtlichen Median (je 5 Abstände davor und danach) weiter abweicht als das 3,5-Fache der mittleren
    /// Abweichung dieser Messreihe (Median, plus 10 ms für sehr gleichmäßige) oder als 45 %. Der Maßstab wächst mit der HRV: Bei ruhiger fällt
    /// schon ein leicht verschobener Schlag auf, und eine echte hohe HRV bleibt erhalten. Eine feste Grenze in Millisekunden schnitt sie ab.
    static let neighbours = 5, spreadFactor = 3.5, spreadFloor = 0.01, largestShare = 0.45
    static let minimumDifferences = 20
    /// Größter Anteil gestörter Abstände, bei dem die Messreihe noch zählt.
    static let largestRejected = 0.15
    /// Ab hier gilt der Rest als sprunghaft, wenn beides zutrifft: Die größten Unterschiede (90 %) sind mehr als 3,5-mal so groß wie die kleineren
    /// (35 %, plus 4 ms), und aufeinanderfolgende sind gegenläufig (Autokorrelation unter −0,3). Beides hängt nicht an der Höhe der HRV.
    /// Einzeln reicht es nicht: Ungleich tiefe Atemzüge sind ungleich, schnelles Atmen bei langsamem Puls ist gegenläufig.
    static let unevenness = 3.5, unevennessFloor = 0.004, opposition = -0.3
    /// Sind sehr viele Schläge falsch, fehlen die kleinen Unterschiede zum Vergleich. Dann gilt der Rest als sprunghaft, wenn mehr als 10 % der gültigen Abstände
    /// um über 20 % des mittleren Abstands vom örtlichen Median abweichen und aufeinanderfolgende Abstände gegenläufig sind (Autokorrelation unter −0,2).
    static let farShare = 0.2, largestFar = 0.1, intervalOpposition = -0.2

    private struct Step {
        /// `nil` nach einer Lücke und bei einem unmöglichen Abstand.
        var interval: Double?, isGap: Bool, isRejected: Bool
    }

    /// Über eine Lücke und über einen gestörten Abstand hinweg wird nichts verglichen. Bleibt der Puls beim neuen Abstand, zählt es danach weiter.
    public static func measure(_ beats: [Heartbeat]) -> SeriesMeasure {
        var steps: [Step] = zip(beats, beats.dropFirst()).map { previous, beat in
            let interval = beat.time - previous.time, isPossible = intervals.contains(interval)
            return Step(interval: !beat.precededByGap && isPossible ? interval : nil, isGap: beat.precededByGap, isRejected: !beat.precededByGap && !isPossible)
        }
        let medians = steps.indices.map { localMedian(steps, at: $0) }
        let distances = zip(steps, medians).map { step, median -> Double? in
            guard let interval = step.interval, let median else { return nil }
            return abs(interval - median)
        }
        let limit = spreadFactor * (Maths.quantile(distances.compactMap { $0 }, 0.5) ?? 0) + spreadFloor
        for index in steps.indices {
            if let distance = distances[index], let median = medians[index], distance > min(limit, largestShare * median) { steps[index].isRejected = true }
        }
        var products = 0.0, last: Int?      // `last`: Stelle des zuletzt gezählten Unterschieds
        var counted: [Double] = [], used: Set<Int> = []      // `used`: Abstände, aus denen ein gezählter Unterschied entstand
        for index in steps.indices.dropFirst() where !steps[index].isRejected && !steps[index - 1].isRejected {
            guard let now = steps[index].interval, let before = steps[index - 1].interval else { continue }
            if last == index - 1, let previous = counted.last { products += previous * (now - before) }
            last = index
            counted.append(now - before); used.formUnion([index - 1, index])
        }
        let gaps = steps.filter(\.isGap).count, rejected = steps.filter(\.isRejected).count, possible = steps.count - gaps
        var problem: SeriesMeasure.Problem?
        if possible >= minimumDifferences, Double(rejected) > largestRejected * Double(possible) {
            problem = .tooDisturbed
        } else if counted.count < minimumDifferences { problem = .tooFew } else if isErratic(counted, products: products) || isScattered(steps, distances: distances) { problem = .erratic }
        var measure = SeriesMeasure(beats: beats.count, gaps: gaps, rejected: rejected, counted: counted.count, rmssd: nil, problem: problem)
        if counted.count >= minimumDifferences {
            measure.rmssd = rootMeanSquare(counted) * 1000
            measure.sdnn = Maths.deviation(used.sorted().compactMap { steps[$0].interval }) * 1000
        }
        return measure
    }

    /// `products`: Summe der Produkte direkt aufeinanderfolgender Unterschiede.
    private static func isErratic(_ changes: [Double], products: Double) -> Bool {
        let sizes = changes.map(abs), squares = changes.reduce(0.0) { $0 + $1 * $1 }
        guard squares > 0, let small = Maths.quantile(sizes, 0.35), let large = Maths.quantile(sizes, 0.9) else { return false }
        return large > unevenness * (small + unevennessFloor) && products < opposition * squares
    }

    /// Nur die gültigen Abstände. Eine Extrasystole ist kurz und danach lang: Ist sie schon aussortiert, soll sie die Messreihe nicht noch einmal belasten.
    private static func isScattered(_ steps: [Step], distances: [Double?]) -> Bool {
        let valid = steps.map { $0.isRejected ? nil : $0.interval }, known = valid.compactMap { $0 }
        guard let middle = Maths.quantile(known, 0.5), let mean = Maths.mean(known) else { return false }
        let far = zip(valid, distances).filter { interval, distance in interval != nil && (distance ?? 0) > farShare * middle }.count
        guard Double(far) > largestFar * Double(known.count) else { return false }
        let squares = known.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) }
        let products = zip(valid, valid.dropFirst()).reduce(0.0) { sum, pair in
            guard let before = pair.0, let now = pair.1 else { return sum }
            return sum + (before - mean) * (now - mean)
        }
        return products < intervalOpposition * squares
    }

    /// Mitte der Abstände ringsum, ohne den an dieser Stelle. `nil` unter drei Nachbarn, dann lässt sich nichts beurteilen.
    private static func localMedian(_ steps: [Step], at index: Int) -> Double? {
        let around = max(0, index - neighbours)...min(steps.count - 1, index + neighbours)
        let values = around.compactMap { $0 == index ? nil : steps[$0].interval }
        return values.count < 3 ? nil : Maths.quantile(values, 0.5)
    }

    private static func rootMeanSquare(_ values: [Double]) -> Double {
        let sum = values.reduce(0.0) { $0 + $1 * $1 }
        return (sum / Double(values.count)).squareRoot()
    }

    /// Ohne einen einzigen Schlag ist die Messreihe noch nicht übertragen und wird später noch einmal gelesen.
    public static func outcome(_ beats: [Heartbeat]) -> NightReading.Outcome<SeriesMeasure> { beats.isEmpty ? .failed : .value(measure(beats)) }
}

/// Herzwerte einer Nacht. Es zählt nur, was in einem Abschnitt mit Schlaf gemessen wurde, nicht wach, nicht „im Bett“ und nicht in Lücken.
/// Das Lesen aus Apple Health und der Ersatzweg in `Night` rechnen beide hier.
public enum NightValues {
    /// Schrittweite des Pulsverlaufs in Minuten, für jede Nacht dieselbe.
    public static let pulseMinutes = 5

    /// Durchschnittspuls. `samples` sind Mittel je 5 Minuten, zeitlich sortiert, das Datum ist der Beginn. Es zählt die Mitte des Schritts.
    /// Unter einem Drittel der Schlafzeit mit Messung gibt es keinen Wert.
    public static func pulse(_ samples: [Sample], in session: SleepSession) -> Double? {
        let half = Double(pulseMinutes) * 30
        let values = samples.within(session.start.addingTimeInterval(-half), session.end.addingTimeInterval(-half), by: \.date)
            .filter { session.isAsleep(at: $0.date.addingTimeInterval(half)) }.map(\.value)
        let measured = Double(values.count * pulseMinutes)
        return measured * 3 >= session.asleepMinutes ? Maths.mean(values) : nil
    }

    /// Median der einzelnen SDNN-Messungen von Apple Health.
    public static func sdnn(_ samples: [Sample], in session: SleepSession) -> Double? { Maths.quantile(asleep(samples, in: session), 0.5) }
    static func asleep(_ samples: [Sample], in session: SleepSession) -> [Double] {
        samples.within(session.start, session.end, by: \.date).filter { session.isAsleep(at: $0.date) }.map(\.value)
    }

    /// Mittel der Messreihen, die zählen. Eine reicht: Die Uhr misst in manchen Nächten nur ein- bis dreimal.
    public static func rmssd(_ series: [Double?]) -> Double? {
        let values = series.compactMap { $0 }, range = usual(values)
        return Maths.mean(values.filter(range.contains))
    }

    /// Ab drei guten Messreihen zählt nur, was höchstens das Doppelte und mindestens die Hälfte ihres Medians ist, sonst zöge eine unerkannte
    /// Störung das Mittel weit nach oben. Bei einer oder zwei lässt sich nicht sagen, welche die falsche ist. Eine liegt immer im Bereich.
    static func usual(_ values: [Double]) -> ClosedRange<Double> {
        guard values.count >= 3, let middle = Maths.quantile(values, 0.5) else { return 0...Double.infinity }
        return middle / farthest...middle * farthest
    }
    private static let farthest = 2.0

    /// Bleiben zwei Messreihen und ist eine mehr als das 2,5-Fache der anderen, trifft ihr Mittel die Nacht seltener. Bei weniger Abstand
    /// ist der Unterschied in echten Nächten meist echt und sagt nichts über den Wert (`docs/BERECHNUNG.md`).
    static func isSpread(_ counted: [Double]) -> Bool {
        guard counted.count == 2, let low = counted.min(), let high = counted.max() else { return false }
        return high > doubtfulSpread * low
    }
    private static let doubtfulSpread = 2.5
}

/// Warum der HRV-Wert einer Nacht weniger sicher ist. Eine einzelne Messung allein ist kein Grund: Bei manchen Uhren ist das eine normale Nacht.
public enum NightDoubt: Sendable, Equatable {
    /// Die zwei Messungen liegen weit auseinander.
    case spread
    /// Nur eine Messung, und sie liegt außerhalb des üblichen Bereichs.
    case single

    init?(value: Double?, count: Int?, isSpread: Bool, range: ClosedRange<Double>?) {
        guard let value, let count else { return nil }
        if isSpread { self = .spread } else if count == 1, let range, !range.contains(value) { self = .single } else { return nil }
    }
}

extension Array {
    /// Ausschnitt einer zeitlich sortierten Liste, beide Grenzen gehören dazu. Binär gesucht: Ein Jahr mit Werten alle 5 Minuten würde
    /// sonst je Nacht ganz durchlaufen.
    func within(_ from: Date, _ to: Date, by date: (Element) -> Date) -> ArraySlice<Element> {
        func first(_ isReached: (Date) -> Bool) -> Int {
            var low = 0, high = count
            while low < high { let middle = (low + high) / 2; if isReached(date(self[middle])) { high = middle } else { low = middle + 1 } }
            return low
        }
        let start = first { $0 >= from }, end = first { $0 > to }
        return self[start..<Swift.max(start, end)]
    }
}

public extension SleepSession {
    func stage(at date: Date) -> SleepStage? { segments.first { date >= $0.start && date < $0.end }?.stage }
    func isAsleep(at date: Date) -> Bool { segments.contains { $0.stage.isAsleep && date >= $0.start && date < $0.end } }

    /// Ganz im Schlaf, bis auf eine Sekunde Unschärfe an den Übergängen.
    func isAsleep(from: Date, to: Date) -> Bool {
        guard isAsleep(at: from) else { return false }
        let shared = segments.filter(\.stage.isAsleep).reduce(0.0) { $0 + max(0, min($1.end, to).timeIntervalSince(max($1.start, from))) }
        return shared >= to.timeIntervalSince(from) - 1
    }
}

/// Ab wann ein Unterschied der HRV zählt: als Anteil am eigenen Wert, damit es für RMSSD und SDNN und für hohe wie niedrige Werte passt.
/// Eigene Festlegung. Der kleinste Schritt ist 1 ms, genauer zeigt die App die HRV nicht.
public enum VariabilityStep {
    static let share = 0.05, smallest = 1.0
    public static func noticeable(usual: Double) -> Double { max(smallest, share * usual) }
}

/// Welche Größen hinter „HRV“ und „Ruhepuls“ stehen. RMSSD und SDNN sind verschiedene Maße, ebenso der Puls im Schlaf und der Ruhepuls von
/// Apple Health. Deshalb fällt die Wahl einmal für alle Tage, und kein Vergleich, Verlauf oder Bereich mischt sie.
public struct NightBasis: Codable, Sendable, Equatable {
    public enum Variability: String, Codable, Sendable { case rmssd, sdnn }
    /// `sleep`: Durchschnittspuls im Schlaf. `appleHealth`: der Ruhepuls, den Apple Health berechnet.
    public enum Pulse: String, Codable, Sendable { case sleep, appleHealth }
    public var variability = Variability.rmssd, pulse = Pulse.sleep
    public init(variability: Variability = .rmssd, pulse: Pulse = .sleep) { self.variability = variability; self.pulse = pulse }

    /// Tage im Fenster, Anteil zum Wechseln auf die genauere Größe und Anteil, unter dem es zurückgeht. Älter als `memory` Tage zählt nicht.
    static let window = 30, enter = 0.6, leave = 0.4, memory = 730

    public init(records: [DayKey: DayRecord], today: DayKey) {
        let known = records.values.filter { $0.day <= today && $0.day.number > today.number - Self.memory }
        let isRMSSD = Self.prefers({ $0.overnightRMSSD != nil }, over: { $0.overnightHRV != nil }, known, today)
        let isSleep = Self.prefers({ $0.overnightHeartRate != nil }, over: { $0.restingHeartRate != nil }, known, today)
        self.init(variability: isRMSSD ? .rmssd : .sdnn, pulse: isSleep ? .sleep : .appleHealth)
    }

    /// Geht die Tage der Reihe nach durch. Der erste Tag mit Werten entscheidet zuerst. Danach wechselt die Wahl nur, wenn die genauere Größe
    /// in den 30 Tagen davor an mindestens 60 % der Tage mit Werten vorliegt, und zurück erst unter 40 %. So springt sie bei seltenem oder
    /// regelmäßig unterbrochenem Tragen nicht hin und her, und dieselben Daten ergeben ohne gemerkten Zustand immer dieselbe Wahl.
    /// Sind 30 Tage da, zählt der erste Tag nicht mehr: Er rückt mit dem Ladefenster täglich weiter und entschiede sonst jeden Tag anders.
    private static func prefers(_ has: (DayRecord) -> Bool, over hasSubstitute: (DayRecord) -> Bool, _ records: [DayRecord], _ today: DayKey) -> Bool {
        // Je Tag 1 für die genauere Größe, 0 nur für den Ersatz.
        var kinds: [Int: Int] = [:]
        for record in records { if has(record) { kinds[record.day.number] = 1 } else if hasSubstitute(record) { kinds[record.day.number] = 0 } }
        guard let first = kinds.keys.min() else { return true }
        var isOwn = kinds[first] == 1, own = 0, all = 0
        for day in first...today.number {
            if let kind = kinds[day] { own += kind; all += 1 }
            if let kind = kinds[day - window] { own -= kind; all -= 1 }
            guard all > 0 else { continue }
            let share = Double(own) / Double(all)
            if day == first + window - 1 { isOwn = share >= enter }
            if share >= enter { isOwn = true } else if share < leave { isOwn = false }
        }
        return isOwn
    }

    /// HRV der Nacht in der gewählten Größe.
    func variability(of record: DayRecord) -> Double? { variability == .rmssd ? record.overnightRMSSD : record.overnightHRV }
    /// Ruhepuls in der gewählten Größe.
    func pulse(of record: DayRecord) -> Double? { pulse == .sleep ? record.overnightHeartRate : record.restingHeartRate }
}
