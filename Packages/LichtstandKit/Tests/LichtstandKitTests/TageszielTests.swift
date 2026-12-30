import Foundation
import Testing
@testable import LichtstandAktionen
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

    /// 10 × 80 + 6,25 × 180 − 5 × 30 + 5 = 1.780, mal 1,5 = 2.670.
    @Test func ohneAppleHealth() {
        let p = plan(person)
        #expect(p.source == .estimated && p.basal == 1780 && p.movement == 890 && p.correction == 0)
        #expect(numbers(p.goal) == [2670, 128, 339, 89])
        #expect(p.basalInputs == [.age(30), .sex(.male), .height(180), .weight(80)] && p.movementInputs == [.activity(.light)])
        #expect(p.inputs == [.age(30), .sex(.male), .height(180), .weight(80), .activity(.light)])
    }

    /// 2.150 Schritte über den 6.250 der Stufe: 1,6 km × 80 kg × 0,5 = 64 kcal.
    @Test func schritteHebenDieStufe() {
        let p = plan(person, steps: [8400, 8400, 8400])
        #expect(p.goal.kcal == 2730 && p.movement == 950 && p.movementInputs == [.activity(.light), .steps(8400)])
    }
    @Test func schritteZaehlenErstAbDreiTagenUndSenkenNie() {
        for steps in [[8400, 8400], [6250, 6250, 6250], [1000, 1000, 1000]] as [[Double]] {
            let p = plan(person, steps: steps)
            #expect(p.goal.kcal == 2670 && p.movementInputs == [.activity(.light)])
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
        #expect(kcal == [2490, 2670, 3030, 3380])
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
        #expect(low.goal.kcal == 1400 && low.basal == 830 && low.movement == 330 && low.correction == 240 && addsUp(low))
        // An der Grenze ändert das Zielgewicht nichts, dann steht es auch nicht da.
        small.weightGoalKg = 40
        #expect(plan(small, weight: 45, age: 80).goal == low.goal && plan(small, weight: 45, age: 80).goalInputs.isEmpty)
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

    private static let worn = Set(0..<24)
    private func today(_ plan: GoalPlan, _ active: Double?, at hour: Double, pulse: Set<Int> = TageszielTests.worn) -> Nutrients { plan.goal(for: .init(active: active, hour: hour, pulseHours: pulse)) }
    private func done(_ plan: GoalPlan, _ active: Double?, pulse: Set<Int> = TageszielTests.worn) -> Nutrients { today(plan, active, at: 24, pulse: pulse) }
    /// Das Ziel alle zehn Minuten eines Tages. `active`: aktive Energie bis zu dieser Uhrzeit.
    private func course(_ plan: GoalPlan, from start: Double = 0, _ active: (Double) -> Double) -> [Double] {
        stride(from: start * 6, through: 144, by: 1).map { today(plan, active($0 / 6), at: $0 / 6).kcal }
    }
    private func awake(_ hour: Double) -> Double { min(max(hour - 6, 0), 16) }

    /// Üblich sind 880 kcal am ganzen Tag. Erst was darüber liegt, zählt.
    @Test func mehrBewegungHebtErstUeberDemUeblichenTag() {
        #expect(today(measured, 340, at: 5) == measured.goal && today(measured, 880, at: 10) == measured.goal)
        #expect(numbers(today(measured, 1000, at: 10)) == [2780, 128, 358, 93])
    }
    @Test func ueblicherTagAendertNichts() {
        #expect(Set(course(measured) { 55 * awake($0) }) == [2660])
    }
    /// Training um 7 Uhr: Das Ziel fällt danach nie, ob der Rest des Tages üblich oder ruhig ist.
    @Test func trainingAmMorgenFaelltNieZurueck() {
        let usual = course(measured) { 55 * awake($0) + ($0 >= 7 ? 600 : 0) }
        #expect(usual == usual.sorted() && usual.first == 2660 && usual.last == 3190)
        #expect(Set(course(measured) { 10 * awake($0) + ($0 >= 7 ? 600 : 0) }) == [2660])
    }
    /// Um 20 Uhr wären 770 kcal üblich, drei Viertel davon sind 577,5. Nur was darunter fehlt, geht ab.
    @Test func senkenErstAmAbendUndOhneSprung() {
        #expect(today(measured, 0, at: 10) == measured.goal && today(measured, 100, at: 19.99) == measured.goal)
        #expect(today(measured, 578, at: 20) == measured.goal && today(measured, 557, at: 20).kcal == 2640)
        #expect(done(measured, 660) == measured.goal && done(measured, 640).kcal == 2640)
        for hour in [20.0, 21, 24] {
            let kcal = (0...1500).map { today(measured, Double($0), at: hour).kcal }
            #expect(zip(kcal, kcal.dropFirst()).allSatisfy { $1 - $0 >= 0 && $1 - $0 <= 10 })
        }
    }
    /// Viele kleine Wege ab 20 Uhr, rund um die Schwelle: kein Hin und Her, höchstens die drei Viertel einer Stunde auf einmal.
    @Test func vieleKleineBewegungenAmAbend() {
        for start in [450.0, 540, 575, 640] {
            let kcal = course(measured, from: 20) { start + (($0 - 20) * 6).rounded() * 7 }
            #expect(zip(kcal, kcal.dropFirst()).allSatisfy { abs($1 - $0) <= 50 } && (kcal.max() ?? 0) <= 2660 && (kcal.min() ?? 0) >= 2500)
        }
    }
    @Test func hoechstensEinFuenftel() {
        #expect(done(measured, 1410).kcal == 3190 && done(measured, 9000).kcal == 3190)
        #expect(done(measured, 0).kcal == 2130 && done(measured, 130).kcal == 2130 && done(measured, 140).kcal == 2140)
        #expect(done(measured, 9000).kcal <= 2660 * 1.2 && done(measured, 0).kcal >= 2660 * 0.8)
    }
    /// Von selbst nie unter 1.400. Wer selbst weniger festlegt, behält das als Untergrenze.
    @Test func nieUnter1400() {
        func own(_ kcal: Double) -> GoalPlan { var p = person; p.kcalGoal = kcal; return plan(p, active: [880, 880, 880], resting: [1780, 1780, 1780]) }
        #expect(done(own(1500), 0).kcal == 1400)
        #expect(done(own(1200), 880).kcal == 1200 && done(own(1200), 0).kcal == 1200 && done(own(1200), 9000).kcal == 1440)
        #expect(done(own(1205), 0).kcal == 1205)
    }
    @Test func nurKohlenhydrateUndFettAendernSich() {
        for active in [0.0, 700, 1000, 9000] {
            var n = done(measured, active); let base = measured.goal
            n.kcal = base.kcal; n.carbs = base.carbs; n.fat = base.fat
            #expect(n == base)
        }
    }
    /// Uhr abgelegt oder nie getragen: Der Tag war nicht ruhig, sondern unbekannt. Eine Stunde zum Laden ist erlaubt.
    @Test func ohnePulsKeinSenken() {
        let noon = Set(0..<13)
        #expect(done(measured, 300, pulse: noon) == measured.goal && today(measured, 300, at: 20, pulse: noon) == measured.goal)
        #expect(done(measured, 0, pulse: []) == measured.goal && done(measured, nil) == measured.goal && today(measured, .nan, at: 22) == measured.goal)
        // 15 von 16 Stunden: üblich wären 825 kcal, drei Viertel davon sind 618,75.
        #expect(done(measured, 600, pulse: Self.worn.subtracting([12])).kcal == 2640 && done(measured, 600, pulse: Self.worn.subtracting([12, 13])) == measured.goal)
        // Mehr Bewegung zählt auch dann.
        #expect(done(measured, 1000, pulse: noon).kcal == 2780)
    }
    /// Am Anfang zählt die Stufe: 2.670 × 0,9 − 1.780 = 623 kcal aktive Energie. Geschätzt hebt das nur, es senkt nie.
    @Test func amAnfangDieStufe() throws {
        let p = plan(person), usual = try #require(p.usualMovement)
        #expect(abs(usual - 623) < 0.01 && done(p, 823).kcal == 2870 && done(p, 623) == p.goal && done(p, 0) == p.goal)
        #expect(done(plan(person, weight: nil), 3000).kcal == 2500)
    }

    /// Nach der Uhr und nicht nach vergangenen Stunden, auch an Tagen mit 23 und 25 Stunden.
    @Test func zeitumstellung() throws {
        for day in [DayKey(year: 2026, month: 3, day: 29), DayKey(year: 2026, month: 10, day: 25), lastDay] {
            func clock(_ hour: Int) throws -> Date { try #require(berlin.date(bySettingHour: hour, minute: 0, second: 0, of: day.start(berlin).addingTimeInterval(43_200))) }
            var r = DayRecord(day: day); r.activeKcal = 100
            r.heartRate = try (6..<20).map { Sample(try clock($0).addingTimeInterval(600), 70) }
            let end = day.adding(1, calendar: berlin).start(berlin)
            let evening = GoalPlan.Movement(r, end: end, now: try clock(20)), before = GoalPlan.Movement(r, end: end, now: try clock(20).addingTimeInterval(-60))
            #expect(evening.hour == 20 && evening.pulseHours == Set(6..<20) && GoalPlan.Movement(r, end: end, now: end).hour == 24)
            #expect(measured.goal(for: evening).kcal == 2180 && measured.goal(for: before) == measured.goal)
        }
    }

    /// Der Schalter geht nur, wenn er wirkt, und sagt, was er bewirkt.
    @Test func schalterNurMitWirkung() {
        var p = person; p.adjustGoalDaily(true, from: lastDay)
        func weighed(_ count: Int, _ change: (Int, inout DayRecord) -> Void = { _, _ in }) -> [DayKey: DayRecord] { history(count) { $1.weightKg = 80; change($0, &$1) } }
        for records in [[:], weighed(20) { $1.activeKcal = nil }, weighed(16) { if $0 != 15 { $1.activeKcal = nil } }] as [[DayKey: DayRecord]] {
            let s = suggest(p, records)
            #expect(s.daily == .noMovement && !s.canAdjustDaily && s.goal == s.plan.goal)
        }
        // Bewegung ist da, aber ohne Gewicht gibt es nur den Richtwert, und der passt sich nicht an.
        let bare = suggest(p, history(1) { $1.activeKcal = 3000 })
        #expect(bare.daily == .lacksBody && !bare.canAdjustDaily && bare.goal == bare.plan.goal)
        #expect(suggest(p, weighed(1)).daily == .raises && suggest(p, weighed(15) { if $0 != 14 { $1.activeKcal = nil } }).daily == .raises)
        // Drei gemessene Tage reichen auch ohne Gewicht.
        #expect(suggest(p, history(4)).daily == .raisesAndLowers)
        // Verbrauch gemessen, aber kein Puls oder nur am Vormittag: Gesenkt wird dann nie, also steht es auch nicht da.
        let bald = history(20) { if $0 == 0 { $1.activeKcal = 0 }; $1.heartRate = [] }
        let morning = history(20) { offset, r in r.heartRate = r.heartRate.filter { $0.date < at(r.day, 13) } }
        #expect(suggest(p, bald).plan.source == .measured && suggest(p, bald).goal == suggest(p, bald).plan.goal)
        #expect(suggest(p, bald).daily == .raises && suggest(p, bald).canAdjustDaily && suggest(p, morning).daily == .raises)
        #expect(suggest(p, history(20) { if $0 != 5 { $1.heartRate = [] } }).daily == .raisesAndLowers)
    }
    /// Nur ein iPhone: aktive Energie, aber weder Ruheenergie noch Puls. Ruhige Tage senken nichts, aktive heben.
    @Test func nurMitIPhone() {
        var p = person; p.adjustGoalDaily(true, from: lastDay)
        func phone(_ today: Double) -> GoalSuggestion { suggest(p, history(20) { $1.weightKg = 80; $1.basalKcal = nil; $1.heartRate = []; $1.activeKcal = $0 == 0 ? today : 250 }) }
        #expect(phone(20).daily == .raises && phone(20).goal == phone(20).plan.goal && phone(823).goal.kcal == phone(823).plan.goal.kcal + 200)
    }

    /// Im Bericht: ausgeschaltet wie immer, eingeschaltet angepasst. Der Essen-Score bleibt in beiden Fällen gleich.
    @Test func imBericht() throws {
        let quiet = lastDay.adding(-3), records = history(20) { if $0 == 0 { $1.activeKcal = 900 }; if $0 == 3 { $1.activeKcal = 100 } }
        let food = Food(name: "Test", per100g: Nutrients(kcal: 100, protein: 8, carbs: 12, fat: 2, fiber: 2))
        let meals = [MealEntry(date: at(lastDay, 12), slot: .lunch, food: food, grams: 850)]
        func goal(_ profile: UserProfile, _ day: DayKey) -> Double? { run(records, profile: profile, meals: meals).days[day]?.nutrition?.goal.kcal }
        var p = person
        let before = try #require(run(records, profile: p, meals: meals).days[lastDay]?.nutrition)
        p.adjustGoalDaily(true, from: lastDay)
        let after = try #require(run(records, profile: p, meals: meals).days[lastDay]?.nutrition)
        // Der eine ruhige Tag liegt in den 14 Tagen: üblich sind 564 statt 600 kcal.
        #expect(before.goal.kcal == 2460 && before.usualGoal == nil && after.goal.kcal == 2800 && after.scoreGoal == before.goal)
        #expect(before.qualityScore != nil && after.qualityScore == before.qualityScore && after.kcalUntilQuality == before.kcalUntilQuality)
        // Tage vor dem Einschalten bleiben, wie sie waren. Beim Ausschalten bleiben die angepassten: 600 × 0,75 − 100 = 350 weniger.
        #expect(goal(p, quiet) == 2500)
        var early = person; early.adjustGoalDaily(true, from: lastDay.adding(-10))
        #expect(goal(early, quiet) == 2150)
        early.adjustGoalDaily(false, from: lastDay)
        #expect(goal(early, quiet) == 2150 && goal(early, lastDay) == 2460)
    }
    @Test func einUndAusschalten() {
        var p = person
        func days() -> [Bool] { (-3...1).map { p.adjustsGoal(on: lastDay.adding($0)) } }
        p.adjustGoalDaily(false, from: lastDay); #expect(!p.adjustsGoalDaily && p == person)
        p.adjustGoalDaily(true, from: lastDay); #expect(p.adjustsGoalDaily && days() == [false, false, false, true, true])
        p.adjustGoalDaily(false, from: lastDay); #expect(p == person)
        p.adjustGoalDaily(true, from: lastDay.adding(-3)); p.adjustGoalDaily(true, from: lastDay); p.adjustGoalDaily(false, from: lastDay.adding(-1))
        #expect(!p.adjustsGoalDaily && days() == [true, true, false, false, false])
        p.adjustGoalDaily(true, from: lastDay); #expect(days() == [true, true, false, true, true])
        p.adjustGoalDaily(false, from: lastDay); p.adjustGoalDaily(true, from: lastDay); #expect(days() == [true, true, false, true, true])
    }

    /// Das angepasste Ziel verriete einer verbundenen KI die Bewegung. Der eigene Assistent bekommt, was auf der Seite steht.
    @Test func verbundeneKIBekommtDasUeblicheZiel() throws {
        var world = World.shared
        world.own.profile.adjustGoalDaily(true, from: lastDay.adding(-5)); world.records[lastDay]?.activeKcal = 4000; world.compute()
        let report = try #require(world.output.days[lastDay]?.nutrition), usual = report.scoreGoal.kcal.rounded()
        #expect(report.goal.kcal > usual)
        func listed(_ value: JSONValue) -> Double? { value["days"]?.items?.last?["goals"]?["kcal"]?.double }
        #expect(listed(world.get("get_nutrition", period(3))) == report.goal.kcal.rounded() && listed(world.get("get_nutrition", period(3), .mcp)) == usual)
        for shared in [[.nutrition], [.nutrition, .load]] as [Set<ShareArea>] {
            var context = world.read; context.shared = shared
            let area = AreaExport.data(.nutrition, in: context)
            #expect(listed(area) == usual && area["overview"]?["goals"]?["kcal"]?.double == usual)
        }
    }

    // MARK: Speichern

    @Test func wirdGespeichertUndAltesBleibtLesbar() throws {
        var p = person; p.adjustGoalDaily(true, from: lastDay)
        let data = try JSONEncoder().encode(p)
        #expect(try JSONDecoder().decode(UserProfile.self, from: data) == p)
        var fields = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(fields.removeValue(forKey: "activity") != nil && fields.removeValue(forKey: "goalAdjustments") != nil)
        let old = try JSONDecoder().decode(UserProfile.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(old.activity == nil && !old.adjustsGoalDaily && old.heightCm == 180)
    }
}
