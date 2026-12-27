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

    /// In Millisekunden, `nil` bei zu wenigen gültigen Unterschieden. Über eine Lücke oder einen verworfenen Abstand hinweg wird nichts verglichen.
    public static func rmssd(_ beats: [Heartbeat]) -> Double? {
        var before: Double?, sum = 0.0, count = 0
        for (previous, beat) in zip(beats, beats.dropFirst()) {
            let interval = beat.time - previous.time
            guard !beat.precededByGap, intervals.contains(interval) else { before = nil; continue }
            if let before {
                let change = interval - before
                if abs(change) <= largestChange * min(before, interval) { sum += change * change; count += 1 }
            }
            before = interval
        }
        guard count >= minimumDifferences else { return nil }
        return (sum / Double(count)).squareRoot() * 1000
    }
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

/// Welche Größen hinter „HRV“ und „Ruhepuls“ stehen. RMSSD und SDNN sind verschiedene Maße, ebenso der Puls im Schlaf und der Ruhepuls von
/// Apple Health. Deshalb fällt die Wahl einmal für alle Tage, und kein Vergleich, Verlauf oder Bereich mischt sie.
public struct NightBasis: Codable, Sendable, Equatable {
    public enum Variability: String, Codable, Sendable { case rmssd, sdnn }
    /// `sleep`: Durchschnittspuls im Schlaf. `appleHealth`: der Ruhepuls, den Apple Health berechnet.
    public enum Pulse: String, Codable, Sendable { case sleep, appleHealth }
    public var variability = Variability.rmssd, pulse = Pulse.sleep
    public init(variability: Variability = .rmssd, pulse: Pulse = .sleep) { self.variability = variability; self.pulse = pulse }

    static let window = 30, enough = VitalsModel.minimumNights

    public init(records: [DayKey: DayRecord], today: DayKey) {
        let known = records.values.filter { $0.day <= today }
        let isRMSSD = Self.prefers({ $0.overnightRMSSD != nil }, over: { $0.overnightHRV != nil }, known, today)
        let isSleep = Self.prefers({ $0.overnightHeartRate != nil }, over: { $0.restingHeartRate != nil }, known, today)
        self.init(variability: isRMSSD ? .rmssd : .sdnn, pulse: isSleep ? .sleep : .appleHealth)
    }

    /// Die genauere Größe gilt, wenn sie in den letzten 30 Tagen an mindestens 5 Tagen vorliegt oder nicht seltener ist als die Tage, die nur den
    /// Ersatz haben. Gab es in der Zeit beides nicht, entscheiden alle Tage. Eine einzelne Nacht mit einer anderen Uhr kippt so nichts.
    private static func prefers(_ has: (DayRecord) -> Bool, over hasSubstitute: (DayRecord) -> Bool, _ records: [DayRecord], _ today: DayKey) -> Bool {
        func counts(_ records: [DayRecord]) -> (own: Int, substitute: Int) {
            let own = records.filter(has).count
            return (own, records.filter { !has($0) && hasSubstitute($0) }.count)
        }
        let recent = counts(records.filter { $0.day.number > today.number - window })
        let found = recent.own + recent.substitute > 0 ? recent : counts(records)
        return found.own >= enough || found.own >= found.substitute
    }

    /// HRV der Nacht in der gewählten Größe.
    func variability(of record: DayRecord) -> Double? { variability == .rmssd ? record.overnightRMSSD : record.overnightHRV }
    /// Ruhepuls in der gewählten Größe.
    func pulse(of record: DayRecord) -> Double? { pulse == .sleep ? record.overnightHeartRate : record.restingHeartRate }
}
