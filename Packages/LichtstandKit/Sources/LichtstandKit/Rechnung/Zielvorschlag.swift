import Foundation

/// Tagesziele für die Einrichtung, bevor es Berichte gibt. Gerechnet wird genau wie später auf der Ernährungsseite.
public struct GoalSuggestion: Sendable, Equatable {
    public let goal: Nutrients
    /// Letztes bekanntes Gewicht, eingegeben oder gemessen.
    public let weight: Double?

    /// `typedWeight`: in der Einrichtung eingegeben, geht vor.
    public init(profile: UserProfile, records: [DayKey: DayRecord], typedWeight: Double? = nil, now: Date = Date(), calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        weight = typedWeight ?? records.values.filter { $0.weightKg != nil && $0.day <= today }.max { $0.day < $1.day }?.weightKg
        let burned = (1...14).compactMap { back -> Double? in
            guard let record = records[today.adding(-back)], let active = record.activeKcal, let basal = record.basalKcal, active + basal >= NutritionModel.leastBurned else { return nil }
            return active + basal
        }
        let age = HeartZones.plausibleAge(profile, on: today.start(calendar), calendar: calendar)
        goal = NutritionModel.goal(profile: profile, context: .init(weight: weight, burned: burned, age: age, previousCaffeine: []))
    }
}
