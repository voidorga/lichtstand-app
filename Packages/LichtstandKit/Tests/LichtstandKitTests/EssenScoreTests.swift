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

    /// Von Hand: 50 g Haferflocken sind 186 von 330 kcal Vollkorn, 150 g Apfel sind 150 von 375 g Obst, 330 g Cola 34,98 g Zucker (30 g sind voll).
    @Test func vonHandGerechnet() throws {
        #expect(try isNear(points(.grains, [try basic("haferflocken", 50)]), 186.0 / 33) && isNear(points(.fruit, [try basic("apfel", 150)]), 4))
        #expect(try points(.sugar, [try basic("cola", 330)]) == -10 && isNear(points(.sugar, [try basic("cola", 150)]), -5.3))
        #expect(try isNear(score([try basic("haferflocken", 50), try basic("apfel", 150), try basic("cola", 150)]).value, 50 + 186.0 / 33 + 4 - 5.3))
        // Salz: 2,4 g frei, 4,8 g sind halb zwischen 3,8 und 5,8.
        let bread = Nutrients(kcal: 200, salt: 1.2, gaps: [])
        #expect(points(.salt, [meal("Weißbrot", bread, 200)]) == 0 && isNear(points(.salt, [meal("Weißbrot", bread, 400)]), -2.5) && points(.salt, [meal("Weißbrot", bread, 900)]) == -5)
        // Avocado zählt zu Obst und Ölen: 12,6 g ungesättigt von 2400 × 20 % ÷ 9.
        #expect(try isNear(points(.oils, [try basic("avocado", 100)]), 12.6 / (480.0 / 9) * 10) && isNear(points(.fruit, [try basic("avocado", 100)]), 100.0 / 37.5))
        #expect(try points(.omega3, [try basic("lachs", 125)]) == 10 && isNear(points(.nuts, [try basic("linsen-gekocht", 45)]), 5) && isNear(points(.nuts, [try basic("mandeln", 15)]), 5))
        #expect(try isNear(points(.redMeat, [try basic("rindersteak", 35)]), -2.5) && isNear(points(.processed, [try basic("kochschinken", 30)]), -4))
        #expect(isNear(points(.alcohol, [meal("Pils", Nutrients(kcal: 42, gaps: []), 330)]), -132.0 / 14) && points(.alcohol, [meal("Bier alkoholfrei", Nutrients(kcal: 25, gaps: []), 500)]) == 0)
    }

    @Test func grenzen() throws {
        for meals in try days() + [[]] { #expect((0...100).contains(score(meals).value)) }
        #expect(try score(try days()[3]).value < 34 && score(try days()[2]).value > 90)
        var all = try days()[2]; all += [try basic("kidneybohnen", 500), try basic("beeren", 900), try basic("lachs", 900), try basic("walnuesse", 200)]
        #expect(score(all).value <= 100)
        let worst = [try basic("salami", 500), try basic("rindersteak", 500), try basic("cola", 3000), meal("Rotwein", Nutrients(kcal: 80, gaps: []), 1000)]
        #expect(isNear(score(worst).value, 10))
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
            let old = score(before).value, oldSalt = points(.salt, before)
            for food in BasicFoods.all {
                let kind = try #require(FoodTable.kinds[food.id]), added = before + [MealEntry(date: at(lastDay, 22), slot: .dinner, food: food, grams: 200)], new = score(added).value
                switch kind {
                // Nur das eigene Salz darf kosten, etwa bei Brot.
                case .fruit, .driedFruit, .vegetables, .avocado, .legumes, .nuts, .grains, .oil: #expect(new >= old + points(.salt, added) - oldSalt - 1e-5, "\(food.name)")
                case .sugary: #expect(new <= old, "\(food.name)")
                default: break
                }
            }
        }
    }

    @Test func neutralesBringtNichts() throws {
        for id in ["haehnchenbrust", "putenbrust", "reis-gekocht", "kartoffeln-gekocht", "ei"] {
            let entry = try basic(id, 180), result = try #require(score([entry]).entries[entry.id])
            #expect(result.points == 0 && result.reason == .neutral && result.shownParts.isEmpty, "\(id)")
        }
    }

    /// Nichts und wenig zu essen bringt nie Punkte, ein Tag mit wenig Einträgen bleibt nahe 50.
    @Test func wenigEssenBringtNichts() throws {
        #expect(score([]).value == 50 && score([]).shown == nil && score([]).parts.allSatisfy { $0.points == 0 })
        #expect(try abs(score([try basic("apfel", 100)]).value - 50) < 3 && abs(score([try basic("broetchen", 60), try basic("ei", 58)]).value - 50) < 3)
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
        #expect(early.shown == nil && early.entries[apple.id]?.points == 4)
    }

    /// Jeder Tag steht für sich: Ein Tag mit wenig Einträgen bekommt keinen Score statt eines schlechten und ändert die anderen nicht.
    @Test func jederTagFuerSich() throws {
        var p = adult; p.kcalGoal = 2400
        var full = try basic("haferflocken", 300); full.date = at(lastDay.adding(-1), 12)
        let days = run(history(5), profile: p, meals: [full, try basic("apfel", 150)]).days, today = try #require(days[lastDay]?.nutrition)
        #expect(days[lastDay.adding(-1)]?.nutrition?.qualityScore == 60 && today.qualityScore == nil && Array(today.mealPoints.values) == [4] && today.scoreStanding == 54)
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
        #expect(FoodScoreChange(from: nil, meals: [day[2]], goal: goal).difference == -10)
    }

    /// Ist der Bestandteil voll, steht der Grund dabei.
    @Test func vollerBestandteilNenntDenGrund() throws {
        var p = adult; p.kcalGoal = 2400
        let first = try basic("apfel", 400, at: 8), second = try basic("banane", 120, at: 10)
        let entry = try #require(score([first, second]).entries[second.id]), part = try #require(entry.shownParts.first)
        #expect(entry.points == 0 && entry.reason == .full(.fruit) && part.wasFull && part.change == 0 && part.before == 10)
        #expect(entry.reason?.text(isToday: true) == "Obst für heute voll" && entry.reason?.text(isToday: false) == "Obst schon voll")
        // Auch neben etwas Salz, und beim Zucker geht es um den Abzug.
        let sweet = try basic("schokolade-vollmilch", 50, at: 13), afterCola = score([try basic("cola", 500, at: 9), try basic("weissbrot", 310, at: 12), sweet]).entries[sweet.id]
        #expect(afterCola?.points == 0 && afterCola?.reason?.text(isToday: true) == "Abzug für Zucker heute schon voll")
        // Hähnchen hat kaum Salz und erwähnt es deshalb nicht.
        let chicken = try basic("haehnchenbrust", 150, at: 19), salty = score([meal("Weißbrot", Nutrients(kcal: 200, salt: 3, gaps: []), 300), chicken]).entries[chicken.id]
        #expect(salty?.reason == .neutral && salty?.shownParts.isEmpty == true)
        let report = run(history(5), profile: p, meals: [first]).days[lastDay]?.nutrition
        #expect(FoodScoreChange(from: report, meals: [first, second], goal: goal).reason == .full(.fruit))
        #expect(try FoodScoreChange(from: report, meals: [first, try basic("cola", 200, at: 10)], goal: goal).reason == nil)
    }

    @Test func amEndeDerSkala() throws {
        let day = try days()[2] + [try basic("rapsoel", 50, at: 20), try basic("spinat", 100, at: 20), try basic("haferflocken", 60, at: 20)]
        #expect(score(day).value == 100 || score(day).value > 95)
        let sum = FoodEntryScore(points: 0, parts: [FoodEntryPart(factor: .fruit, amount: 100, before: 0, after: 3, fractionBefore: 0, fraction: 0.3, isEstimated: false)], missing: [], basis: .table, lacksGroup: false)
        #expect(sum.reason == .edge(100))
    }

    // MARK: Fehlende Angaben

    /// Fehlendes zählt nie als 0, der Bestandteil bekommt nur keine Punkte und sagt es.
    @Test func fehlendesIstNichtNull() throws {
        let chocolate = meal("Riegel", Nutrients(kcal: 500, protein: 5, carbs: 60, fat: 20, gaps: [.sugar, .saturatedFat, .salt]), 200), day = score([chocolate])
        for factor in [FoodFactor.sugar, .salt] {
            let part = try #require(day.parts.first { $0.factor == factor })
            #expect(part.points == 0 && part.isPartial && part.amountText == "keine Angabe")
        }
        #expect(day.entries[chocolate.id]?.missing == [.sugar, .salt] && day.entries[chocolate.id]?.reason == .missing(.sugar))
        #expect(FoodEntryScore.Reason.missing(.sugar).text(isToday: true) == "Zugesetzter Zucker: keine Angabe")
        let known = meal("Riegel", Nutrients(kcal: 500, carbs: 60, sugar: 6, gaps: []), 100)
        #expect(score([chocolate, known]).parts.first { $0.factor == .sugar }?.amountText == "mindestens 6 g")
        let nuts = meal("Mandeln", Nutrients(kcal: 600, protein: 20, carbs: 6, fat: 50, gaps: [.saturatedFat]), 30)
        #expect(points(.oils, [nuts]) == 0 && points(.nuts, [nuts]) == 10 && score([nuts]).parts.first { $0.factor == .oils }?.isPartial == true)
        // Eine angegebene 0 ist eine Angabe.
        #expect(score([meal("Limonade", Nutrients(kcal: 1, gaps: []), 500)]).parts.allSatisfy { !$0.isPartial })
    }

    @Test func unbekanntesBringtNichtsUndSagtEs() throws {
        let unknown = meal("Zaubertopf Spezial", Nutrients(kcal: 150, protein: 5, carbs: 10, fat: 5, gaps: []), 300), entry = try #require(score([unknown]).entries[unknown.id])
        #expect(entry.points == 0 && entry.reason == .noGroup && entry.basis == .unknown && entry.lacksGroup)
    }

    /// Hülsenfrüchte und Trockenobst stehen mit ihrer echten Menge da.
    @Test func echteMengen() throws {
        let day = try score([try basic("linsen-gekocht", 45), try basic("trockenfruechte", 40), try basic("apfel", 100)])
        func part(_ factor: FoodFactor) throws -> FoodScorePart { try #require(day.parts.first { $0.factor == factor }) }
        #expect(try part(.nuts).amountText == "45 g" && isNear(part(.nuts).points, 5))
        #expect(try part(.fruit).amountText == "140 g" && isNear(part(.fruit).points, 260.0 / 37.5))
    }

    /// In der Kurzmeldung steht nur ein Grund, der zum Vorzeichen passt.
    @Test func grundPasstZumVorzeichen() throws {
        var p = adult; p.kcalGoal = 2400
        func change(_ before: [MealEntry], _ added: [MealEntry]) -> FoodScoreChange {
            FoodScoreChange(from: run(history(5), profile: p, meals: before).days[lastDay]?.nutrition, meals: before + added, goal: goal)
        }
        // Tomaten bringen eine Spur, das Hähnchen daneben zählt nicht.
        let several = change([], [try basic("haehnchenbrust", 150), try basic("tomaten", 15)])
        #expect(several.difference == 0 && several.sign == .plus && several.reason == nil)
        // Obst ist voll, das Salz kostet eine Spur.
        let salty = meal("Brühe", Nutrients(kcal: 10, salt: 4.5, gaps: [])), banana = MealEntry(date: at(lastDay, 13), slot: .lunch, food: Food(name: "Banane", per100g: Nutrients(kcal: 90, salt: 0.2, gaps: [])), grams: 100)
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
        #expect(try text([basic("cola", 500, at: 9)], basic("cola", 330, at: 12)) == "−0")
        // Zu wenig für einen ganzen Punkt.
        #expect(try text([], basic("apfel", 10)) == "+0" && text([], basic("cola", 5)) == "−0")
        #expect(try text([], basic("banane", 120)) == "+3" && text([], basic("cola", 500)) == "−10")
        // Die genaue Wirkung geht vor: Ist Obst voll und kostet der Eintrag etwas, steht dort nie „+0“, und der Grund widerspricht nicht.
        func part(_ factor: FoodFactor, _ before: Double, _ after: Double) -> FoodEntryPart {
            FoodEntryPart(factor: factor, amount: 5, before: before, after: after, fractionBefore: 0, fraction: 1, isEstimated: false)
        }
        let mixed = FoodEntryScore(points: 0, parts: [part(.fruit, 10, 10), part(.sugar, 0, -0.3)], missing: [], basis: .table, lacksGroup: false)
        #expect(mixed.sign.text(0) == "−0" && mixed.reason == nil)
        // Cola bei vollem Score kostet nichts Sichtbares, der Score steht dann bei 100.
        #expect(FoodEntryScore(points: 0, parts: [part(.sugar, 0, -10)], missing: [], basis: .table, lacksGroup: false).reason == .edge(100))
        // Zwei Spuren, die erst zusammen zu sehen sind, sind nicht „Zählt nicht zum Score“.
        #expect(FoodEntryScore(points: 0, parts: [part(.fruit, 0, 0.04), part(.oils, 0, 0.035)], missing: [], basis: .table, lacksGroup: false).reason == nil)
        #expect(FoodSign.minus.spoken(0) == "0 Punkte für den Essen-Score, zählt als Abzug" && FoodSign.neutral.spoken(3) == "3 Punkte für den Essen-Score")
    }

    @Test func texte() throws {
        let day = score([try basic("lachs", 25), try basic("apfel", 150)])
        func part(_ factor: FoodFactor) throws -> FoodScorePart { try #require(day.parts.first { $0.factor == factor }) }
        #expect(try part(.omega3).amountText == "450 mg" && part(.fruit).amountText == "150 g" && part(.sugar).rule.hasPrefix("Volle −10 Punkte ab 30 g."))
        #expect(try part(.salt).rule == "Bis 3,8 g kostet Salz nichts. Volle −5 Punkte ab 5,8 g." && part(.oils).rule.contains("ab 53 g"))
        #expect(day.parts.first?.factor == .omega3 && day.parts.count == FoodFactor.allCases.count)
    }
}
