import Foundation
import Testing
@testable import LichtstandKit

@Suite struct EssenScoreTests {
    private let goal = Nutrients(kcal: 2400, protein: 128, carbs: 292, fat: 80, fiber: 30, sugar: 108, saturatedFat: 27, salt: 6)
    private func meal(_ values: Nutrients, _ grams: Double = 100) -> MealEntry { MealEntry(date: at(lastDay, 12), slot: .lunch, food: Food(name: "Test", per100g: values), grams: grams) }
    private func basic(_ id: String, _ grams: Double) throws -> MealEntry { MealEntry(date: at(lastDay, 12), slot: .lunch, food: try #require(BasicFoods.all.first { $0.id == "basic-" + id }), grams: grams) }
    private func score(_ meals: [MealEntry]) -> FoodScore? { FoodScore(meals, goal: goal) }
    /// Je 100 g ein Zehntel des Tagesziels, jeder Nährwert genau im Verhältnis `ratio` zum Ziel.
    private func even(_ ratio: Double, gaps: [Nutrients.Extra] = []) -> Nutrients {
        func value(_ extra: Nutrients.Extra) -> Double { gaps.contains(extra) ? 0 : goal[keyPath: extra.path] / 10 * ratio }
        return Nutrients(kcal: 240, protein: 12.8 * ratio, carbs: 20, fat: 5, fiber: value(.fiber), sugar: value(.sugar), saturatedFat: value(.saturatedFat), salt: value(.salt), gaps: gaps)
    }
    private func days() throws -> [[MealEntry]] {
        [
            [try basic("haferflocken", 90), try basic("banane", 120), try basic("haehnchenbrust", 180), try basic("reis-gekocht", 250)],
            [try basic("cola", 500), try basic("pizza-margherita", 400), try basic("schokolade-vollmilch", 100)],
            [try basic("butter", 60), try basic("honig", 80)],
            [try basic("salami", 200), try basic("apfel", 300)],
        ]
    }

    /// Von Hand: Verhältnis 1 gibt 100 (Protein, Ballaststoffe) und 80 (Obergrenzen), also 90. Dazu 40 % vom Ziel = 50 Punkte für die Menge: 0,8 × 90 + 0,2 × 50.
    @Test func vonHandGerechnet() throws {
        let day = try #require(score([meal(even(1), 400)]))
        #expect(abs(day.value - 82) < 1e-9); #expect(abs(day.parts.map(\.weight).reduce(0, +) - 1) < 1e-9)
    }

    @Test func erstAbEinemZehntel() {
        #expect(score([]) == nil && score([meal(even(1), 99)]) == nil && score([meal(even(1), 100)]) != nil)
        #expect(score([meal(Nutrients(kcal: 0, salt: 1, gaps: []), 500)]) == nil)
    }

    /// Weniger vom Gleichen ist nie besser, mehr nie schlechter.
    @Test func wenigerEssenVerbessertNie() throws {
        for day in try days() + [[meal(even(2), 1000)], [meal(even(0.3), 1000)]] {
            var last = -1.0
            for part in stride(from: 0.05, through: 3, by: 0.05) {
                guard let value = score(day.map { var m = $0; m.grams *= part; return m })?.value else { continue }
                #expect(value >= last - 1e-9); last = value
            }
            #expect(last >= 0)
        }
    }

    /// Ein sehr niedriges eigenes Ziel macht aus wenig Essen kein genug.
    @Test func niedrigesZielGiltNichtAlsGenug() throws {
        var low = goal; low.kcal = 800
        let supply = try #require(FoodScore([meal(even(1), 300)], goal: low)?.parts.first { $0.id == "supply" })
        #expect(abs(supply.points - 720 / 1400 / 0.8 * 100) < 1e-9)
    }

    @Test func punkteErgebenDenScore() throws {
        for meals in try days() {
            let day = try #require(score(meals))
            #expect(abs(FoodScore.base + day.points.values.reduce(0, +) - day.value) < 1e-9 && day.points.count == meals.count)
            #expect((0...100).contains(day.value))
        }
        var p = adult; p.kcalGoal = 2400
        for meals in try days() {
            let report = try #require(run(history(5), profile: p, meals: meals).days[lastDay]?.nutrition), value = try #require(report.qualityScore)
            #expect(NutritionReport.scoreBase + report.wholePoints(meals).values.reduce(0, +) == Int(value.rounded()))
        }
    }

    @Test func gutesHebtSuessesSenkt() throws {
        let oats = try basic("haferflocken", 90), beans = try basic("kidneybohnen", 200), cola = try basic("cola", 500), apple = try basic("apfel", 200)
        let day = try #require(score([oats, beans, cola, apple])), points = day.points
        #expect(points[oats.id]! > 5 && points[beans.id]! > 5 && points[apple.id]! > 0 && points[cola.id]! < 0)
        #expect(day.value < score([oats, beans, apple])!.value)
        let good = try #require(score([try basic("haferflocken", 300)])), sweet = try #require(score([cola, try basic("schokolade-vollmilch", 100)]))
        #expect(good.value > 85 && sweet.value < 45)
    }

    // MARK: Fehlende Angaben (Issue 10)

    /// Nur ein Zehntel der Kalorien nennt Salz: Dann gibt es keine 100 Punkte dafür, der Teil entfällt.
    @Test func wenigeAngabenZaehlenNicht() throws {
        let day = try #require(score([meal(even(1), 100), meal(even(1, gaps: [.salt]), 900)]))
        #expect(!day.parts.contains { $0.id == "salt" } && day.parts.count == 5)
        #expect(abs(day.parts.map(\.weight).reduce(0, +) - 1) < 1e-9)
    }

    /// Ab der Hälfte zählt nur der Teil mit Angabe: Das Ergebnis ist dasselbe, als stünde überall der gleiche Anteil.
    @Test func fehlendesIstNichtNull() throws {
        let full = try #require(score([meal(even(0.6), 1000)])), part = try #require(score([meal(even(0.6), 500), meal(even(0.6, gaps: [.fiber, .salt]), 500)]))
        for id in ["fiber", "salt"] {
            let a = try #require(full.parts.first { $0.id == id }), b = try #require(part.parts.first { $0.id == id })
            #expect(abs(a.points - b.points) < 1e-9 && b.comparison?.contains("angegeben für 50 % der Kalorien") == true && a.comparison?.contains("angegeben") == false)
        }
        #expect(abs(full.value - part.value) < 1e-9)
    }

    @Test func nirgendsAngegeben() {
        #expect(score([meal(Nutrients(kcal: 240, protein: 8, carbs: 12, fat: 2), 400)]) == nil)
        // Nur Kalorien: Auch das Protein ist dann unbekannt.
        #expect(score([meal(Nutrients(kcal: 240, gaps: Nutrients.Extra.allCases), 400)]) == nil)
        #expect(score([meal(Nutrients(kcal: 240, sugar: 3, gaps: [.fiber, .saturatedFat, .salt]), 400)]) == nil)
    }

    /// Eine angegebene 0 ist eine Angabe, bei älteren Einträgen ohne `gaps` heißt sie weiter „fehlt“.
    @Test func angegebeneNullZaehlt() throws {
        let stated = try #require(score([meal(Nutrients(kcal: 240, protein: 20, carbs: 10, fat: 5, gaps: []), 400)]))
        #expect(stated.parts.first { $0.id == "sugar" }?.points == 100 && stated.parts.first { $0.id == "fiber" }?.points == 0)
    }

    // MARK: Schloss und ganze Punkte

    @Test func schlossNachDreiTagen() {
        func lock(_ offsets: [Int]) -> FoodScoreLock {
            FoodScoreLock(offsets.map { MealEntry(date: at(lastDay.adding(-$0), 12), slot: .lunch, food: BasicFoods.all[0], grams: 50) }, calendar: berlin)
        }
        #expect(lock([]).missing == 3 && lock([0, 0, 0]).missing == 2 && lock([0, 1]).missing == 1 && !lock([0, 1]).isOpen)
        #expect(lock([0, 4, 20]).isOpen && lock([0, 1, 2, 3, 4]).isOpen)
    }

    @Test func ganzePunkteMitVorzeichen() {
        #expect(WholeShares.signed([1.6, -2.3, 0.4], total: 0).reduce(0, +) == 0); #expect(WholeShares.signed([-1.5, -1.5], total: -3) == [-1, -2])
        #expect(WholeShares.signed([], total: 0).isEmpty); #expect(WholeShares.signed([4.9], total: 5) == [5])
    }
}
