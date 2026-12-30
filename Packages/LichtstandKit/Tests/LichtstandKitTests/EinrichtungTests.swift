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
        a.focus = .sleep; a.weightGoalKg = 75; a.remindsMorning = true; a.remindsBedtime = true
        return a
    }
    private func confirming(_ answers: StartAnswers, _ steps: [StartStep] = StartStep.allCases) -> StartAnswers {
        var a = answers
        for step in steps { a.confirm(step, now: now, calendar: berlin) }
        return a
    }

    // MARK: Reihenfolge

    @Test func reihenfolge() {
        #expect(StartStep.allCases == [.welcome, .name, .birthday, .sex, .body, .focus, .goals, .reminders, .health, .finish])
        var walked: [StartStep] = [], step: StartStep? = .welcome
        while let current = step { walked.append(current); step = current.next }
        #expect(walked == StartStep.allCases && StartStep.welcome.previous == nil && StartStep.finish.previous == .health)
        #expect(StartStep.allCases.filter { !$0.isQuestion } == [.welcome, .health, .finish])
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

    /// Von Hand wie in `ZielvorschlagTests`: 2.670 kcal, mit Ziel darunter 2.370.
    @Test func zieleAusDenAngaben() {
        var a = confirming(filled, [.birthday, .sex, .body])
        #expect(a.suggestion(now: now, calendar: berlin).goal.kcal == 2370 && !a.isGuideline)
        a.weightGoalKg = nil
        #expect(a.suggestion(now: now, calendar: berlin).goal.kcal == 2670 && a.suggestion(now: now, calendar: berlin).goal.protein == 128)
        #expect(empty.suggestion(now: now, calendar: berlin).goal.kcal == 2250 && empty.isGuideline)
        // Übersprungene Angaben zählen auch dann nicht, wenn auf ihrer Seite etwas steht.
        a.skip(.body)
        #expect(a.suggestion(now: now, calendar: berlin).weight == nil && a.isGuideline)
    }

    /// Das bestätigte Ziel steht danach genauso im Bericht, egal was Apple Health liefert.
    @Test func bestaetigtesZielBleibt() throws {
        let a = confirming(filled), records = history(20) { offset, r in r.activeKcal = 1500; if offset == 0 { r.weightKg = 80 } }
        let report = try #require(run(records, profile: a.profile).days[lastDay]?.nutrition)
        #expect(report.goal == a.chosenGoal && report.goal.kcal == 2370)
        // Ohne Bestätigung rechnet die App mit dem Verbrauch: 1.900 + 1.500, zum Abnehmen gibt es dann keine Vorgabe.
        var open = a; open.skip(.goals)
        #expect(try #require(run(records, profile: open.profile).days[lastDay]?.nutrition).goal.kcal == 3400)
    }

    @Test func angebotAusAppleHealth() throws {
        var a = filled; a.weightGoalKg = nil
        let all = confirming(a)
        // Verbrauch 1.900 + 1.500 statt 2.670.
        let active = history(20) { $1.activeKcal = 1500 }, offer = try #require(GoalOffer(all, records: active, now: now, calendar: berlin))
        #expect(offer.chosenKcal == 2670 && offer.measuredKcal == 3400 && offer.protein == nil)
        // 1.900 + 800 sind nur 30 mehr, danach fragt niemand.
        #expect(GoalOffer(all, records: history(20) { $1.activeKcal = 800 }, now: now, calendar: berlin) == nil)
        #expect(GoalOffer(all, records: [:], now: now, calendar: berlin) == nil)
        var skipped = all; skipped.skip(.goals)
        #expect(GoalOffer(skipped, records: active, now: now, calendar: berlin) == nil)
    }

    /// Ohne getipptes Gewicht ändert das aus Apple Health das Protein. Auch das passiert nicht still.
    @Test func gewichtAusAppleHealthAendertDasProtein() throws {
        var a = confirming(filled, [.birthday, .sex, .goals])
        a.weightGoalKg = nil; a.confirm(.goals, now: now, calendar: berlin)
        let records = history(1) { $1.weightKg = 90; $1.activeKcal = nil }
        let offer = try #require(GoalOffer(a, records: records, now: now, calendar: berlin))
        #expect(offer.protein == 144)
        #expect(try #require(run(records, profile: a.profile).days[lastDay]?.nutrition).goal.protein == 144)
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

    // MARK: Erholung

    /// Der Satz am Ende der Einrichtung nennt genau die Nacht, ab der es einen Wert gibt.
    @Test func ersteErholung() {
        let first = RecoveryReport.firstNight
        for nights in 1...(first + 1) { #expect((run(history(nights)).days[lastDay]?.recovery != nil) == (nights >= first)) }
    }
}
