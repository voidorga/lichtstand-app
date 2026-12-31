import Foundation
import Testing
@testable import LichtstandKit

@Suite struct EinrichtungTests {
    private let now = at(lastDay, 11)
    private var empty: StartAnswers { StartAnswers(now: now, calendar: berlin) }

    /// Auf jeder Seite etwas eingetragen, aber noch nichts bestätigt.
    private var filled: StartAnswers {
        var a = empty
        a.name = " Kim "; a.birthday = at(DayKey(year: 1996, month: 6, day: 1), 0); a.sex = .male; a.heightCm = 180; a.weightKg = 80
        a.activity = .light; a.focus = .sleep; a.weightGoalKg = 75; a.adjustsDaily = true; a.remindsMorning = true; a.remindsBedtime = true
        return a
    }
    private func confirming(_ answers: StartAnswers, _ steps: [StartStep] = StartStep.allCases, records: [DayKey: DayRecord]? = [:], hasHealth: Bool = true) -> StartAnswers {
        var a = answers
        for step in steps { a.confirm(step, records: records, hasHealth: hasHealth, now: now, calendar: berlin) }
        return a
    }
    private func suggest(_ answers: StartAnswers, _ records: [DayKey: DayRecord] = [:]) -> GoalSuggestion { answers.suggestion(records: records, now: now, calendar: berlin) }

    // MARK: Reihenfolge

    @Test func reihenfolge() {
        #expect(StartStep.allCases == [.welcome, .name, .birthday, .sex, .body, .activity, .focus, .reminders, .health, .calculate, .goals, .finish])
        var walked: [StartStep] = [], step: StartStep? = .welcome
        while let current = step { walked.append(current); step = current.next() }
        #expect(walked == StartStep.allCases && StartStep.welcome.previous() == nil && StartStep.finish.previous() == .goals)
        #expect(StartStep.allCases.filter { !$0.isQuestion } == [.welcome, .health, .calculate, .finish])
        // Ohne Angaben und Messwerte gibt es nichts zu berechnen.
        #expect(StartStep.health.next(canCalculate: false) == .goals && StartStep.goals.previous(canCalculate: false) == .health && StartStep.name.next(canCalculate: false) == .birthday)
    }

    // MARK: Überspringen

    /// Nichts Erfundenes: weder der Startwert des Rads noch halb Getipptes.
    @Test func ueberspringenSpeichertNichts() {
        for answers in [empty, filled] {
            var a = answers
            for step in StartStep.allCases where step.isQuestion { a.skip(step) }
            var settings = AppSettings()
            a.apply(to: &settings)
            #expect(a.profile == UserProfile() && settings == AppSettings())
            #expect(a.weight == nil && a.weightToEnter(known: nil, now: now) == nil && a.chosenGoal == nil)
        }
    }

    @Test func weiterSpeichertGenauDieseSeite() {
        let birthday = confirming(empty, [.birthday]).profile
        #expect(birthday.birthDate == at(DayKey(year: 1996, month: 1, day: 1), 0) && birthday.name.isEmpty && birthday.heightCm == nil)
        #expect(confirming(filled, [.name]).profile.name == "Kim" && confirming(filled, [.name]).profile.birthDate == nil)
        #expect(confirming(filled, [.sex]).profile.sex == .male && confirming(filled, [.body]).profile.heightCm == 180)
        var settings = AppSettings()
        confirming(filled, [.focus]).apply(to: &settings)
        #expect(settings.focus == .sleep && !settings.notifyMorning && !settings.notifyBedtime)
        confirming(filled, [.reminders]).apply(to: &settings)
        #expect(settings.focus == .sleep && settings.notifyMorning && settings.notifyBedtime)
    }

