import Foundation

/// Essen-Score eines Tages. Jeder Tag beginnt bei `base`, jeder Eintrag hebt oder senkt ihn, zusammen ergibt das genau den Wert.
/// 80 % zählt die Zusammensetzung im Verhältnis zu den gegessenen Kalorien, 20 %, ob es genug war. Dieselbe Kost in kleinerer Menge
/// kann den Score deshalb nie verbessern, mehr zu essen zieht nie Punkte für die Menge ab.
struct FoodScore {
    /// Anteil des Kalorienziels, ab dem es einen Score gibt. Darunter entschiede ein einzelner Schluck Saft.
    static let from = 0.1
    /// Ein Nährwert zählt erst, wenn er für mindestens diesen Anteil der gegessenen Kalorien angegeben ist.
    static let coverage = 0.5
    static let supplyWeight = 0.2
    static let base = 50 * (1 - supplyWeight)
    /// Auch mit einem niedrigeren eigenen Ziel gilt weniger nicht als genug.
    static let lowestGoal = 1400.0

    let value: Double, parts: [ScorePart], points: [UUID: Double]

    private typealias Curve = [(x: Double, y: Double)]
    /// `middle`: Verhältnis, bei dem die Kurve 50 Punkte gibt. Darüber oder darunter hebt oder senkt ein Eintrag den Score. `slope`: Steigung an dieser Stelle.
    private struct Scale { let curve: Curve, middle: Double, slope: Double }
    private static let more = Scale(curve: [(0, 0), (0.5, 50), (0.8, 85), (1, 100)], middle: 0.5, slope: 100)
    private static let less = Scale(curve: [(0.7, 100), (1, 80), (1.5, 40), (2.5, 0)], middle: 1.375, slope: -80)
    private static let supply: Curve = [(0, 0), (0.8, 100)]

    private struct Nutrient {
        let id: String, name: String, path: KeyPath<Nutrients, Double>, weight: Double, isLimit: Bool
        var scale: Scale { isLimit ? FoodScore.less : FoodScore.more }
        func isStated(in food: Nutrients) -> Bool {
            if let extra = Nutrients.Extra.allCases.first(where: { $0.path == path }) { return !food.lacks(extra) }
            // Protein hat kein eigenes Kennzeichen. Fehlen alle drei Makros trotz Kalorien, ist auch das Protein nicht angegeben.
            return food.protein + food.carbs + food.fat > 0 || food.kcal <= 0
        }
    }
    private static var nutrients: [Nutrient] {
        [
            Nutrient(id: "protein", name: "Protein", path: \.protein, weight: 0.25, isLimit: false),
            Nutrient(id: "fiber", name: "Ballaststoffe", path: \.fiber, weight: 0.25, isLimit: false),
            Nutrient(id: "sugar", name: "Zucker", path: \.sugar, weight: 0.20, isLimit: true),
            Nutrient(id: "saturatedFat", name: "Gesättigte Fette", path: \.saturatedFat, weight: 0.15, isLimit: true),
            Nutrient(id: "salt", name: "Salz", path: \.salt, weight: 0.15, isLimit: true),
        ]
    }

    /// Ein Nährwert mit dem, was jeder Eintrag zu seinen Punkten beiträgt (Summe = Punkte − 50).
    private struct Rated { let part: ScorePart, shares: [Double] }

    /// `nil`, solange zu wenig gegessen ist oder weniger als zwei Nährwerte genug Angaben haben.
    init?(_ meals: [MealEntry], goal: Nutrients) {
        let foods = meals.map(\.nutrients), kcal = foods.reduce(0.0) { $0 + $1.kcal }
        guard goal.kcal > 0, kcal > 0, kcal >= goal.kcal * Self.from else { return nil }
        let rated = Self.nutrients.compactMap { Self.rate($0, foods, kcal: kcal, goal: goal) }
        guard rated.count >= 2 else { return nil }

        var parts = rated.map(\.part).balanced()
        for i in parts.indices { parts[i].weight *= 1 - Self.supplyWeight }
        let enough = Maths.curve(kcal / max(goal.kcal, Self.lowestGoal), Self.supply)
        var points: [UUID: Double] = [:]
        for (i, meal) in meals.enumerated() {
            var sum = Self.supplyWeight * enough * foods[i].kcal / kcal
            for (part, one) in zip(parts, rated) { sum += part.weight * one.shares[i] }
            points[meal.id, default: 0] += sum
        }
        parts.append(ScorePart("supply", "Genug gegessen", points: enough, weight: Self.supplyWeight,
                               value: "\(Text.number(kcal)) kcal", comparison: "Ziel \(Text.number(goal.kcal)) kcal am Tag"))
        self.parts = parts; self.points = points; value = parts.score
    }

    private static func rate(_ nutrient: Nutrient, _ foods: [Nutrients], kcal: Double, goal: Nutrients) -> Rated? {
        let target = goal[keyPath: nutrient.path], scale = nutrient.scale
        let isStated = foods.map { nutrient.isStated(in: $0) }
        var known = 0.0, amount = 0.0
        for (food, stated) in zip(foods, isStated) where stated { known += food.kcal; amount += food[keyPath: nutrient.path] }
        guard target > 0, known > 0, known >= kcal * coverage else { return nil }

        // Gemessen wird nur an den Kalorien, für die es die Angabe gibt.
        let eaten = known / goal.kcal, ratio = amount / target / eaten, points = Maths.curve(ratio, scale.curve)
        let distance = ratio - scale.middle, factor = abs(distance) > 1e-9 ? (points - 50) / distance : scale.slope
        let shares = zip(foods, isStated).map { food, stated -> Double in
            guard stated else { return 0 }
            let own = food[keyPath: nutrient.path] / target, usual = scale.middle * food.kcal / goal.kcal
            return factor * (own - usual) / eaten
        }
        let digits = nutrient.id == "salt" ? 1 : 0, isPartial = known < kcal - 1e-6
        let limit = "\(nutrient.isLimit ? "höchstens" : "Ziel") \(Text.number(target, digits)) g am Tag"
        // Abgerundet, damit nie 100 % dasteht, wenn etwas fehlt.
        let note = isPartial ? ", angegeben für \(Int(known / kcal * 100)) % der Kalorien" : ""
        let part = ScorePart(nutrient.id, nutrient.name, points: points, weight: nutrient.weight,
                             value: "\(isPartial ? "mindestens " : "")\(Text.number(amount, digits)) g", comparison: limit + note)
        return Rated(part: part, shares: shares)
    }
}

/// Das Schloss vor dem Essen-Score: Es geht einmal auf und bleibt offen, solange die Einträge da sind.
public struct FoodScoreLock: Sendable, Equatable {
    /// So viele Tage mit Essen braucht es.
    public static let neededDays = 3
    public let days: Int
    public var missing: Int { max(0, Self.neededDays - days) }
    public var isOpen: Bool { missing == 0 }

    public init(_ meals: [MealEntry], calendar: Calendar = .current) {
        var seen: Set<DayKey> = []
        for meal in meals where seen.count < Self.neededDays { seen.insert(DayKey(meal.date, calendar: calendar)) }
        days = seen.count
    }
}
