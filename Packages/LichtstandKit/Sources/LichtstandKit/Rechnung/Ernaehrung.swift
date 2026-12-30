import Foundation

enum NutritionModel {
    static let caffeineHalfLife = 5.0
    /// Darunter war die Uhr nicht den ganzen Tag am Arm, der Tag zählt nicht zum Verbrauch.
    static let leastBurned = 1000.0

    struct Context {
        var weight: Double?
        /// Aktive Energie und Ruheenergie derselben Tage mit vollständigem Verbrauch, höchstens die letzten 14.
        var active: [Double], resting: [Double]
        /// Schritte der letzten 14 Tage, nur Tage mit Schritten.
        var steps: [Double]
        var age: Double?
        var previousCaffeine: [Sample]
    }

    static func report(_ day: DayContext, profile: UserProfile, context: Context) -> NutritionReport {
        let plan = GoalPlan(profile: profile, context: context), usual = plan.goal
        let movement = GoalPlan.Movement(active: day.record.activeKcal, resting: day.record.basalKcal, hours: day.limit.timeIntervalSince(day.start) / 3600, isOver: day.limit >= day.end)
        let goal = plan.goal(for: movement, profile: profile)
        let totals = day.meals.reduce(Nutrients()) { $0 + $1.nutrients }
        // Der Score misst sich am üblichen Tag, sonst spränge er mit jedem Schritt.
        let score = FoodScore(day.meals, goal: usual)
        let burned: Double? = day.record.activeKcal.flatMap { a in day.record.basalKcal.map { a + $0 } }
        return NutritionReport(totals: totals, goal: goal, usualGoal: goal == usual ? nil : usual, burnedKcal: burned, qualityScore: score.shown, scoreStanding: score.value, parts: score.parts, entries: score.entries,
                               waterMl: day.record.waterMl ?? 0, waterGoalMl: profile.waterGoalMl,
                               caffeineMg: day.record.caffeineMg ?? day.intakes.reduce(0) { $0 + $1.value },
                               caffeineCurve: caffeineCurve(day.intakes, before: context.previousCaffeine, day: day))
    }

    static func remaining(_ intakes: [Sample], at date: Date) -> Double {
        intakes.reduce(0) { sum, i in
            let hours = date.timeIntervalSince(i.date) / 3600
            return hours < 0 ? sum : sum + i.value * pow(0.5, hours / caffeineHalfLife)
        }
    }

    /// Je 30 Minuten über den ganzen Tag, inklusive Rest vom Vortag.
    static func caffeineCurve(_ intakes: [Sample], before: [Sample], day: DayContext) -> [Sample] {
        let all = before + intakes
        guard !intakes.isEmpty || remaining(before, at: day.start) >= 5 else { return [] }
        return stride(from: 0, through: day.end.timeIntervalSince(day.start), by: 1800).map { offset in
            let t = day.start.addingTimeInterval(offset)
            return Sample(t, remaining(all, at: t))
        }
    }
}

extension DayContext {
    /// Koffein mit Uhrzeit. Ist nur die Tagessumme bekannt, gilt die Annahme: je zur Hälfte 1 und 6 Stunden nach dem Aufstehen.
    var intakes: [Sample] {
        if let own = record.caffeineSamples { return own }
        guard let total = record.caffeineMg, total > 0 else { return [] }
        let wake = night?.wake ?? start.addingTimeInterval(7 * 3600)
        let first = min(wake.addingTimeInterval(3600), limit), second = wake.addingTimeInterval(6 * 3600)
        return second <= limit ? [Sample(first, total / 2), Sample(second, total / 2)] : [Sample(first, total)]
    }
}
