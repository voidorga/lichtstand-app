import Foundation
import Testing
@testable import LichtstandKit

/// Kalorienziel in Schritten und „Jeden Tag anpassen“. Die Person aus dem Entwurf: 30 Jahre, männlich, 180 cm, 80 kg.
@Suite struct TageszielTests {
    private var person: UserProfile { var p = adult; p.activity = .light; return p }

    private func plan(_ profile: UserProfile, weight: Double? = 80, age: Double? = 30, active: [Double] = [], resting: [Double] = [], steps: [Double] = []) -> GoalPlan {
        GoalPlan(profile: profile, context: .init(weight: weight, active: active, resting: resting, steps: steps, age: age, previousCaffeine: []))
    }
    /// 2.660 kcal, davon 880 aktiv.
    private var measured: GoalPlan { plan(person, active: [880, 880, 880], resting: [1780, 1780, 1780]) }
    private func numbers(_ n: Nutrients) -> [Double] { [n.kcal, n.protein, n.carbs, n.fat] }
    private func suggest(_ profile: UserProfile, _ records: [DayKey: DayRecord]) -> GoalSuggestion {
        GoalSuggestion(profile: profile, records: records, now: at(lastDay, 22), calendar: berlin)
    }
    private func addsUp(_ plan: GoalPlan) -> Bool { (plan.basal ?? 0) + (plan.movement ?? 0) + plan.correction == plan.goal.kcal }

    // MARK: Schritte der Rechnung

    /// 10 × 80 + 6,25 × 180 − 5 × 30 + 5 = 1.780, mal 1,45 = 2.581.
    @Test func ohneAppleHealth() {
        let p = plan(person)
        #expect(p.source == .estimated && p.basal == 1780 && p.movement == 800 && p.correction == 0)
        #expect(numbers(p.goal) == [2580, 128, 324, 86])
        #expect(p.basalInputs == [.age(30), .sex(.male), .height(180), .weight(80)] && p.movementInputs == [.activity(.light)])
        #expect(p.inputs == [.age(30), .sex(.male), .height(180), .weight(80), .activity(.light)])
    }

    /// 2.150 Schritte über den 6.250 der Stufe: 1,6 km × 80 kg × 0,5 = 64 kcal.
    @Test func schritteHebenDieStufe() {
        let p = plan(person, steps: [8400, 8400, 8400])
        #expect(p.goal.kcal == 2650 && p.movement == 870 && p.movementInputs == [.activity(.light), .steps(8400)])
    }
    @Test func schritteZaehlenErstAbDreiTagenUndSenkenNie() {
        for steps in [[8400, 8400], [6250, 6250, 6250], [1000, 1000, 1000]] as [[Double]] {
            let p = plan(person, steps: steps)
            #expect(p.goal.kcal == 2580 && p.movementInputs == [.activity(.light)])
        }
        var open = person; open.activity = nil
        #expect(plan(open, steps: [9000, 9000, 9000]).goal.kcal == 2670 && plan(open, steps: [9000, 9000, 9000]).movementInputs.isEmpty)
    }

    /// Der gemessene Verbrauch geht vor, dann zählen weder Stufe noch Schritte und stehen auch nicht da.
    @Test func gemessenGehtVor() {
        let p = plan(person, active: [880, 880, 880], resting: [1780, 1780, 1780], steps: [8400, 8400, 8400])
        #expect(p.source == .measured && p.basal == 1780 && p.movement == 880 && numbers(p.goal) == [2660, 128, 337, 89])
        #expect(p.movementInputs == [.burned(days: 3)] && !p.inputs.contains(.activity(.light)) && !p.inputs.contains(.steps(8400)))
        #expect(plan(person, active: [880, 880], resting: [1780, 1780]).source == .estimated)
    }

    @Test func gemessenOhneAngaben() {
        let open = plan(UserProfile(), weight: nil, age: nil, active: [600, 600, 600], resting: [1500, 1500, 1500])
        #expect(open.basal == 1500 && open.movement == 600 && open.inputs == [.burned(days: 3)])
        // Weniger gemessen, als der Grundbedarf aus den Angaben wäre: Dann zählt der gemessene, Bewegung ist nie negativ.
        let low = plan(person, active: [100, 100, 100], resting: [1500, 1500, 1500])
        #expect(low.basal == 1500 && low.movement == 100 && low.basalInputs == [.burned(days: 3)])
    }

    @Test func stufenSteigen() {
        let kcal = ActivityLevel.allCases.map { level -> Double in var p = adult; p.activity = level; return plan(p).goal.kcal }
        #expect(kcal == [2310, 2580, 2940, 3380])
    }

