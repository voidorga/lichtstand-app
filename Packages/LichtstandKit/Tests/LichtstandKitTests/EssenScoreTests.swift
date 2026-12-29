import Foundation
import Testing
@testable import LichtstandKit

@Suite struct EssenScoreTests {
    private let goal = Nutrients(kcal: 2400, protein: 128, carbs: 292, fat: 80, fiber: 30, sugar: 108, saturatedFat: 27, salt: 6)
    private func meal(_ name: String, _ values: Nutrients, _ grams: Double = 100) -> MealEntry { MealEntry(date: at(lastDay, 12), slot: .lunch, food: Food(name: name, per100g: values), grams: grams) }
    private func basic(_ id: String, _ grams: Double, at hour: Double = 12) throws -> MealEntry {
        MealEntry(date: at(lastDay, hour), slot: .lunch, food: try #require(BasicFoods.all.first { $0.id == "basic-" + id }), grams: grams)
    }
    private func score(_ meals: [MealEntry]) -> FoodScore { FoodScore(meals, goal: goal) }
    private func points(_ factor: FoodFactor, _ meals: [MealEntry]) -> Double { score(meals).parts.first { $0.factor == factor }?.points ?? .nan }
    private func isNear(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-5 }

    private func days() throws -> [[MealEntry]] {
        [
            [try basic("haferflocken", 90, at: 8), try basic("banane", 120, at: 10), try basic("haehnchenbrust", 180, at: 13), try basic("reis-gekocht", 250, at: 13)],
            [try basic("cola", 500, at: 9), try basic("pizza-margherita", 400, at: 12), try basic("schokolade-vollmilch", 100, at: 20)],
            [try basic("lachs", 150, at: 12), try basic("brokkoli", 400, at: 12), try basic("mandeln", 40, at: 15), try basic("apfel", 400, at: 16), try basic("vollkornbrot", 200, at: 19), try basic("olivenoel", 30, at: 19)],
            [try basic("salami", 200, at: 8), try basic("rindersteak", 300, at: 13), try basic("cola", 1000, at: 14), try basic("kartoffelchips", 300, at: 20)],
        ]
    }

    // MARK: Rechnung

    /// Die Höchstpunkte folgen aus `FoodBasis`. Ändert sich dort ein Wert, fällt es hier auf.
    @Test func punkteAusDenStudien() {
        let expected: [FoodFactor: Double] = [
            .grains: 12, .nuts: 8, .legumes: 6, .fish: 4, .oil: 3, .vegetables: 9, .fruit: 8,
            .redMeat: -7, .processed: -14, .sweetDrinks: -10, .alcohol: -14, .sugar: -3, .saturatedFat: -3, .salt: -3,
        ]
        #expect(FoodFactor.allCases.allSatisfy { FoodBasis.all[$0] != nil } && expected.count == FoodFactor.allCases.count)
        for factor in FoodFactor.allCases { #expect(factor.most == expected[factor], "\(factor): \(factor.most)") }
        #expect(FoodFactor.allCases.filter(\.isGood).reduce(0) { $0 + $1.most } == 50 && FoodFactor.allCases.filter { !$0.isGood }.reduce(0) { $0 + $1.most } == -54)
        // Die vollen Mengen bei 2400 kcal: 10 % sind 60 g Zucker und 26,7 g Fett.
        let full: [(FoodFactor, Double)] = [
            (.grains, 90), (.nuts, 15), (.legumes, 100), (.fish, 60), (.oil, 10), (.vegetables, 200), (.fruit, 200), (.redMeat, 170), (.processed, 120), (.sweetDrinks, 1000), (.alcohol, 49),
            (.sugar, 120), (.saturatedFat, 480.0 / 9), (.salt, 10),
        ]
        for (factor, amount) in full {
            #expect(isNear(factor.fullAmount(need: 2400), amount) && factor.points(amount, need: 2400) == factor.most && factor.points(amount * 3, need: 2400) == factor.most, "\(factor)")
            #expect(factor.points(0, need: 2400) == 0)
            // Mehr davon wirkt nie schwächer.
            let steps = stride(from: 0, through: 1.2, by: 0.01).map { factor.effect(amount * $0, need: 2400) }
            #expect(zip(steps, steps.dropFirst()).allSatisfy { $0 <= $1 + 1e-12 }, "\(factor)")
        }
        for factor in [FoodFactor.sugar, .saturatedFat, .salt] { #expect(isNear(factor.harmlessFraction, 0.5) && factor.points(factor.fullAmount(need: 2400) / 2, need: 2400) == 0) }
        // Rotes Fleisch ist bis 50 g frei.
        #expect(FoodFactor.redMeat.points(50, need: 2400) == 0 && FoodFactor.redMeat.points(51, need: 2400) < 0)
    }

    /// Zwischen den Mengen der Studien nach dem Mittel der Logarithmen: Bei 100 g Obst sind es (ln 0,94 · 0,75 + ln 0,91 · 0,25 + ln 0,89) ÷ 2, geteilt durch den Wert bei 200 g.
    @Test func vonHandGerechnet() throws {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 6e-4 }
        #expect(try near(points(.grains, [try basic("haferflocken", 50)]), 7.8255) && near(points(.fruit, [try basic("apfel", 150)]), 7.034) && near(points(.vegetables, [try basic("tomaten", 80)]), 4.7788))
        #expect(try near(points(.redMeat, [try basic("rindersteak", 85)]), -2.016) && near(points(.processed, [try basic("kochschinken", 30)]), -4.9256))
        #expect(try near(points(.fish, [try basic("lachs", 30)]), 2) && near(points(.oil, [try basic("olivenoel", 10)]), 2.807) && near(points(.legumes, [try basic("linsen-gekocht", 50)]), 3) && near(points(.nuts, [try basic("mandeln", 7.5)]), 5.0243))
        // Gesüßte Getränke zählen nach Millilitern, ihr Zucker nicht noch einmal.
        #expect(try near(points(.sweetDrinks, [try basic("cola", 330)]), -3.3) && points(.sugar, [try basic("cola", 3000)]) == 0)
        #expect(try near(score([try basic("haferflocken", 50), try basic("apfel", 150), try basic("cola", 150)]).value, 50 + 7.8255 + 7.034 - 1.5))
        // Salz: 2,4 g sind frei, 7,5 g liegen halb zwischen 5 und 10.
        let bread = Nutrients(kcal: 200, salt: 1.25, gaps: [])
        #expect(points(.salt, [meal("Weißbrot", bread, 200)]) == 0 && near(points(.salt, [meal("Weißbrot", bread, 600)]), -1.5) && points(.salt, [meal("Weißbrot", bread, 900)]) == -3)
        // Zucker aus Süßem: 60 g sind frei, 90 g die Hälfte. Gesättigte Fette: 26,7 g frei, 40 g die Hälfte.
        let sweet = Nutrients(kcal: 400, sugar: 45, gaps: []), fat = Nutrients(kcal: 400, fat: 30, saturatedFat: 20, gaps: [])
        #expect(points(.sugar, [meal("Kekse", sweet, 133)]) == 0 && near(points(.sugar, [meal("Kekse", sweet, 200)]), -1.5) && points(.saturatedFat, [meal("Käse", fat, 133)]) == 0 && near(points(.saturatedFat, [meal("Käse", fat, 200)]), -1.5))
        // Avocado zählt als Obst, ihr Fett nicht als Öl.
        #expect(try points(.oil, [try basic("avocado", 100), try basic("walnuesse", 50), try basic("lachs", 200)]) == 0 && near(points(.fruit, [try basic("avocado", 100)]), 5.442))
        #expect(near(points(.alcohol, [meal("Pils", Nutrients(kcal: 42, gaps: []), 330)]), -3.7714) && points(.alcohol, [meal("Bier alkoholfrei", Nutrients(kcal: 25, gaps: []), 500)]) == 0)
        // Vollkorn zählt brotähnlich: 215 kcal sind 100 g Brot, mehr als die eigene Menge wird es nie.
        func grains(_ id: String) throws -> Double { try score([try basic(id, 100)]).parts.first { $0.factor == .grains }?.amount ?? 0 }
        #expect(try near(grains("vollkornbrot"), 100) && near(grains("haferflocken"), 100) && near(grains("vollkornreis-gekocht"), 57.2093))
    }

    /// Acht ganze Tage bei 2200 kcal, mit einer eigenen Rechnung außerhalb der App verglichen.
    @Test func beispieltage() throws {
        func day(_ foods: [(String, Double)]) throws -> Double {
            let meals = try foods.map { id, grams in id == "bier" ? meal("Bier", Nutrients(kcal: 43, protein: 0.5, carbs: 3.5, gaps: []), grams) : try basic(id, grams) }
            return FoodScore(meals, goal: Nutrients(kcal: 2200)).value
        }
        let good = try day([("haferflocken", 60), ("milch-15", 200), ("beeren", 125), ("walnuesse", 20), ("vollkornbrot", 100), ("gouda", 30), ("tomaten", 100), ("lachs", 125), ("kartoffeln-gekocht", 200), ("brokkoli", 200),
                            ("olivenoel", 15), ("apfel", 150), ("naturjoghurt", 150)])
        let fair = try day([("mischbrot", 100), ("butter", 10), ("kochschinken", 30), ("gouda", 30), ("nudeln-gekocht", 250), ("rinderhack", 80), ("tomaten", 150), ("olivenoel", 10), ("banane", 120),
                            ("schokolade-vollmilch", 40), ("naturjoghurt", 150), ("broetchen", 60), ("ei", 58)])
        let bad = try day([("weissbrot", 80), ("marmelade", 40), ("butter", 20), ("doener", 380), ("cola", 500), ("pizza-margherita", 330), ("kartoffelchips", 80), ("bier", 500), ("gummibaerchen", 50)])
        let vegetarian = try day([("haferflocken", 60), ("naturjoghurt", 150), ("banane", 120), ("vollkornbrot", 100), ("hummus", 50), ("gurke", 100), ("linsen-gekocht", 180), ("reis-gekocht", 180), ("spinat", 150),
                                  ("paprika", 100), ("feta", 50), ("rapsoel", 15), ("mandeln", 25), ("orange", 160)])
        let meat = try day([("broetchen", 120), ("salami", 50), ("ei", 116), ("rindersteak", 250), ("pommes", 150), ("salat", 60), ("bratwurst", 120), ("mischbrot", 50), ("kartoffeln-gekocht", 200), ("bier", 330)])
        let little = try day([("naturjoghurt", 150), ("apfel", 150), ("mischbrot", 50), ("gouda", 30), ("gemuesesuppe", 350), ("banane", 120), ("haehnchenbrust", 100)])
        let greens = try day([("broetchen", 60), ("gouda", 30), ("butter", 10), ("apfel", 150), ("banane", 120), ("beeren", 125), ("nudeln-gekocht", 250), ("haehnchenbrust", 150), ("tomaten", 150), ("paprika", 150), ("brokkoli", 200),
                              ("mischbrot", 100), ("frischkaese", 30), ("naturjoghurt", 150), ("ei", 58)])
        let beers = try day([("mischbrot", 100), ("butter", 10), ("kochschinken", 30), ("gouda", 30), ("nudeln-gekocht", 250), ("rinderhack", 80), ("tomaten", 150), ("olivenoel", 10), ("banane", 120),
                             ("schokolade-vollmilch", 40), ("naturjoghurt", 150), ("broetchen", 60), ("ei", 58), ("bier", 1000)])
        for (value, expected) in [(good, 94.0), (fair, 58.9), (bad, 32.2), (vegetarian, 96.0), (meat, 25.6), (little, 58.0), (greens, 67.0), (beers, 47.5)] { #expect(abs(value - expected) < 0.051, "\(value) statt \(expected)") }
        #expect(good > fair && fair > meat)
    }

    @Test func grenzen() throws {
        for meals in try days() + [[]] { #expect((0...100).contains(score(meals).value)) }
        #expect(try score(try days()[3]).value < 34 && score(try days()[2]).value > 90)
        var all = try days()[2]; all += [try basic("kidneybohnen", 500), try basic("beeren", 900), try basic("lachs", 900), try basic("walnuesse", 200)]
        #expect(score(all).value <= 100)
        // Alle Abzüge zusammen kosten mehr als 50, der Score endet trotzdem bei 0.
        let worst = [try basic("salami", 500), try basic("rindersteak", 500), try basic("cola", 3000), try basic("gummibaerchen", 400), meal("Rotwein", Nutrients(kcal: 80, gaps: []), 1000)]
        #expect(score(worst).value == 0 && isNear(score(worst).parts.reduce(0) { $0 + $1.points }, -54))
        for part in score(worst).parts { #expect(abs(part.points) <= abs(part.factor.most) && (0...1).contains(part.fraction)) }
    }

    @Test func stufen() {
        #expect([0, 33, 33.4].allSatisfy { FoodScoreLevel($0) == .low } && [33.5, 34, 50, 66.4].allSatisfy { FoodScoreLevel($0) == .fair } && [66.5, 67, 100].allSatisfy { FoodScoreLevel($0) == .optimal })
        #expect(FoodScoreLevel.allCases.map(\.range) == ["unter 34", "34 bis 66", "ab 67"])
    }

    // MARK: Garantien

    /// Ganze Lebensmittel senken nie, Süßes hebt nie, egal was davor war.
    @Test func gutesSenktNieSuessesHebtNie() throws {
        for before in try days() + [[]] {
            let old = score(before).value, oldLimits = points(.salt, before) + points(.saturatedFat, before)
            for food in BasicFoods.all {
                let kind = try #require(FoodTable.kinds[food.id]), added = before + [MealEntry(date: at(lastDay, 22), slot: .dinner, food: food, grams: 200)], new = score(added).value
                switch kind {
                // Nur eigenes Salz und gesättigtes Fett darf kosten, etwa bei Brot und Nüssen.
                case .fruit, .driedFruit, .vegetables, .avocado, .legumes, .nuts, .grains, .oil, .fish, .fattyFish: #expect(new >= old + points(.salt, added) + points(.saturatedFat, added) - oldLimits - 1e-5, "\(food.name)")
                case .sugary, .sweetDrink: #expect(new <= old, "\(food.name)")
                default: break
                }
            }
        }
    }

    @Test func neutralesBringtNichts() throws {
        for id in ["haehnchenbrust", "putenbrust", "reis-gekocht", "kartoffeln-gekocht"] {
            let entry = try basic(id, 180), result = try #require(score([entry]).entries[entry.id])
            #expect(result.points == 0 && result.reason == .neutral && result.shownParts.isEmpty, "\(id)")
        }
        // Was in einen freien Bereich zählt, sagt es, statt „Zählt nicht zum Score“.
        for (id, grams, text) in [("ei", 180.0, "Gesättigte Fette heute noch im freien Bereich"), ("schokolade-vollmilch", 25, "Zucker heute noch im freien Bereich"), ("mischbrot", 100, "Salz heute noch im freien Bereich")] {
            let entry = try basic(id, grams), result = try #require(score([entry]).entries[entry.id])
            #expect(result.points == 0 && result.sign == .neutral && result.shownParts.isEmpty && result.reason?.text(isToday: true) == text, "\(id)")
        }
    }

    /// Vom Burger ist nur der Anteil an Fleisch bekannt, und der ist bis 50 g frei. Knapp über einer Grenze ist nichts mehr frei.
    @Test func freierBereichBeiGerichten() throws {
        let plain = Nutrients(kcal: 220, protein: 10, carbs: 20, fat: 5, gaps: []), salty = Nutrients(kcal: 100, salt: 4, gaps: [])
        for (name, grams) in [("Burger", 150.0), ("Spaghetti Bolognese", 300)] {
            let entry = MealEntry(date: at(lastDay, 12), food: Food(id: "x", name: name, per100g: plain), grams: grams), result = try #require(score([entry]).entries[entry.id])
            #expect(result.points == 0 && result.reason?.text(isToday: true) == "Rotes Fleisch heute noch im freien Bereich", "\(name)")
        }
        let first = MealEntry(date: at(lastDay, 8), food: Food(id: "a", name: "Reis", per100g: salty), grams: 100)
        let second = MealEntry(date: at(lastDay, 12), food: Food(id: "b", name: "Reis", per100g: salty), grams: 27)
        let result = try #require(score([first, second]).entries[second.id])
        #expect(result.points == 0 && result.reason == nil)
    }

    /// Nichts und wenig zu essen bringt nie Punkte, ein Tag mit wenig Einträgen bleibt nahe 50.
    @Test func wenigEssenBringtNichts() throws {
        #expect(score([]).value == 50 && score([]).shown == nil && score([]).parts.allSatisfy { $0.points == 0 })
        #expect(try abs(score([try basic("apfel", 50)]).value - 50) < 3 && abs(score([try basic("broetchen", 60), try basic("ei", 58)]).value - 50) < 3)
        // Von Gutem weniger zu essen, hebt den Score nie.
        let good = try days()[2]
        var last = 0.0
        for part in stride(from: 0, through: 1, by: 0.05) {
            let value = score(good.map { var m = $0; m.grams *= part; return m }).value
            // Rundherum Gutes kostet höchstens über sein Salz.
            #expect(value >= last - 0.8); last = max(last, value)
        }
    }

    /// Ein Ziel unter 1400 kcal macht nichts leichter und die Schwelle nicht niedriger.
    @Test func niedrigesZielGiltWie1400() throws {
        let meals = try days()[0], base = FoodScore(meals, goal: Nutrients(kcal: 1400))
        for kcal in [0, 800, -5, Double.nan] {
            let low = Nutrients(kcal: kcal), other = FoodScore(meals, goal: low)
            #expect(other.value == base.value && other.parts == base.parts && isNear(FoodScore.neededKcal(low), 1400.0 / 3))
        }
        #expect(isNear(FoodScore.neededKcal(goal), 800))
        var profile = adult; profile.kcalGoal = nil
        let missing = try #require(run(history(1), profile: profile, meals: meals).days[lastDay]?.nutrition)
        #expect(missing.goal.kcal >= 1400 && missing.scoreStanding.isFinite)
    }

    /// Ein Eintrag in Stücken bringt genau so viel wie am Stück.
    @Test func aufteilenAendertNichts() throws {
        for meals in try days() {
            let whole = score(meals)
            for count in [2, 5, 20] {
                let pieces = meals.flatMap { meal in (0..<count).map { MealEntry(date: meal.date.addingTimeInterval(Double($0) * 60), slot: .snack, food: meal.food, grams: meal.grams / Double(count)) } }
                #expect(isNear(score(pieces).value, whole.value) && Int(score(pieces).value.rounded()) == Int(whole.value.rounded()))
            }
        }
    }

    @Test func reihenfolgeAendertDenTagNicht() throws {
        for meals in try days() {
            let turned = zip(meals, meals.map(\.date).reversed()).map { meal, date in var m = meal; m.date = date; return m }
            #expect(score(turned).value == score(meals).value && score(Array(meals.reversed())).value == score(meals).value)
        }
    }

    // MARK: Schwelle

    /// Bei 2400 kcal Ziel ab 800 kcal, egal ob mit einem Eintrag oder mit mehreren. Die Punkte gibt es schon davor.
    @Test func erstAbEinemDrittel() throws {
        let rice = Nutrients(kcal: 240, gaps: [])
        #expect(score([meal("Reis", rice, 333)]).shown == nil && score([meal("Reis", rice, 1000.0 / 3)]).shown != nil)
        #expect(score([meal("Reis", rice, 200), meal("Reis", rice, 100)]).shown == nil && score([meal("Reis", rice, 200), meal("Reis", rice, 134)]).shown != nil)
        #expect(score([meal("Salz", Nutrients(kcal: 0, salt: 1, gaps: []), 500)]).shown == nil)
        let apple = try basic("apfel", 150), early = score([apple])
        #expect(early.shown == nil && early.entries[apple.id]?.points == 7)
    }

    /// Jeder Tag steht für sich: Ein Tag mit wenig Einträgen bekommt keinen Score statt eines schlechten und ändert die anderen nicht.
    @Test func jederTagFuerSich() throws {
        var p = adult; p.kcalGoal = 2400
        var full = try basic("haferflocken", 300); full.date = at(lastDay.adding(-1), 12)
        let days = run(history(5), profile: p, meals: [full, try basic("apfel", 150)]).days, today = try #require(days[lastDay]?.nutrition)
        #expect(days[lastDay.adding(-1)]?.nutrition?.qualityScore == 62 && today.qualityScore == nil && Array(today.mealPoints.values) == [7] && today.scoreStanding.rounded() == 57)
    }

    // MARK: Punkte je Eintrag

    @Test func punkteErgebenDenScore() throws {
        var p = adult; p.kcalGoal = 2400
        for meals in try days() {
            let report = try #require(run(history(5), profile: p, meals: meals).days[lastDay]?.nutrition), value = try #require(report.qualityScore)
            #expect(NutritionReport.scoreBase == 50 && 50 + report.mealPoints.values.reduce(0, +) == Int(value.rounded()) && report.mealPoints.count == meals.count)
            for part in report.parts {
                let changes = report.entries.values.flatMap(\.parts).filter { $0.factor == part.factor }.reduce(0) { $0 + $1.change }
                #expect(isNear(changes, part.points))
            }
        }
    }

    /// Was beim Eintragen als Veränderung erscheint, steht danach am Eintrag, auch vor der Schwelle.
    @Test func veraenderungStehtAmEintrag() throws {
        var p = adult; p.kcalGoal = 2400
        let day = [try basic("apfel", 150, at: 8), try basic("haferflocken", 250, at: 10), try basic("cola", 500, at: 12), try basic("haehnchenbrust", 200, at: 18)]
        for count in 1...4 {
            let before = run(history(5), profile: p, meals: Array(day.prefix(count - 1))).days[lastDay]?.nutrition, now = Array(day.prefix(count))
            let change = FoodScoreChange(from: before, meals: now, goal: goal)
            #expect(change.difference == score(now).entries[day[count - 1].id]?.points && (change.after == nil) == (count == 1))
        }
        #expect(FoodScoreChange(from: nil, meals: [day[2]], goal: goal).difference == -5)
    }

    /// Ist der Bestandteil voll, steht der Grund dabei.
    @Test func vollerBestandteilNenntDenGrund() throws {
        var p = adult; p.kcalGoal = 2400
        let first = try basic("apfel", 400, at: 8), second = try basic("banane", 120, at: 10)
        let entry = try #require(score([first, second]).entries[second.id]), part = try #require(entry.shownParts.first)
        #expect(entry.points == 0 && entry.reason == .full(.fruit) && part.wasFull && part.change == 0 && part.before == 8)
        #expect(entry.reason?.text(isToday: true) == "Obst für heute voll" && entry.reason?.text(isToday: false) == "Obst schon voll")
        // Auch neben etwas Salz, und beim Zucker geht es um den Abzug.
        let sweet = try basic("schokolade-vollmilch", 50, at: 13), afterGums = score([try basic("gummibaerchen", 300, at: 9), try basic("weissbrot", 310, at: 12), sweet]).entries[sweet.id]
        #expect(afterGums?.points == 0 && afterGums?.reason?.text(isToday: true) == "Abzug für Zucker heute schon voll")
        let more = try basic("cola", 330, at: 13), afterCola = score([try basic("cola", 1000, at: 9), more]).entries[more.id]
        #expect(afterCola?.points == 0 && afterCola?.reason?.text(isToday: true) == "Abzug für gesüßte Getränke heute schon voll")
        // Hähnchen hat kaum Salz und erwähnt es deshalb nicht.
        let chicken = try basic("haehnchenbrust", 150, at: 19), salty = score([meal("Weißbrot", Nutrients(kcal: 200, salt: 3, gaps: []), 400), chicken]).entries[chicken.id]
        #expect(salty?.reason == .neutral && salty?.shownParts.isEmpty == true)
        let report = run(history(5), profile: p, meals: [first]).days[lastDay]?.nutrition
        #expect(FoodScoreChange(from: report, meals: [first, second], goal: goal).reason == .full(.fruit))
        #expect(try FoodScoreChange(from: report, meals: [first, try basic("cola", 200, at: 10)], goal: goal).reason == nil)
    }

    @Test func amEndeDerSkala() throws {
        let day = try days()[2] + [try basic("lachs", 100, at: 20), try basic("kidneybohnen", 120, at: 20)]
        #expect(score(day).value == 100)
        let sum = FoodEntryScore(points: 0, standing: 100, parts: [FoodEntryPart(factor: .fruit, amount: 100, before: 0, after: 3, fractionBefore: 0, fraction: 0.3, isEstimated: false)], missing: [], basis: .table, lacksGroup: false)
        #expect(sum.reason == .edge(100))
        // Unten: Volle 51 Punkte Abzug sind mehr als 50. Dort ändern weder weiterer Zucker noch Obst die Zahl, und beide nennen die 0.
        let stew = meal("Zaubertopf Spezial", Nutrients(kcal: 700, fat: 70, saturatedFat: 60, salt: 12, gaps: []))
        let low = [try basic("salami", 200, at: 8), try basic("rindersteak", 300, at: 9), try basic("cola", 1000, at: 10), meal("Rotwein", Nutrients(kcal: 80, gaps: []), 800), stew]
        #expect(score(low).value == 0 && isNear(score(low).parts.reduce(0) { $0 + $1.points }, -51))
        let sweets = try basic("gummibaerchen", 300, at: 20), apple = try basic("apfel", 50, at: 21)
        for (before, entry, sign) in [(low, sweets, "−0"), (low + [sweets], apple, "+0")] {
            let result = try #require(score(before + [entry]).entries[entry.id])
            #expect(result.points == 0 && result.sign.text(0) == sign && result.reason == .edge(0) && result.reason?.text(isToday: true) == "Der Score steht schon bei 0")
        }
    }

    // MARK: Fehlende Angaben

    /// Fehlendes zählt nie als 0, der Bestandteil bekommt nur keine Punkte und sagt es.
    @Test func fehlendesIstNichtNull() throws {
        let chocolate = meal("Riegel", Nutrients(kcal: 500, protein: 5, carbs: 60, fat: 20, gaps: [.sugar, .saturatedFat, .salt]), 200), day = score([chocolate])
        for factor in [FoodFactor.sugar, .saturatedFat, .salt] {
            let part = try #require(day.parts.first { $0.factor == factor })
            #expect(part.points == 0 && part.isPartial && part.amountText == "keine Angabe")
        }
        #expect(day.entries[chocolate.id]?.missing == [.sugar, .saturatedFat, .salt] && day.entries[chocolate.id]?.reason == .missing(.sugar))
        #expect(FoodEntryScore.Reason.missing(.sugar).text(isToday: true) == "Zucker im Essen: keine Angabe")
        let known = meal("Riegel", Nutrients(kcal: 500, carbs: 60, sugar: 6, gaps: []), 100)
        #expect(score([chocolate, known]).parts.first { $0.factor == .sugar }?.amountText == "mindestens 6 g")
        let nuts = meal("Mandeln", Nutrients(kcal: 600, protein: 20, carbs: 6, fat: 50, gaps: [.saturatedFat]), 30)
        #expect(points(.saturatedFat, [nuts]) == 0 && points(.nuts, [nuts]) == 8 && score([nuts]).parts.first { $0.factor == .saturatedFat }?.amountText == "keine Angabe")
        // Eine angegebene 0 ist eine Angabe.
        #expect(score([meal("Limonade", Nutrients(kcal: 1, gaps: []), 500)]).parts.allSatisfy { !$0.isPartial })
    }

    @Test func unbekanntesBringtNichtsUndSagtEs() throws {
        let unknown = meal("Zaubertopf Spezial", Nutrients(kcal: 150, protein: 5, carbs: 10, fat: 5, gaps: []), 300), entry = try #require(score([unknown]).entries[unknown.id])
        #expect(entry.points == 0 && entry.reason == .noGroup && entry.basis == .unknown && entry.lacksGroup)
    }

    /// Trockenobst steht mit seiner echten Menge da, Hülsenfrüchte und Nüsse getrennt.
    @Test func echteMengen() throws {
        let day = try score([try basic("linsen-gekocht", 45), try basic("trockenfruechte", 20), try basic("apfel", 100), try basic("mandeln", 10)])
        func part(_ factor: FoodFactor) throws -> FoodScorePart { try #require(day.parts.first { $0.factor == factor }) }
        #expect(try part(.legumes).amountText == "45 g" && isNear(part(.legumes).points, 2.7) && part(.nuts).amountText == "10 g" && abs(part(.nuts).points - 6.2653) < 6e-4)
        #expect(try part(.fruit).amountText == "120 g" && abs(part(.fruit).points - 7.6448) < 6e-4)
    }

    /// In der Kurzmeldung steht nur ein Grund, der zum Vorzeichen passt.
    @Test func grundPasstZumVorzeichen() throws {
        var p = adult; p.kcalGoal = 2400
        func change(_ before: [MealEntry], _ added: [MealEntry]) -> FoodScoreChange {
            FoodScoreChange(from: run(history(5), profile: p, meals: before).days[lastDay]?.nutrition, meals: before + added, goal: goal)
        }
        // Tomaten bringen eine Spur, das Hähnchen daneben zählt nicht.
        let several = change([], [try basic("haehnchenbrust", 150), try basic("tomaten", 5)])
        #expect(several.difference == 0 && several.sign == .plus && several.reason == nil)
        // Obst ist voll, das Salz kostet eine Spur.
        let salty = meal("Brühe", Nutrients(kcal: 10, salt: 5.1, gaps: [])), banana = MealEntry(date: at(lastDay, 13), slot: .lunch, food: Food(name: "Banane", per100g: Nutrients(kcal: 90, salt: 0.2, gaps: [])), grams: 100)
        let mixed = change([try basic("apfel", 400, at: 8), salty], [banana])
        #expect(mixed.difference == 0 && mixed.sign == .minus && mixed.reason == nil)
        let plain = change([], [try basic("haehnchenbrust", 150)])
        #expect(plain.difference == 0 && plain.sign == .neutral && plain.reason == .neutral)
    }

    // MARK: Texte

    /// Bei 0 zeigt das Vorzeichen, wohin ein Bestandteil zählt. Vorher stand auch bei Zucker „+0“.
    @Test func vorzeichenDerBestandteile() {
        for factor in FoodFactor.allCases {
            let sign = factor.isGood ? 1.0 : -1
            #expect([0, 0.01, 0.04, 0.4, 5].map { factor.text(points: sign * $0) } == (factor.isGood ? ["+0", "+0", "+0", "+0,4", "+5"] : ["−0", "−0", "−0", "−0,4", "−5"]), "\(factor)")
            #expect(factor.spoken(points: sign * 0.04) == "0 Punkte, kann Punkte \(factor.isGood ? "bringen" : "kosten")" && factor.spoken(points: 0, isFull: true) == "0 Punkte", "\(factor)")
        }
        #expect(FoodFactor.fruit.spoken(points: 5.5) == "+5,5 Punkte" && FoodFactor.sugar.spoken(points: -10) == "−10 Punkte")
        for part in score([]).parts { #expect(part.factor.text(points: part.points) == (part.factor.isGood ? "+0" : "−0")) }
    }

    /// Ein Eintrag mit 0 Punkten zeigt seine Richtung, wenn er eine hat.
    @Test func vorzeichenDerEintraege() throws {
        var p = adult; p.kcalGoal = 2400
        func text(_ before: [MealEntry], _ last: MealEntry) throws -> String {
            let entry = try #require(score(before + [last]).entries[last.id]), report = run(history(5), profile: p, meals: before).days[lastDay]?.nutrition
            let change = FoodScoreChange(from: report, meals: before + [last], goal: goal)
            #expect(change.difference == entry.points && change.sign == entry.sign, "\(last.food.name)")
            return entry.sign.text(entry.points)
        }
        #expect(try text([], basic("haehnchenbrust", 150)) == "0" && text([], meal("Zaubertopf Spezial", Nutrients(kcal: 150, gaps: []), 300)) == "0")
        // Schon voll: Obst bleibt „+0“, Zucker „−0“.
        #expect(try text([basic("apfel", 400, at: 8)], basic("banane", 120, at: 10)) == "+0")
        #expect(try text([basic("cola", 1000, at: 9)], basic("cola", 330, at: 12)) == "−0")
        // Zu wenig für einen ganzen Punkt.
        #expect(try text([], basic("apfel", 5)) == "+0" && text([], basic("cola", 10)) == "−0")
        #expect(try text([], basic("banane", 120)) == "+6" && text([], basic("cola", 500)) == "−5")
        // Die genaue Wirkung geht vor: Ist Obst voll und kostet der Eintrag etwas, steht dort nie „+0“, und der Grund widerspricht nicht.
        func part(_ factor: FoodFactor, _ before: Double, _ after: Double) -> FoodEntryPart {
            FoodEntryPart(factor: factor, amount: 5, before: before, after: after, fractionBefore: 0, fraction: 1, isEstimated: false)
        }
        let mixed = FoodEntryScore(points: 0, standing: 50, parts: [part(.fruit, 8, 8), part(.sugar, 0, -0.3)], missing: [], basis: .table, lacksGroup: false)
        #expect(mixed.sign.text(0) == "−0" && mixed.reason == nil)
        // Zwei Spuren, die erst zusammen zu sehen sind, sind nicht „Zählt nicht zum Score“.
        #expect(FoodEntryScore(points: 0, standing: 50, parts: [part(.fruit, 0, 0.04), part(.oil, 0, 0.035)], missing: [], basis: .table, lacksGroup: false).reason == nil)
        #expect(FoodSign.minus.spoken(0) == "0 Punkte für den Essen-Score, zählt als Abzug" && FoodSign.neutral.spoken(3) == "3 Punkte für den Essen-Score")
    }

    @Test func texte() throws {
        let day = score([try basic("lachs", 25), try basic("apfel", 150)])
        func part(_ factor: FoodFactor) throws -> FoodScorePart { try #require(day.parts.first { $0.factor == factor }) }
        #expect(try part(.fish).amountText == "25 g" && part(.fruit).amountText == "150 g" && part(.sugar).rule.hasPrefix("Bis 60 g kostet Zucker nichts. Volle −3 Punkte ab 120 g."))
        #expect(try part(.salt).rule == "Bis 5 g kostet Salz nichts. Volle −3 Punkte ab 10 g." && part(.redMeat).rule.hasPrefix("Bis 50 g kostet rotes Fleisch nichts. Volle −7 Punkte ab 170 g") && part(.oil).rule.hasPrefix("Volle +3 Punkte ab 10 g") && part(.saturatedFat).rule.contains("ab 53,3 g"))
        #expect(FoodFactor.sweetDrinks.text(amount: 330) == "330 ml")
        #expect(day.parts.first?.factor == .fruit && day.parts.count == FoodFactor.allCases.count)
    }

    /// Hinter dem „i“: höchstens drei Sätze mit Quelle und Jahr, ohne eine Ursache zu behaupten.
    @Test func hintergrund() {
        for factor in FoodFactor.allCases {
            let text = factor.background.joined(separator: " ")
            #expect(factor.background.count <= 3 && factor.background.allSatisfy { $0.hasSuffix(".") } && !text.contains("–") && !text.contains("—"), "\(text)")
            #expect(factor.basis.sources.allSatisfy { text.contains($0.name) && $0.address.hasPrefix("https://") }, "\(text)")
        }
        #expect(FoodFactor.grains.background.first == "90 g Vollkorn am Tag hängen in Beobachtungsstudien mit einer niedrigeren Sterblichkeit zusammen, eine Ursache belegt das nicht.")
        #expect(FoodFactor.sugar.background.first == "Die WHO empfiehlt höchstens 10 % der Kalorien aus zugesetztem Zucker, eine sichere Kurve zur Sterblichkeit gibt es dafür nicht.")
        #expect(FoodFactor.salt.background.first?.hasPrefix("Die WHO empfiehlt höchstens 5 g Salz am Tag") == true)
        #expect(Set(FoodSource.all.flatMap(\.factors)) == Set(FoodFactor.allCases) && FoodSource.all.count == 20)
        #expect(FoodFactor.fruit.background[1] == "Die Quellen sind Schwingshackl 2017 und Aune 2017, WHO 2023 empfiehlt das ausdrücklich.")
    }
}
