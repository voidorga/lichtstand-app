import Foundation

/// Ein einzelner Herzschlag einer Messreihe der Uhr.
public struct Heartbeat: Sendable, Equatable {
    /// Sekunden seit Beginn der Messreihe.
    public var time: TimeInterval
    /// Davor fehlen Schläge: Der Abstand zum vorigen Schlag ist dann keiner.
    public var precededByGap: Bool
    public init(_ time: TimeInterval, precededByGap: Bool = false) { self.time = time; self.precededByGap = precededByGap }
}

/// Herzfrequenzvariabilität einer Messreihe als RMSSD: Wurzel aus dem Mittel der quadrierten Unterschiede benachbarter Abstände.
/// Schwellen und Mindestzahl sind eigene Festlegungen, begründet in `docs/BERECHNUNG.md`.
public enum HeartbeatSeries {
    /// Mögliche Abstände in Sekunden, 30 bis 200 Schläge pro Minute.
    static let intervals = 0.3...2.0
    /// Größter Unterschied zum vorigen Abstand, gemessen am kürzeren der beiden, damit Sprünge nach oben und unten gleich zählen.
    /// Mehr spricht für einen übersehenen, falsch erkannten oder zusätzlichen Schlag.
    static let largestChange = 0.2
    static let minimumDifferences = 20

    /// In Millisekunden, `nil` bei zu wenigen gültigen Unterschieden. Über eine Lücke hinweg wird nichts verglichen.
    /// Nach einem verworfenen Sprung fällt auch der nächste Unterschied weg, sonst zählte die Rückkehr vom Ausreißer mit. Bleibt der Puls beim neuen
    /// Abstand, zählt es danach weiter.
    public static func rmssd(_ beats: [Heartbeat]) -> Double? {
        var before: Double?, sum = 0.0, count = 0, isAfterJump = false
        for (previous, beat) in zip(beats, beats.dropFirst()) {
            let interval = beat.time - previous.time
            guard !beat.precededByGap else { before = nil; isAfterJump = false; continue }
            guard intervals.contains(interval) else { before = nil; isAfterJump = true; continue }
            if let before {
                let change = interval - before, isJump = abs(change) > largestChange * min(before, interval)
                if !isJump, !isAfterJump { sum += change * change; count += 1 }
                isAfterJump = isJump
            }
            before = interval
        }
        guard count >= minimumDifferences else { return nil }
        return (sum / Double(count)).squareRoot() * 1000
    }

    /// Ohne einen einzigen Schlag ist die Messreihe noch nicht übertragen und wird später noch einmal gelesen.
    public static func outcome(_ beats: [Heartbeat]) -> NightReading.Outcome { beats.isEmpty ? .failed : .value(rmssd(beats)) }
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
    public static func sdnn(_ samples: [Sample], in session: SleepSession) -> Double? {
        let values = samples.within(session.start, session.end, by: \.date).filter { session.isAsleep(at: $0.date) }.map(\.value)
        return Maths.quantile(values, 0.5)
    }

    /// Mittel über die Messreihen der Nacht. Eine ohne Wert zählt nicht.
    public static func rmssd(_ series: [Double?]) -> Double? { Maths.mean(series.compactMap { $0 }) }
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