    /// Wer zurückgeht und dann überspringt, nimmt die Antwort zurück. Auf der Seite steht sie trotzdem noch.
    @Test func ueberspringenNachWeiter() {
        var a = confirming(filled)
        a.skip(.birthday); a.skip(.body); a.skip(.goals)
        #expect(a.profile.birthDate == nil && a.profile.heightCm == nil && a.weight == nil && a.profile.kcalGoal == nil && a.profile.weightGoalKg == nil)
        #expect(a.birthday == filled.birthday && a.heightCm == 180 && a.weightKg == 80 && a.weightGoalKg == 75)
    }

    // MARK: Ziele

    /// 1.780 × 1,5 = 2.670 kcal, zum Abnehmen 2.370.
    @Test func zieleAusDenAngaben() {
        var a = confirming(filled, [.birthday, .sex, .body, .activity])
        #expect(suggest(a).goal.kcal == 2370 && suggest(a).plan.source == .estimated)
        a.weightGoalKg = nil
        #expect(suggest(a).goal.kcal == 2670 && suggest(a).goal.protein == 128)
        #expect(suggest(empty).goal.kcal == 2250 && suggest(empty).plan.source == .reference)
        // Übersprungene Angaben zählen auch dann nicht, wenn auf ihrer Seite etwas steht.
        a.skip(.body)
        #expect(suggest(a).weight == nil && suggest(a).plan.source == .reference)
    }

    /// Das bestätigte Ziel steht danach genauso im Bericht, egal was später dazukommt.
    @Test func bestaetigtesZielBleibt() throws {
        let a = confirming(filled), records = history(20) { offset, r in r.activeKcal = nil; if offset == 0 { r.weightKg = 80 } }
        let report = try #require(run(records, profile: a.profile).days[lastDay]?.nutrition)
        #expect(report.goal == a.chosenGoal && report.goal.kcal == 2370)
    }

    /// Ist bei „Weiter“ aus Apple Health nichts gelesen, weil es dauert oder gescheitert ist, bleibt das Ziel automatisch: erst die gezeigte Schätzung, dann der gemessene Verbrauch. Ein eigenes Ziel ändert auch das nicht.
    @Test func spaeteMesswerteZiehenNach() throws {
        let a = confirming(filled, records: nil)
        #expect(a.chosenGoal == nil && a.profile.kcalGoal == nil && a.profile.weightGoalKg == 75)
        let still = history(20) { offset, r in r.activeKcal = nil; if offset == 0 { r.weightKg = 80 } }, measured = history(20) { $1.activeKcal = 1500; $1.weightKg = 80 }
        #expect(try #require(run(still, profile: a.profile).days[lastDay]?.nutrition).goal.kcal == suggest(a).goal.kcal)
        let later = try #require(run(measured, profile: a.profile).days[lastDay]?.nutrition).goal.kcal
        #expect(later == confirming(filled, records: measured).chosenGoal?.kcal && later != suggest(a).goal.kcal)
        var own = a.profile; own.kcalGoal = 2000
        #expect(try #require(run(measured, profile: own).days[lastDay]?.nutrition).goal.kcal == 2000)
    }

    /// Ohne Apple Health auf dem Gerät kommt nie etwas nach, und wer gelesen und nichts gefunden hat, bestätigt wirklich diese Zahl.
    @Test func schaetzungStehtFestWennNichtsMehrKommt() {
        #expect(confirming(filled, records: nil, hasHealth: false).chosenGoal?.kcal == 2370 && confirming(filled, records: [:]).chosenGoal?.kcal == 2370)
    }

    /// Mit Messwerten gilt gleich das gemessene Ziel, 1.900 + 1.500, danach fragt niemand mehr.
    @Test func zieleAusAppleHealth() throws {
        let measured = history(20) { $1.activeKcal = 1500 }, a = confirming(filled, records: measured)
        #expect(suggest(a, measured).plan.source == .measured && a.chosenGoal?.kcal == suggest(a, measured).plan.goal.kcal)
        #expect(suggest(a, measured).plan.basal == 1780 && suggest(a, measured).plan.movement == 1620)
    }