    /// Fehlt eine Angabe, gibt es keine Teile, und genannt wird nur, was wirklich zählte.
    @Test func fehlendeAngaben() {
        var noHeight = person; noHeight.heightCm = nil
        for p in [plan(person, weight: nil), plan(person, age: nil), plan(noHeight)] {
            #expect(p.source == .reference && p.goal.kcal == 2500 && p.basal == nil && p.movement == nil && p.usualMovement == nil)
            #expect(!p.inputs.contains(.activity(.light)) && p.goalInputs == [.sex(.male)])
        }
        let empty = plan(UserProfile(), weight: nil, age: nil)
        #expect(numbers(empty.goal) == [2250, 115, 279, 75] && empty.inputs.isEmpty)
        var open = person; open.sex = .unspecified
        #expect(plan(open).basalInputs == [.age(30), .height(180), .weight(80)])
        #expect(plan(person, weight: nil).proteinInputs == [.height(180)])
    }

    @Test func zielgewichtUndGrenze() {
        var lose = person; lose.weightGoalKg = 75
        let less = plan(lose, active: [880, 880, 880], resting: [1780, 1780, 1780])
        #expect(numbers(less.goal) == [2360, 128, 284, 79] && less.correction == -300 && less.goalInputs == [.weightGoal(75), .weight(80)] && addsUp(less))
        lose.weightGoalKg = 79
        #expect(plan(lose).correction == 0 && plan(lose).goalInputs.isEmpty)
        var small = UserProfile(); small.sex = .female; small.heightCm = 150; small.activity = .sitting
        let low = plan(small, weight: 45, age: 80)
        #expect(low.goal.kcal == 1400 && low.basal == 830 && low.movement == 240 && low.correction == 330 && addsUp(low))
    }

    @Test func eigenesZielHatKeineTeile() {
        var own = person; own.kcalGoal = 2455; own.weightGoalKg = 70
        let p = plan(own)
        #expect(p.source == .own && p.goal.kcal == 2455 && p.basal == nil && p.movement == nil && p.correction == 0 && p.inputs == [.weight(80)])
    }

    // MARK: 14 Tage

    @Test func hoechstensVierzehnTage() {
        #expect(suggest(person, history(16) { if $0 == 15 { $1.activeKcal = 5000 } }).plan.goal.kcal == 2500)
        let edge = suggest(person, history(16) { if $0 == 14 { $1.activeKcal = 2000 } }).plan
        #expect(edge.goal.kcal == 2600 && edge.movementInputs == [.burned(days: 14)])
    }
    /// Heute zählt nicht zum üblichen Tag, und ein Tag mit zu wenig Verbrauch auch nicht.
    @Test func wenigDaten() {
        #expect(suggest(person, history(4)).plan.source == .measured && suggest(person, history(3)).plan.source == .reference)
        #expect(suggest(person, history(4) { if $0 == 2 { $1.activeKcal = 100; $1.basalKcal = 899 } }).plan.source == .reference)
        #expect(suggest(person, history(4) { if $0 == 2 { $1.activeKcal = 100; $1.basalKcal = 900 } }).plan.source == .measured)
    }

    // MARK: Jeden Tag anpassen

    private func today(_ plan: GoalPlan, _ active: Double?, at hours: Double, resting: Double? = 1500) -> Nutrients { plan.goal(for: .init(active: active, resting: resting, hours: hours)) }
    private func done(_ plan: GoalPlan, _ active: Double, resting: Double? = 1780) -> Nutrients { plan.goal(for: .init(active: active, resting: resting, hours: 24, isOver: true)) }

