import Foundation

/// Auf- und Untergang der Sonne am Ort des Wetters. Danach richtet sich der Himmel hinter der Übersicht, nicht nach der Uhr.
public struct SunTimes: Sendable, Equatable {
    public enum Light: Sendable, CaseIterable { case morning, day, evening, night }

    /// Dämmerung vor dem Aufgang und nach dem Untergang.
    private static let dusk: TimeInterval = 40 * 60
    /// So lange steht die Sonne nach dem Aufgang und vor dem Untergang noch tief.
    private static let low: TimeInterval = 60 * 60
    /// Ab dieser Länge geht die Sonne so gut wie nicht unter.
    private static let endless: TimeInterval = 23 * 3600

    private struct Day: Sendable, Equatable { let rise: Date, set: Date }
    private let days: [Day]
    private let isDay: Bool

    /// Auf- und Untergänge gehören paarweise zusammen, je Tag einer. In der Polarnacht liegen beide auf derselben Minute, am Polartag 24 Stunden auseinander.
    /// `isDay`: ob es am Ort gerade hell ist. Zählt nur, wenn es keine Zeiten gibt.
    public init(sunrises: [Date?], sunsets: [Date?], isDay: Bool) {
        days = zip(sunrises, sunsets).compactMap { rise, set in
            guard let rise, let set, set > rise else { return nil }
            return Day(rise: rise, set: set)
        }
        self.isDay = isDay
    }

    /// Die Tage am Ort, je mit ihrem Beginn. Am Polartag und in der Polarnacht fehlen Auf- oder Untergang: Trifft das heute zu, zählt nur `isDay`,
    /// sonst gälte nach dem letzten Untergang davor den ganzen Tag Nacht.
    public init(days: [(start: Date, sunrise: Date?, sunset: Date?)], isDay: Bool, now: Date) {
        let today = days.last { $0.start <= now }, hasTimes = today?.sunrise != nil && today?.sunset != nil
        self.init(sunrises: hasTimes ? days.map { $0.sunrise } : [], sunsets: hasTimes ? days.map { $0.sunset } : [], isDay: isDay)
    }

    public func light(at now: Date) -> Light {
        guard !days.isEmpty else { return isDay ? .day : .night }
        // Erst der Tag, an dem die Sonne jetzt am Himmel steht: Am Polartag schließt der nächste nahtlos an.
        guard let day = days.first(where: { $0.rise <= now && now < $0.set })
            ?? days.first(where: { $0.rise.addingTimeInterval(-Self.dusk) <= now && now < $0.set.addingTimeInterval(Self.dusk) }) else { return .night }
        let length = day.set.timeIntervalSince(day.rise)
        if length >= Self.endless, day.rise <= now, now < day.set { return .day }
        // An sehr kurzen Tagen geht der Morgen mittags in den Abend über.
        let noon = day.rise.addingTimeInterval(length / 2)
        if now < min(day.rise.addingTimeInterval(Self.low), noon) { return .morning }
        return now >= max(day.set.addingTimeInterval(-Self.low), noon) ? .evening : .day
    }
}