    /// „Weiter“ auf dem allgemeinen Richtwert legt nichts fest: Kommen später Angaben oder Messwerte, rechnet die App damit.
    @Test func richtwertWirdNichtFest() throws {
        let a = confirming(empty, [.goals])
        #expect(a.chosenGoal == nil && a.profile.kcalGoal == nil)
        let later = history(20) { $1.activeKcal = 1500 }
        #expect(try #require(run(later, profile: a.profile).days[lastDay]?.nutrition).goal.kcal != 2250)
    }

    /// „Jeden Tag anpassen“ zählt nur, wenn Apple Health Bewegung kennt, und Überspringen nimmt es zurück.
    @Test func jedenTagAnpassen() {
        let moving = history(20) { $1.activeKcal = 800 }
        #expect(!confirming(filled).profile.adjustsGoalDaily)
        var a = confirming(filled, records: moving)
        #expect(a.profile.adjustsGoalDaily && suggest(a, moving).canAdjustDaily)
        // Fest bleibt das Ziel eines üblichen Tages, nicht das von heute.
        #expect(a.chosenGoal == suggest(a, moving).plan.goal)
        a.skip(.goals)
        #expect(!a.profile.adjustsGoalDaily && a.adjustsDaily)
    }

    // MARK: Rechenweg

    @Test func rechenwegOhneAppleHealth() throws {
        let a = confirming(filled, [.birthday, .sex, .body, .activity]), goal = suggest(a), way = try #require(GoalSteps(goal.plan))
        #expect(way.values.map(\.label) == ["30 Jahre", "Männlich", "180 cm", "80 kg", "Etwas unterwegs"])
        #expect(way.steps.map(\.name) == ["Grundbedarf", "Bewegung", "Kalorienziel", "Protein, Kohlenhydrate, Fett"])
        #expect(way.steps.map(\.value) == ["1.780 kcal", "+ 890 kcal", "2.370 kcal", nil])
        // In der Aufzählung klein, auf der Karte groß. Ohne den Satz zum Zielgewicht ginge die Rechnung nicht auf.
        #expect(way.steps[0].detail == "30 Jahre, männlich, 180 cm, 80 kg" && way.steps[1].detail == "Etwas unterwegs" && way.steps[2].detail == "−300 kcal, Zielgewicht 75 kg")
        #expect(goal.origin == "Berechnet aus deinen Angaben." && !goal.usesHealth)
    }

    /// Gezeigt wird nur, was zählt: Mit gemessenem Verbrauch stehen weder Stufe noch Schritte da.
    @Test func rechenwegMitAppleHealth() throws {
        var a = filled; a.weightGoalKg = nil
        a = confirming(a, [.birthday, .sex, .body, .activity])
        let goal = suggest(a, history(20) { $1.activeKcal = 880; $1.steps = 8400 }), way = try #require(GoalSteps(goal.plan))
        #expect(way.values.last?.label == "Bewegung aus Apple Health" && way.steps[1].detail == "Bewegung aus Apple Health")
        #expect(!way.values.map(\.label).contains("Etwas unterwegs") && !way.values.map(\.label).contains("8.400 Schritte") && way.steps[2].detail == nil)
        #expect(goal.origin == "Berechnet aus deinen Angaben und Apple Health.")
        // Nur Schritte: Sie heben die Stufe und stehen neben ihr.
        let walking = try #require(GoalSteps(suggest(a, history(20) { $1.activeKcal = nil; $1.basalKcal = nil; $1.steps = 8400 }).plan))
        #expect(walking.steps[1].detail == "Etwas unterwegs, 8.400 Schritte")
    }

    @Test func richtwertHatKeinenRechenweg() {
        #expect(GoalSteps(suggest(empty).plan) == nil && suggest(empty).origin == "Nur ein Richtwert, weil Angaben fehlen.")
    }

