import Foundation

/// Tagesziele für die Einrichtung, bevor es Berichte gibt. Gerechnet wird genau wie später auf der Ernährungsseite.
public struct GoalSuggestion: Sendable, Equatable {
    /// Das Ziel für heute. Mit „Jeden Tag anpassen“ zählt die Bewegung von heute schon mit.
    public let goal: Nutrients
    /// Das Ziel für einen üblichen Tag mit allen Zwischenwerten und benutzten Angaben.
    public let plan: GoalPlan
    /// Letztes bekanntes Gewicht, eingegeben oder gemessen.
    public let weight: Double?
    /// Das Gewicht stammt aus den Messwerten und nicht aus der Eingabe.
    let weightIsMeasured: Bool
    /// Apple Health kennt Bewegung aus den letzten 14 Tagen oder von heute. Nur dann lässt sich „Jeden Tag anpassen“ einschalten.
    public let canAdjustDaily: Bool

    /// `typedWeight`: in der Einrichtung eingegeben, geht vor.
    public init(profile: UserProfile, records: [DayKey: DayRecord], typedWeight: Double? = nil, now: Date = Date(), calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar), past = (1...GoalPlan.window).compactMap { records[today.adding(-$0)] }
        weightIsMeasured = typedWeight == nil
        weight = typedWeight ?? records.values.filter { $0.weightKg != nil && $0.day <= today }.max { $0.day < $1.day }?.weightKg
        let burned = past.compactMap { record -> (active: Double, resting: Double)? in
            guard let active = record.activeKcal, let resting = record.basalKcal, active + resting >= NutritionModel.leastBurned else { return nil }
            return (active, resting)
        }
        let age = HeartZones.plausibleAge(profile, on: today.start(calendar), calendar: calendar), current = records[today]
        plan = GoalPlan(profile: profile, context: .init(weight: weight, active: burned.map(\.active), resting: burned.map(\.resting),
                                                         steps: past.compactMap(\.steps).filter { $0 > 0 }, age: age, previousCaffeine: []))
        let movement = GoalPlan.Movement(active: current?.activeKcal, resting: current?.basalKcal, hours: now.timeIntervalSince(today.start(calendar)) / 3600)
        goal = plan.goal(for: movement, profile: profile)
        canAdjustDaily = current?.activeKcal != nil || past.contains { $0.activeKcal != nil }
    }
}
