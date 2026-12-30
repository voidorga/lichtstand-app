import Foundation

/// Persönliche Bereiche aus den 60 Tagen davor.
struct VitalsModel {
    let basis: NightBasis
    private var baselines: [VitalReport.Kind: Baseline] = [:]
    private var history: [VitalReport.Kind: [(day: Int, sample: Sample)]] = [:]
    init(basis: NightBasis) { self.basis = basis }
    static let minimumNights = 5
    /// Breite des Normalbereichs in Standardabweichungen (eigene Festlegung, deckt rund 87 % normaler Tage ab).
    static let width = 1.5
    /// Darunter ist die Sauerstoffsättigung immer auffällig, in Prozent (eigene, vorsichtige Schwelle).
    static let lowestOxygen = 92.0

    static func describe(_ kind: VitalReport.Kind) -> (name: String, unit: String, prior: Double, digits: Int) {
        switch kind {
        case .restingHeartRate: return ("Ruhepuls", "S/min", 3, 0)
        case .hrv: return ("Herzfrequenzvariabilität", "ms", 0.18, 0)      // Streuung auf ln-Skala
        case .respiratoryRate: return ("Atemfrequenz", "/min", 0.6, 1)
        case .oxygenSaturation: return ("Sauerstoffsättigung", "%", 0.8, 0)
        case .wristTemperature: return ("Handgelenktemperatur", "°C", 0.25, 1)
        case .sleepDuration: return ("Schlafdauer", "Min.", 45, 0)
        }
    }

    func value(_ kind: VitalReport.Kind, _ day: DayContext) -> Double? {
        switch kind {
        case .restingHeartRate: return basis.pulse == .sleep ? day.night?.heartRate : basis.pulse(of: day.record)
        case .hrv: return day.night?.hrv ?? basis.variability(of: day.record)
        case .respiratoryRate: return day.record.respiratoryRate
        case .oxygenSaturation: return day.record.oxygenSaturation.map { $0 * 100 }
        case .wristTemperature: return day.record.wristTemperature
        case .sleepDuration: return day.night?.asleep
        }
    }

    /// Üblicher Bereich aus den Tagen davor, ab `minimumNights`. Bei `isLog` stammen Mittel und Streuung aus ln-Werten.
    static func range(_ stats: Stats?, prior: Double, isLog: Bool = false) -> ClosedRange<Double>? {
        guard let stats, stats.count >= minimumNights else { return nil }
        let spread = width * stats.shrunkDeviation(prior: prior), low = stats.mean - spread, high = stats.mean + spread
        return isLog ? Foundation.exp(low)...Foundation.exp(high) : low...high
    }

    /// Trägt den Tag ein und liefert seine Berichte. Leer, wenn es in 60 Tagen gar keinen Vitalwert gab.
    mutating func report(_ day: DayContext) -> [VitalReport] {
        var any = false
        let reports = VitalReport.Kind.allCases.map { kind -> VitalReport in
            let info = Self.describe(kind), value = self.value(kind, day), log = kind == .hrv
            let stats = baselines[kind, default: Baseline()].usual(before: day.number, prior: info.prior)
            let range = Self.range(stats, prior: info.prior, isLog: log), low = range?.lowerBound
            let high = kind == .oxygenSaturation ? range.map { min($0.upperBound, 100) } : range?.upperBound
            if let value {
                baselines[kind, default: Baseline()].add(day.number, log ? Foundation.log(value) : value)
                history[kind, default: []].append((day.number, Sample(day.start, value)))
            }
            any = any || value != nil || stats != nil
            let isCounted = kind == .hrv && basis.variability == .rmssd && value != nil
            let recent = (history[kind] ?? []).suffix(30).filter { $0.day > day.number - 30 }.map(\.sample)
            return VitalReport(kind: kind, name: info.name, unit: info.unit, value: value, low: low, high: high,
                               standing: Self.standing(kind, value: value, low: low, high: high), history: recent,
                               measurements: isCounted ? day.record.overnightSeries : nil, isSpread: isCounted ? day.record.overnightIsSpread : nil)
        }
        return any ? reports : []
    }

