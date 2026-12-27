import Foundation

// Der Stresswert für Diagramm und Aufteilung. Null ist ein echter Wert, eine Lücke hat keinen.

/// Fünf Stufen. Die ersten beiden zusammen sind „niedrig“, die nächsten beiden „mittel“, die letzte „hoch“.
public enum StressZone: Int, CaseIterable, Sendable {
    case calm, low, medium, raised, high

    /// Untere Grenze der Stufe.
    public var start: Double {
        switch self { case .calm: 0; case .low: 20; case .medium: StressReport.mediumStart; case .raised: 55; case .high: StressReport.highStart }
    }
    public var end: Double { Self(rawValue: rawValue + 1)?.start ?? 100 }
    /// Mitte der Stufe, dort liest die Oberfläche ihre Farbe ab.
    public var center: Double { (start + end) / 2 }

    public init(_ value: Double) { self = Self.allCases.last { value >= $0.start } ?? .calm }
}

/// Warum es an einer Stelle keinen Stresswert gibt. Die Rechnung lässt Schlaf, Training und viel Bewegung aus, „nicht gemessen“ wäre dort falsch.
public enum StressGap: Sendable {
    case later, sleep, workout, unknown

    /// `sleeps`: die Nacht davor und die danach. Ein Training wirkt eine halbe Stunde nach, wie in der Rechnung.
    public init(at date: Date, now: Date, sleeps: [SleepSession], workouts: [Workout]) {
        if date > now { self = .later }
        else if workouts.contains(where: { $0.start <= date && date < $0.end.addingTimeInterval(1800) }) { self = .workout }
        else if sleeps.contains(where: { $0.start <= date && date < $0.end }) { self = .sleep }
        else { self = .unknown }
    }
}

extension StressReport {
    /// Abstand zweier Messpunkte der Kurve.
    public static let step = 900.0

    /// Zusammenhängende Stücke der Kurve. Dazwischen liegt mindestens eine Viertelstunde ohne Wert.
    public var runs: [[Sample]] {
        var result: [[Sample]] = []
        for sample in curve {
            if let last = result.last?.last, sample.date.timeIntervalSince(last.date) < Self.step * 1.5 {
                result[result.count - 1].append(sample)
            } else {
                result.append([sample])
            }
        }
        return result
    }

    /// Zeiten ohne Wert zwischen dem ersten und dem letzten.
    public var gaps: [ClosedRange<Date>] {
        let pieces = runs
        return zip(pieces, pieces.dropFirst()).compactMap { (left: [Sample], right: [Sample]) -> ClosedRange<Date>? in
            guard let from = left.last?.date.addingTimeInterval(Self.step), let to = right.first?.date, from < to else { return nil }
            return from...to
        }
    }

    /// Der Messpunkt, in dessen Viertelstunde die Zeit fällt. `nil` heißt: kein Wert.
    public func sample(at date: Date) -> Sample? {
        curve.last { $0.date <= date && date.timeIntervalSince($0.date) < Self.step }
    }

    public func minutes(in zone: StressZone) -> Double {
        Double(curve.filter { StressZone($0.value) == zone }.count) * Self.step / 60
    }
    /// Gemessene Zeit des Tages, ohne Lücken.
    public var measuredMinutes: Double { Double(curve.count) * Self.step / 60 }
}
