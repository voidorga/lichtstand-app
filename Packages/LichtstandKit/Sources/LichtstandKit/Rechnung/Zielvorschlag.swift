import Foundation

/// Tagesziele für die Einrichtung, bevor es Berichte gibt, und für die Seiten der Ziele samt Rechenweg. Gerechnet wird genau wie später auf der Ernährungsseite.
public struct GoalSuggestion: Sendable, Equatable {
    public let goal: Nutrients
    public let energy: EnergyGoal, protein: ProteinBasis
    /// Das Proteinziel stößt an seinen höchsten Anteil der Kalorien.
    public let isProteinCapped: Bool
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
        let context = NutritionModel.Context(weight: weight, burned: burned, age: age, previousCaffeine: [])
        goal = NutritionModel.goal(profile: profile, context: context)
        energy = EnergyGoal(profile: profile, context: context); protein = ProteinBasis(profile: profile, weight: weight)
        isProteinCapped = NutritionModel.wantedProtein(profile, kg: protein.kg) > goal.kcal * NutritionModel.proteinShare / 4
    }
}