    /// Um 10 Uhr ist ein Viertel des Tages von 6 bis 22 Uhr vorbei, üblich wären 220 kcal.
    @Test func mehrBewegungHebtSofort() {
        #expect(numbers(today(measured, 340, at: 10)) == [2780, 128, 358, 93])
        #expect(today(measured, 220, at: 10) == measured.goal)
    }
    @Test func senkenErstAmAbendUndNurDeutlich() {
        #expect(today(measured, 0, at: 10) == measured.goal && today(measured, 100, at: 19.99) == measured.goal)
        // Um 20 Uhr wären 770 kcal üblich, drei Viertel davon sind 577,5.
        #expect(today(measured, 578, at: 20) == measured.goal && today(measured, 577, at: 20).kcal == 2470)
        #expect(done(measured, 660) == measured.goal && done(measured, 659).kcal == 2440)
    }
    @Test func hoechstensEinFuenftel() {
        #expect(done(measured, 1410).kcal == 3190 && done(measured, 9000).kcal == 3190)
        #expect(done(measured, 0).kcal == 2130 && done(measured, 350).kcal == 2130 && done(measured, 360).kcal == 2140)
        #expect(done(measured, 9000).kcal <= 2660 * 1.2 && done(measured, 0).kcal >= 2660 * 0.8)
    }
    @Test func nieUnter1400() {
        var own = person; own.kcalGoal = 1500
        let p = plan(own, active: [880, 880, 880], resting: [1780, 1780, 1780])
        #expect(done(p, 0).kcal == 1400)
        own.kcalGoal = 1200
        #expect(done(plan(own, active: [880, 880, 880], resting: [1780, 1780, 1780]), 880).kcal == 1400)
    }
    @Test func nurKohlenhydrateUndFettAendernSich() {
        for active in [0.0, 700, 1000, 9000] {
            var n = done(measured, active); let base = measured.goal
            n.kcal = base.kcal; n.carbs = base.carbs; n.fat = base.fat
            #expect(n == base)
        }
    }
    /// Lag die Uhr in der Schublade, war der Tag nicht ruhig, sondern unbekannt.
    @Test func ohneAufzeichnungKeinSenken() {
        #expect(done(measured, 0, resting: 999) == measured.goal && done(measured, 0, resting: nil) == measured.goal && today(measured, nil, at: 22) == measured.goal)
    }
    /// Am Anfang zählt die Stufe: 2.581 × 0,9 − 1.780 = 543 kcal aktive Energie.
    @Test func amAnfangDieStufe() throws {
        let p = plan(person), usual = try #require(p.usualMovement)
        #expect(abs(usual - 542.9) < 0.01 && done(p, 743).kcal == 2780 && done(p, 543) == p.goal)
        #expect(done(plan(person, weight: nil), 3000).kcal == 2500)
    }

    @Test func ohneAppleHealthOhneWirkung() {
        var p = person; p.adjustsGoalDaily = true
        let none = suggest(p, [:]), noMovement = suggest(p, history(20) { $1.activeKcal = nil })
        #expect(!none.canAdjustDaily && none.goal == none.plan.goal && !noMovement.canAdjustDaily && noMovement.goal == noMovement.plan.goal)
        #expect(suggest(p, history(1)).canAdjustDaily && suggest(p, history(15) { if $0 != 14 { $1.activeKcal = nil } }).canAdjustDaily)
        #expect(!suggest(p, history(16) { if $0 != 15 { $1.activeKcal = nil } }).canAdjustDaily)
    }

    /// Im Bericht: ausgeschaltet wie immer, eingeschaltet angepasst. Der Essen-Score bleibt in beiden Fällen gleich.
    @Test func imBericht() throws {
        let records = history(20) { if $0 == 0 { $1.activeKcal = 900 }; if $0 == 3 { $1.activeKcal = 100 } }
        let food = Food(name: "Test", per100g: Nutrients(kcal: 100, protein: 8, carbs: 12, fat: 2, fiber: 2))
        let meals = [MealEntry(date: at(lastDay, 12), slot: .lunch, food: food, grams: 850)]
        var p = person
        let off = run(records, profile: p, meals: meals).days
        p.adjustsGoalDaily = true
        let on = run(records, profile: p, meals: meals).days
        let before = try #require(off[lastDay]?.nutrition), after = try #require(on[lastDay]?.nutrition)
        // Der eine ruhige Tag liegt in den 14 Tagen: üblich sind 564 statt 600 kcal.
        #expect(before.goal.kcal == 2460 && before.usualGoal == nil && after.goal.kcal == 2800 && after.scoreGoal == before.goal)
        #expect(before.qualityScore != nil && after.qualityScore == before.qualityScore && after.kcalUntilQuality == before.kcalUntilQuality)
        #expect(on[DayKey(number: lastDay.number - 3)]?.nutrition?.goal.kcal == 2000 && off[DayKey(number: lastDay.number - 3)]?.nutrition?.goal.kcal == 2500)
    }

    // MARK: Speichern

    @Test func wirdGespeichertUndAltesBleibtLesbar() throws {
        var p = person; p.adjustsGoalDaily = true
        let data = try JSONEncoder().encode(p)
        #expect(try JSONDecoder().decode(UserProfile.self, from: data) == p)
        var fields = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(fields.removeValue(forKey: "activity") != nil && fields.removeValue(forKey: "adjustsGoal") != nil)
        let old = try JSONDecoder().decode(UserProfile.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(old.activity == nil && !old.adjustsGoalDaily && old.heightCm == 180)
    }
}