    static func standing(_ kind: VitalReport.Kind, value: Double?, low: Double?, high: Double?) -> Standing {
        guard let value else { return .unknown }
        // Sehr niedrige Sättigung ist unabhängig vom eigenen Bereich auffällig.
        if kind == .oxygenSaturation, value < lowestOxygen { return .attention }
        guard let low, let high else { return .unknown }
        if value >= low && value <= high { return .good }
        switch kind {
        case .restingHeartRate, .respiratoryRate: return value > high ? .attention : .okay
        case .hrv, .sleepDuration: return value < low ? .attention : .okay
        case .oxygenSaturation: return value < low && value < 95 ? .attention : .okay
        case .wristTemperature: return value > high ? .attention : .okay
        }
    }
}

public extension VitalReport {
    /// Dein Mittel: die Mitte des Bereichs, bei der HRV auf der ln-Skala, weil ihr Bereich dort entsteht. Eine Quelle für den Satz und den Pfeil.
    var usual: Double? {
        guard let low, let high, high > low else { return nil }
        return kind == .hrv ? (low * high).squareRoot() : (low + high) / 2
    }
    /// Merklich ungünstiger als das eigene Mittel, obwohl der Wert im üblichen Bereich liegt. Die Erholung zieht dann schon Punkte ab, die Farbe wechselt
    /// erst außerhalb des Bereichs.
    var leaning: String? {
        guard let value, let usual, let low, let high, value >= low, value <= high else { return nil }
        switch kind {
        case .hrv: return usual - value >= VariabilityStep.noticeable(usual: usual) ? "unter deinem Mittel" : nil
        case .restingHeartRate: return value - usual >= 1 ? "über deinem Mittel" : nil
        default: return nil
        }
    }
    /// Nur bei der HRV als RMSSD, sonst ist nichts über die Messungen bekannt.
    var doubt: NightDoubt? { NightDoubt(value: value, count: measurements, isSpread: isSpread ?? false, range: range) }
    var range: ClosedRange<Double>? {
        guard let low, let high, low <= high else { return nil }
        return low...high
    }

    /// Durchschnitt der HRV aus den sieben Nächten bis zu diesem Tag. Rechnet mit `history`, also immer mit einer einzigen Größe (`NightBasis`).
    func week(until day: DayKey, calendar: Calendar = .current) -> WeekAverage? {
        guard kind == .hrv else { return nil }
        let nights = history.filter { sample in
            let number = DayKey(sample.date, calendar: calendar).number
            return number > day.number - WeekAverage.days && number <= day.number
        }
        return WeekAverage(nights.map(\.value))
    }
    /// Derselbe Durchschnitt für jeden Tag des Verlaufs. Er beginnt am siebten Tag: Was vor dem Verlauf liegt, ist hier nicht bekannt.
    func weekCurve(until day: DayKey, calendar: Calendar = .current) -> [Sample] {
        ((WeekAverage.days - 30)...0).compactMap { offset -> Sample? in
            let date = day.adding(offset)
            guard let average = week(until: date, calendar: calendar)?.value else { return nil }
            return Sample(date.start(calendar), average)
        }
    }
}

/// Mittel der Nächte mit Wert aus sieben Tagen. Jede Nacht zählt gleich, egal aus wie vielen Messungen.
public struct WeekAverage: Sendable, Equatable {
    public static let days = 7
    /// Mehr als die halbe Woche. In echten Nächten liegt er damit etwa halb so oft weit daneben wie der Wert einer Nacht (`docs/BERECHNUNG.md`).
    public static let minimum = 4
    public var nights: Int
    /// `nil` unter vier Nächten.
    public var value: Double?
    init(_ values: [Double]) { nights = values.count; value = nights >= Self.minimum ? Maths.mean(values) : nil }
}

public extension VitalReport.Kind {
    /// Einstufung eines Werts gegen einen Bereich, dieselbe wie im Tagesbericht. Einheiten wie in `VitalReport`.
    func standing(_ value: Double, in range: ClosedRange<Double>) -> Standing {
        VitalsModel.standing(self, value: value, low: range.lowerBound, high: range.upperBound)
    }
}
