import Foundation

/// Essen-Score eines Tages. Jeder Tag beginnt bei `base`, jeder Eintrag hebt oder senkt ihn der Uhrzeit nach, zusammen ergibt das genau den gerundeten Wert.
/// 80 % zählt die Zusammensetzung im Verhältnis zu den gegessenen Kalorien, 20 %, ob es genug war. Dieselbe Kost in kleinerer Menge
/// kann den Score deshalb nie verbessern, mehr zu essen zieht nie Punkte für die Menge ab.
struct FoodScore {
    /// Anteil des Kalorienziels, ab dem ein Tag einen Score bekommt. Darunter entschiede ein einzelner Snack über den ganzen Tag.
    static let from = 1.0 / 3
    /// Ein Nährwert zählt erst, wenn er für mindestens diesen Anteil der gegessenen Kalorien angegeben ist.
    static let coverage = 0.5
    static let supplyWeight = 0.2
    static let base = 50 * (1 - supplyWeight)
    /// Auch mit einem niedrigeren eigenen Ziel gilt weniger nicht als genug.
    static let lowestGoal = 1400.0

    /// `points`: um wie viel jeder Eintrag den gerundeten Score verändert hat, als er der Uhrzeit nach dazukam.
    let value: Double, parts: [ScorePart], points: [UUID: Int]

    /// So viele Kalorien braucht ein Tag. Ein niedriges eigenes Ziel senkt die Schwelle nicht beliebig, sonst gäbe es für sehr wenig Essen schon einen Score.
    static func neededKcal(_ goal: Nutrients) -> Double { max(goal.kcal, lowestGoal) * from }

    private typealias Curve = [(x: Double, y: Double)]
    private static let more: Curve = [(0, 0), (0.5, 50), (0.8, 85), (1, 100)]
    private static let less: Curve = [(0.7, 100), (1, 80), (1.5, 40), (2.5, 0)]
    private static let supply: Curve = [(0, 0), (0.8, 100)]

    private struct Nutrient {
        let id: String, name: String, path: KeyPath<Nutrients, Double>, weight: Double, isLimit: Bool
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

    /// Punkte eines Nährwerts. `known`: Kalorien, für die er angegeben ist.
    private struct Rated { let nutrient: Nutrient, points: Double, amount: Double, known: Double }

    /// `nil`, solange zu wenig eingetragen ist oder weniger als zwei Nährwerte genug Angaben haben.
    init?(_ meals: [MealEntry], goal: Nutrients) {
        let foods = meals.map(\.nutrients), kcal = foods.reduce(0.0) { $0 + $1.kcal }
        guard goal.kcal > 0, kcal > 0, kcal >= Self.neededKcal(goal) - 1e-6 else { return nil }
        let rated = Self.rate(foods, goal: goal)
        guard rated.count >= 2 else { return nil }

        let sum = rated.reduce(0.0) { $0 + $1.nutrient.weight }
        parts = rated.map { Self.part($0, share: $0.nutrient.weight / sum * (1 - Self.supplyWeight), kcal: kcal, goal: goal) }
            + [ScorePart("supply", "Genug gegessen", points: Self.enough(kcal, goal), weight: Self.supplyWeight,
                         value: "\(Text.number(kcal)) kcal", comparison: "Ziel \(Text.number(goal.kcal)) kcal am Tag")]
        value = parts.score

        // Der Uhrzeit nach, bei gleicher Zeit in der Reihenfolge des Eintragens. Die Schwelle zählt hier nicht, sonst trüge der Eintrag, der sie erreicht, alles davor.
        let order = meals.indices.sorted { (meals[$0].date, $0) < (meals[$1].date, $1) }
        var points: [UUID: Int] = [:], eaten: [Nutrients] = [], last = Int(Self.base)
        for index in order {
            eaten.append(foods[index])
            let now = eaten.count == foods.count ? Int(value.rounded()) : Self.standing(eaten, goal: goal).map { Int($0.rounded()) } ?? last
            points[meals[index].id, default: 0] += now - last
            last = now
        }
        self.points = points
    }

    /// Derselbe Wert ohne Schwelle und ohne Texte.
    private static func standing(_ foods: [Nutrients], goal: Nutrients) -> Double? {
        let rated = rate(foods, goal: goal), sum = rated.reduce(0.0) { $0 + $1.nutrient.weight }
        guard rated.count >= 2 else { return nil }
        let kcal = foods.reduce(0.0) { $0 + $1.kcal }
        return rated.reduce(0.0) { $0 + $1.points * $1.nutrient.weight } / sum * (1 - supplyWeight) + enough(kcal, goal) * supplyWeight
    }

    private static func enough(_ kcal: Double, _ goal: Nutrients) -> Double { Maths.curve(kcal / max(goal.kcal, lowestGoal), supply) }

    private static func rate(_ foods: [Nutrients], goal: Nutrients) -> [Rated] {
        let kcal = foods.reduce(0.0) { $0 + $1.kcal }
        return nutrients.compactMap { nutrient in
            let target = goal[keyPath: nutrient.path]
            var known = 0.0, amount = 0.0
            for food in foods where nutrient.isStated(in: food) { known += food.kcal; amount += food[keyPath: nutrient.path] }
            guard target > 0, known > 0, known >= kcal * coverage else { return nil }
            // Gemessen wird nur an den Kalorien, für die es die Angabe gibt.
            let ratio = amount / target / (known / goal.kcal)
            return Rated(nutrient: nutrient, points: Maths.curve(ratio, nutrient.isLimit ? less : more), amount: amount, known: known)
        }
    }

    private static func part(_ rated: Rated, share: Double, kcal: Double, goal: Nutrients) -> ScorePart {
        let nutrient = rated.nutrient, digits = nutrient.id == "salt" ? 1 : 0, isPartial = rated.known < kcal - 1e-6
        let limit = "\(nutrient.isLimit ? "höchstens" : "Ziel") \(Text.number(goal[keyPath: nutrient.path], digits)) g am Tag"
        // Abgerundet, damit nie 100 % dasteht, wenn etwas fehlt.
        let note = isPartial ? ", angegeben für \(Int(rated.known / kcal * 100)) % der Kalorien" : ""
        return ScorePart(nutrient.id, nutrient.name, points: rated.points, weight: share,
                         value: "\(isPartial ? "mindestens " : "")\(Text.number(rated.amount, digits)) g", comparison: limit + note)
    }
}

/// Was eine Änderung am Essen eines Tages mit dem Score gemacht hat. `nil`: Den Score gab es davor oder gibt es danach nicht.
public struct FoodScoreChange: Sendable, Equatable {
    public let before: Int?, after: Int?
    public var difference: Int? { before.flatMap { old in after.map { $0 - old } } }

    /// `before`: der Score vor der Änderung, `meals`: alles, was jetzt an dem Tag steht.
    public init(before: Double?, meals: [MealEntry], goal: Nutrients) {
        self.before = before.map { Int($0.rounded()) }
        after = FoodScore(meals, goal: goal).map { Int($0.value.rounded()) }
    }
}
