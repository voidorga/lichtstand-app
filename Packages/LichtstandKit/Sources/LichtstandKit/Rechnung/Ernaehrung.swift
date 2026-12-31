import Foundation

enum NutritionModel {
    static let caffeineHalfLife = 5.0
    /// Darunter war die Uhr nicht den ganzen Tag am Arm, der Tag zählt nicht zum Verbrauch.
    static let leastBurned = 1000.0
    /// Mehr als dieser Anteil der Kalorien wird Protein nie.
    static let proteinShare = 0.4

    struct Context {
        var weight: Double?
        var burned: [Double]
        var age: Double?
        var previousCaffeine: [Sample]
    }

    /// Protein nach Gewicht, bevor der höchste Anteil gilt.
    static func wantedProtein(_ profile: UserProfile, kg: Double) -> Double { kg * Maths.clamp(profile.proteinPerKg, 0.5, 4) }

    /// Kalorienziel aus `EnergyGoal`, Protein nach Gewicht, der Rest anteilig.
    static func goal(profile: UserProfile, context: Context) -> Nutrients {
        let kcal = EnergyGoal(profile: profile, context: context).kcal, wanted = wantedProtein(profile, kg: ProteinBasis(profile: profile, weight: context.weight).kg)
        let protein = min(wanted, kcal * proteinShare / 4).rounded(), fat = (kcal * 0.30 / 9).rounded()
        return Nutrients(kcal: kcal, protein: protein, carbs: max(0, (kcal - protein * 4 - fat * 9) / 4).rounded(), fat: fat, fiber: max(30, (kcal * 0.0125).rounded()),
                         sugar: (kcal * 0.045).rounded(), saturatedFat: (kcal * 0.10 / 9).rounded(), salt: 6)
    }

    static func report(_ day: DayContext, profile: UserProfile, context: Context) -> NutritionReport {
        let goal = goal(profile: profile, context: context)
        let totals = day.meals.reduce(Nutrients()) { $0 + $1.nutrients }
        let score = FoodScore(day.meals, goal: goal)
        let burned: Double? = day.record.activeKcal.flatMap { a in day.record.basalKcal.map { a + $0 } }
        return NutritionReport(totals: totals, goal: goal, burnedKcal: burned, qualityScore: score.shown, scoreStanding: score.value, parts: score.parts, entries: score.entries,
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
