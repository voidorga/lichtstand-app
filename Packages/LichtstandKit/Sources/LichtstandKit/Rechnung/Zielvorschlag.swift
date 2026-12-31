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
    /// Was „Jeden Tag anpassen“ bei dieser Person bewirkt.
    public let daily: DailyEffect
    /// Nur dann lässt sich „Jeden Tag anpassen“ einschalten.
    public var canAdjustDaily: Bool { daily == .raises || daily == .raisesAndLowers }

    public enum DailyEffect: Sendable {
        /// Keine aktive Energie aus Apple Health, weder heute noch in den letzten 14 Tagen.
        case noMovement
        /// Bewegung ist da, aber der übliche Tag unbekannt: Gewicht, Größe oder Alter fehlt.
        case lacksBody
        /// Der übliche Tag ist nur geschätzt, oder an keinem Tag gab es durchgehend Puls. Aktive Tage heben das Ziel, ruhige senken es noch nicht.
        case raises
        case raisesAndLowers
    }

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
        goal = profile.adjustsGoal(on: today) ? plan.goal(for: .init(current, end: DayKey(number: today.number + 1).start(calendar), now: now)) : plan.goal
        let hasMovement = current?.activeKcal != nil || past.contains { $0.activeKcal != nil }
        // Gesenkt wird nur an Tagen mit Puls. Gab es zuletzt keinen, verspricht der Schalter es auch nicht.
        func isWorn(_ record: DayRecord) -> Bool {
            let end = DayKey(number: record.day.number + 1).start(calendar)
            return GoalPlan.Movement(record, end: end, now: end).isWorn
        }
        if !hasMovement { daily = .noMovement } else if plan.usualMovement == nil { daily = .lacksBody } else {
            daily = plan.lowersGoal && (past.contains(where: isWorn) || current.map(isWorn) == true) ? .raisesAndLowers : .raises
        }
    }
}
