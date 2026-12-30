import Foundation

// Der Stresswert für Diagramm und Aufteilung. Null ist ein echter Wert, ohne Messung gibt es keinen.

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

/// Stress über den ganzen Tag, auch in Schlaf und Training, mit dem, was gerade war. Punkte gibt es nur, wo der Puls gemessen wurde.
public struct StressCourse: Codable, Sendable {
    public struct Event: Codable, Sendable, Hashable, Identifiable {
        public enum Kind: Codable, Sendable, Hashable { case sleep, nap, workout(WorkoutKind), walking }
        public var id: Self { self }
        public var kind: Kind, start: Date, end: Date
        public init(kind: Kind, start: Date, end: Date) { self.kind = kind; self.start = start; self.end = end }

        public var isSleep: Bool { kind == .sleep || kind == .nap }
        func contains(_ date: Date) -> Bool { date >= start && date < end }
    }

    /// Je Viertelstunde mit Puls ein Wert, 0…100, mit dem Beginn der Viertelstunde.
    public var points: [Sample]
    public var events: [Event]
    public init(points: [Sample], events: [Event]) { self.points = points; self.events = events }

    /// Gemessene Stücke. Eine einzelne Viertelstunde ohne Puls trennt nicht, die Uhr misst im Alltag nur alle paar Minuten.
    public var runs: [[Sample]] {
        var result: [[Sample]] = []
        for point in points {
            if let last = result.last?.last, point.date.timeIntervalSince(last.date) < StressReport.step * 2.5 {
                result[result.count - 1].append(point)
            } else {
                result.append([point])
            }
        }
        return result
    }

    /// Verbindungen über Zeiten ohne Messung: vom letzten Wert davor zum ersten danach. Sie sind nur gezeichnet, nie gerechnet.
    public var bridges: [[Sample]] {
        let runs = runs
        return zip(runs, runs.dropFirst()).compactMap { (before: [Sample], after: [Sample]) -> [Sample]? in
            guard let from = before.last, let to = after.first else { return nil }
            return [from, to]
        }
    }

    /// Der Messpunkt an dieser Stelle. `nil` heißt: hier hat die Uhr nicht gemessen.
    public func point(at date: Date) -> Sample? {
        guard let near = points.last(where: { $0.date <= date }) else { return nil }
        if date.timeIntervalSince(near.date) < StressReport.step { return near }
        let next = points.first { $0.date > date }
        guard let next, next.date.timeIntervalSince(near.date) < StressReport.step * 2.5 else { return nil }
        return near
    }

    /// Was zu einem gezeigten Wert gehört: das Ereignis mit dem größten Anteil an seiner Viertelstunde, sonst das an der Fingerstelle.
    /// So hat auch ein kurzes Training immer einen Namen.
    public func event(of point: Sample, touchedAt date: Date) -> Event? {
        let start = point.date, end = start.addingTimeInterval(StressReport.step)
        func shared(_ event: Event) -> Double { min(event.end, end).timeIntervalSince(max(event.start, start)) }
        return events.filter { shared($0) > 0 }.max { shared($0) < shared($1) } ?? event(at: date)
    }

    /// Was an dieser Stelle war. Überschneidet sich etwas, zählt das kürzere.
    public func event(at date: Date) -> Event? {
        events.filter { $0.contains(date) }.min { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }
    }
}

extension StressReport {
    /// Abstand zweier Messpunkte der Kurve.
    public static let step = 900.0

    public func minutes(in zone: StressZone) -> Double {
        Double(curve.filter { StressZone($0.value) == zone }.count) * Self.step / 60
    }
    /// Gemessene ruhige Zeit des Tages.
    public var measuredMinutes: Double { Double(curve.count) * Self.step / 60 }
}