    /// Der Balken läuft nie zurück und ist erst mit dem letzten Haken voll.
    @Test func fortschrittBeimBerechnen() {
        let values = stride(from: 0.0, through: GoalShow.end, by: 0.02).map { time in GoalShow.percent(at: time, done: GoalShow.ticks.filter { $0 <= time }.count) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 <= $1 } && values.first == 0 && values.last == 100)
        #expect(GoalShow.percent(at: 9, done: 3) < 100 && GoalShow.percent(at: GoalShow.ticks[3], done: 4) == 100 && GoalShow.percent(at: 9, done: 1) < 62, "Der Balken eilt den Haken voraus")
        #expect(GoalShow.path(0) == 0 && abs(GoalShow.path(1) - 1) < 0.0001 && abs(GoalShow.arrival(1) - GoalShow.arrival(0) - GoalShow.beat) < 0.0001)
    }

    // MARK: Zahlenfeld

    /// Aus „70,5“ ohne Komma wird 705. Das ist kein Gewicht, und es darf auch nicht die 70 davor gelten.
    @Test func unmoeglichesGiltNicht() {
        #expect(TypedNumber("70,5", in: 20...350).value == 70.5 && TypedNumber(" 80 ", in: 20...350) == .valid(80))
        #expect(TypedNumber("705", in: 20...350) == .wrong && TypedNumber("7", in: 20...350).value == nil && TypedNumber("7,,5", in: 20...350) == .wrong)
        #expect(TypedNumber("", in: 20...350) == .empty && TypedNumber("nan", in: 20...350) == .wrong)
    }

    // MARK: Fehlende Dauer

    @Test func eineStundeFehlte() {
        #expect(Shortfall.verb(minutes: 60) == "fehlte" && Shortfall.verb(minutes: 1) == "fehlte" && Shortfall.verb(minutes: -60) == "fehlte")
        #expect(Shortfall.verb(minutes: 45) == "fehlten" && Shortfall.verb(minutes: 70) == "fehlten" && Shortfall.verb(minutes: 120) == "fehlten")
        for persona in Persona.allCases {
            let facts = BriefingFacts(day: lastDay, isToday: true, kind: .sleep(.init(standing: .okay, asleep: 420, need: 480, cause: .duration, tail: nil)))
            for wording in BriefingVoice.wordings(facts, persona) {
                let text = "\(wording.title). \(wording.text)"
                #expect(!["fehlten 1 Std.", "1 Std. fehlten", "waren 1 Std."].contains { text.contains($0) }, "\(persona): \(text)")
            }
        }
    }

    // MARK: Gewicht

    @Test func gewichtGenauEinmal() {
        let a = confirming(filled, [.body])
        #expect(a.weightToEnter(known: nil, now: now) == 80)
        #expect(a.weightToEnter(known: Sample(at(lastDay, 7), 80.04), now: now) == nil)
        #expect(a.weightToEnter(known: Sample(at(lastDay, 7), 80.2), now: now) == 80)
        // Derselbe Wert von früher ist nicht der aktuelle.
        #expect(a.weightToEnter(known: Sample(at(lastDay.adding(-29), 11.5), 80), now: now) == nil)
        #expect(a.weightToEnter(known: Sample(at(lastDay.adding(-31), 11), 80), now: now) == 80)
    }

    // MARK: Schwerpunkt

    @Test func schwerpunktInDenEinstellungen() throws {
        var settings = AppSettings()
        #expect(settings.focus == nil)
        settings.focus = .food
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(AppSettings.self, from: saved) == settings)
        // Ältere Dateien kennen ihn nicht, eine neuere vielleicht einen, den diese Fassung nicht kennt.
        #expect(try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true}"#.utf8)).focus == nil)
        let unknown = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"onboardingDone":true,"focus":"mood"}"#.utf8))
        #expect(unknown.focus == nil && unknown.onboardingDone)
    }
}
