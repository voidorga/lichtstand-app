import Foundation
import Testing
@testable import LichtstandKit

@Suite struct BioAlterTests {
    @Test func gompertzReferenzwerte() {
        #expect(abs(BioAge.years(hazardRatio: 2) - 8) < 1e-9)
        #expect(abs(BioAge.years(hazardRatio: 1.09) - 0.995) < 0.001)       // +10 Schläge Ruhepuls
        #expect(abs(BioAge.years(hazardRatio: 0.87) + 1.607) < 0.001)       // +1 MET
        #expect(BioAge.years(hazardRatio: 1) == 0)
        #expect(BioAge.medianVO2(age: 25, sex: .male) == 48 && BioAge.medianVO2(age: 45, sex: .female) == 26.7)
    }

    func bio(_ change: @escaping (inout DayRecord) -> Void = { _ in }, profile: UserProfile = adult, days: Int = 60, journal: [JournalEntry] = []) -> BioAgeReport? {
        run(history(days) { change(&$1) }, profile: profile, journal: journal).bioAge
    }

    @Test func woechentlichAmMontag() {
        let b = bio()!
        #expect(b.asOf == DayKey(year: 2026, month: 6, day: 15) && b.asOf.weekday == 1); #expect(b.nextUpdate == DayKey(year: 2026, month: 6, day: 22))
        #expect(b.history.count == 6); #expect(b.weekChange != nil); #expect(abs(b.history.last!.value - b.biological) < 1e-9)
        // Unter der Woche ändert sich nichts.
        #expect(run(history(60), now: at(lastDay, 8)).bioAge!.biological == b.biological)
    }

    @Test func summeDerMarkerIstDerUnterschied() {
        let b = bio()!
        #expect(abs(b.markers.reduce(0) { $0 + $1.years } - b.delta) < 1e-9)
        #expect(b.markers.filter { !$0.isMeasured }.allSatisfy { $0.years == 0 })
    }

    /// Der gezeigte Unterschied passt immer zu den beiden gezeigten Zahlen.
    @Test func unterschiedPasstZurAnzeige() {
        #expect(AgeGap(36.94, calendar: 38.07).years == -1.2)      // gezeigt 36,9 und 38,1, ungerundet −1,13
        #expect(AgeGap(38.07, calendar: 36.94).years == 1.2)
        #expect(AgeGap(40.04, calendar: 39.96).years == 0)         // beide 40,0
        #expect(AgeGap(37.6, calendar: 38.1).years == -0.5)        // Grenze zu „Etwa so alt wie im Kalender“
        for step in 0..<400 {
            let age = 30 + Double(step) * 0.037, calendar = 38 + Double(step) * 0.0113
            let shown = [age, calendar].map { Double($0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "de_DE"))).replacingOccurrences(of: ",", with: "."))! }
            #expect(abs(AgeGap(age, calendar: calendar).years - (shown[0] - shown[1])) < 1e-9)
        }
        let b = bio()!
        #expect(b.gap == AgeGap(b.biological, calendar: b.chronological) && abs(b.gap.years - b.delta) < 0.11)
    }

    @Test func bessereWerteVerjuengen() {
        let base = bio()!.biological
        #expect(bio({ $0.steps = 12_000 })!.biological < base); #expect(bio({ $0.steps = 2500 })!.biological > base)
        #expect(bio({ $0.vo2Max = 58 })!.biological < base); #expect(bio({ $0.vo2Max = 30 })!.biological > base)
        #expect(bio({ $0.restingHeartRate = 85 })!.biological > base)
        #expect(bio({ $0.sleep = sleep(until: at($0.day, 7), hours: 5) })!.biological > base)
        #expect(bio({ $0.bodyFat = 0.35 })!.biological > base)
        #expect(bio({ if $0.day.number % 2 == 0 { $0.sleep = sleep(until: at($0.day, 12), hours: 8) } })!.biological > base)
    }

    @Test func rauchenUndAlkoholAusDemTagebuch() {
        let days = (1...40).map { DayKey(number: lastDay.number - $0) }
        func with(_ tag: String, _ value: Double) -> BioAgeReport { bio(journal: days.map { JournalEntry(day: $0, tagID: tag, value: value) })! }
        #expect(with("smoking", 10).biological > with("smoking", 0).biological + 1)
        #expect(with("alcohol", 4).biological > with("alcohol", 0).biological)
        #expect(with("alcohol", 0).markers.first { $0.id == "alcohol" }!.years == 0)
        #expect(bio()!.markers.first { $0.id == "smoking" }!.isMeasured == false)
    }

    @Test func grenzenUndVoraussetzungen() {
        var young = adult; young.birthDate = at(DayKey(year: 2009, month: 1, day: 1), 0)
        var unknown = adult; unknown.birthDate = nil
        #expect(bio(profile: young) == nil); #expect(bio(profile: unknown) == nil); #expect(bio(days: 15) == nil)
        let worst = bio({ $0.steps = 100; $0.vo2Max = 15; $0.restingHeartRate = 110; $0.bodyFat = 0.5; $0.sleep = sleep(until: at($0.day, 7), hours: 4) })!
        #expect(worst.delta > 3 && worst.delta <= BioAge.limits(age: worst.chronological).older)
        #expect(worst.confidence > 0 && worst.confidence <= 1)
    }

    @Test func wenigKoerperfettGibtKeinenBonus() {
        for sex in Sex.allCases {
            let range = BioAge.bodyFatRange(sex)
            func years(_ fat: Double) -> Double { BioAge.bodyFatYears(fat, range: range) }
            #expect(abs(years(range.high)) < 1e-9 && years(range.high + 0.1) > 0.9)
            #expect(years(range.low) < 0 && years(range.low - 0.02) > years(range.low))
            #expect(abs(years(range.low - 0.05)) < 1e-9 && abs(years(0.03)) < 1e-9)
        }
        #expect(bio({ $0.bodyFat = 0.15 })!.markers.first { $0.id == "bodyFat" }!.targetText == "10 bis 20 %")
    }

    /// Das Ziel heißt „7 bis 9 Std.“, also darf nichts darin schlechter sein als 7 Stunden.
    @Test func schlafzielPasstZurKurve() {
        for hours in stride(from: 7.0, through: 9, by: 0.25) { #expect(BioAge.relative(hours, BioAge.sleepHours, neutral: 7) <= 1e-9) }
        #expect(BioAge.relative(9.5, BioAge.sleepHours, neutral: 7) > 0 && BioAge.relative(6.5, BioAge.sleepHours, neutral: 7) > 0)
    }

    @Test func mehrDatenMehrSicherheit() {
        #expect(bio({ $0.vo2Max = 48; $0.bodyFat = 0.18 })!.confidence > bio()!.confidence)
        #expect(bio()!.confidenceNote.contains("VO₂max"))
    }

    // MARK: Vertrauen

    /// Nur die Uhr, wie ohne Körpermessung, Blutwerte und Journal: früher 88 bis 90 %, jetzt unter der Hälfte.
    @Test func nurUhrdatenSindUngenau() throws {
        let b = try #require(bio({ $0.vo2Max = 48; $0.workouts = [workout(.running, $0.day, from: 17, minutes: 40, pulse: 140)] }))
        let trust = BioAgeTrust(b, blood: .none, today: lastDay)
        #expect(b.markers.filter { !$0.isMeasured }.map(\.id).sorted() == ["alcohol", "bodyFat", "smoking"])
        #expect(trust.value > 0.40 && trust.value < BioAgeTrust.fair && trust.blood == .missing)
        #expect(b.confidenceNote.hasPrefix("Dünne Datenlage"))
    }

    /// Auch wer Rauchen und Alkohol beantwortet, hat ohne Körper- und Blutwerte nur eine ungenaue Schätzung.
    @Test func gewohnheitenAlleinReichenNicht() throws {
        let journal = (1...40).flatMap { day in ["smoking", "alcohol"].map { JournalEntry(day: lastDay.adding(-day), tagID: $0, value: 0) } }
        let b = try #require(bio({ $0.vo2Max = 48; $0.workouts = [workout(.running, $0.day, from: 17, minutes: 40, pulse: 140)] }, journal: journal))
        #expect(b.markers.filter { !$0.isMeasured }.map(\.id) == ["bodyFat"])
        #expect(BioAgeTrust(b, blood: .none, today: lastDay).value < BioAgeTrust.fair)
    }

    /// Ohne Blutwerte ist bei 62 % Schluss, auch wenn sonst nichts fehlt. Mehr als 90 % gibt es nie.
    @Test func ohneBlutwerteIstBeiZweiDrittelnSchluss() throws {
        let b = try #require(complete()), trust = BioAgeTrust(b, blood: .none, today: lastDay)
        #expect(b.markers.allSatisfy(\.isMeasured) && abs(trust.value - 0.62) < 0.02 && trust.value < BioAgeTrust.good)
        let full = BioAgeTrust(b, blood: blood(days: 30), today: lastDay)
        #expect(full.blood == .current && full.value > BioAgeTrust.good && full.value <= 0.9 + 1e-9)
    }

    @Test func blutwerteVeralten() throws {
        let b = try #require(complete())
        func trust(_ days: Int) -> BioAgeTrust { BioAgeTrust(b, blood: blood(days: days), today: lastDay) }
        #expect(trust(365).blood == .current && trust(366).blood == .aging && trust(730).blood == .aging && trust(731).blood == .outdated)
        #expect(abs(trust(366).value - b.confidence - 0.14) < 1e-9 && trust(731).value == b.confidence)
    }

    /// Zeigen Blutwerte deutlich in die andere Richtung, machen sie die Schätzung nicht sicherer.
    @Test func widersprechendeBlutwerteStuetzenNicht() throws {
        var b = try #require(complete())
        b.biological = b.chronological - 3
        #expect(BioAgeTrust(b, blood: blood(days: 30, delta: 12), today: lastDay).blood == .contradicts)
        #expect(BioAgeTrust(b, blood: blood(days: 30, delta: 12), today: lastDay).value == b.confidence)
        b.biological = b.chronological + 3
        #expect(BioAgeTrust(b, blood: blood(days: 30, delta: 12), today: lastDay).blood == .current)
        #expect(BioAgeTrust(b, blood: blood(days: 30, delta: -20), today: lastDay).blood == .contradicts)
    }

    /// Unter 20 gibt es die Formel nicht, also verspricht die Seite dort auch nichts dafür.
    @Test func ohneFormelKeinVersprechen() throws {
        var b = try #require(complete())
        b.chronological = 19.5
        let trust = BioAgeTrust(b, blood: .none, today: lastDay)
        #expect(trust.blood == .unavailable && trust.missingBlood == 0 && trust.value == b.confidence)
        // Eine Abnahme mit 84 zählt ab 85 nicht weiter.
        b.chronological = 85
        #expect(BioAgeTrust(b, blood: blood(days: 30), today: lastDay).blood == .unavailable)
    }

    /// Was die Seite als fehlend nennt, ergibt mit dem Vertrauen zusammen genau das Höchste.
    @Test func fehlendesErgibtDenRest() throws {
        for b in [try #require(bio()), try #require(complete())] {
            #expect(abs(b.confidence + b.markers.reduce(0) { $0 + $1.missingTrust } - 0.62) < 1e-9)
        }
    }

    // MARK: Antworten aus der Einrichtung

    private func smoker(_ answer: Lifestyle.Smoking?, journal: Double? = nil) throws -> BioAgeReport.Marker {
        var profile = adult; profile.lifestyle = Lifestyle(smoking: answer)
        let entries = journal.map { value in (1...40).map { JournalEntry(day: lastDay.adding(-$0), tagID: "smoking", value: value) } } ?? []
        return try #require(bio(profile: profile, journal: entries)?.markers.first { $0.id == "smoking" })
    }

    /// Nach dem Aufhören sinkt der Beitrag, nach 20 Jahren ist er fast weg.
    @Test func rauchstoppZaehltMitDenJahren() throws {
        let years = try [Lifestyle.Smoking.current(perDay: 10), .former(stopped: 2024, perDay: 10), .former(stopped: 2016, perDay: 10), .former(stopped: 2000, perDay: 10), .never].map { try smoker($0).years }
        #expect(years == years.sorted(by: >) && years[0] > 2 && years[3] < 0.3 && years[4] == 0)
        #expect(try smoker(.former(stopped: 2016, perDay: 10)).valueText == "rauchfrei seit 2016")
        #expect(try smoker(nil).isMeasured == false)
        // Kenfield 2008: 0,49 gegenüber Rauchenden nach 15 bis 20 Jahren, nie geraucht 0,36.
        #expect(abs(Maths.curve(17.5, BioAge.afterSmoking) - (0.49 - 0.36) / (1 - 0.36)) < 0.01)
    }

    @Test func journalGehtVor() throws {
        #expect(try smoker(.never, journal: 10).valueText == "10,0 Zigaretten am Tag")
        // Laut Journal rauchfrei, laut Antwort nicht: wie gerade aufgehört.
        #expect(try smoker(.current(perDay: 10), journal: 0).years == smoker(.current(perDay: 10)).years)
        let days = (1...40).map { lastDay.adding(-$0) }
        #expect(KnownHabits([], today: lastDay).asksSmoking && KnownHabits([], today: lastDay).asksDrinking)
        let free = KnownHabits(days.flatMap { [JournalEntry(day: $0, tagID: "smoking", value: 0), JournalEntry(day: $0, tagID: "alcohol", value: 1)] }, today: lastDay)
        #expect(free.asksSmoking && !free.asksDrinking && free.cigarettes == 0)
        #expect(!KnownHabits(days.map { JournalEntry(day: $0, tagID: "smoking", value: 5) }, today: lastDay).asksSmoking)
    }

    @Test func alkoholFrueherZaehltNicht() {
        #expect(BioAge.drinking(nil, .former)?.years == 0 && BioAge.drinking(nil, .current(perWeek: 20))!.years > 1)
        #expect(BioAge.drinking(1, .current(perWeek: 40))?.text == "7,0 Gläser je Woche" && BioAge.drinking(nil, nil) == nil)
    }

    /// Mit Antworten steigt das Vertrauen auf der Seite, nach außen ändert sich nichts.
    @Test func antwortenBleibenAufDerSeite() throws {
        var profile = adult; profile.lifestyle = Lifestyle(smoking: .current(perDay: 20), drinking: .current(perWeek: 30), isDone: true)
        let without = run(history(60)), with = run(history(60), profile: profile)
        #expect(with.bioAge!.biological > without.bioAge!.biological && abs(with.bioAge!.confidence - without.bioAge!.confidence - 0.07) < 1e-9)
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(with.shareableBioAge!) == encoder.encode(without.bioAge!))
    }

    /// Profile aus früheren Fassungen kennen das Feld nicht.
    @Test func altesProfilBleibtLesbar() throws {
        var old = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(adult)) as? [String: Any])
        #expect(old["lifestyle"] == nil && old["seenAgeWeek"] == nil)
        old["name"] = "Alt"
        let read = try JSONDecoder().decode(UserProfile.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(read.lifestyle == nil && read.seenAgeWeek == nil && read.name == "Alt")
        var new = adult; new.lifestyle = Lifestyle(smoking: .former(stopped: 2010, perDay: 8), drinking: .former, isDone: true); new.seenAgeWeek = lastDay.monday
        #expect(try JSONDecoder().decode(UserProfile.self, from: JSONEncoder().encode(new)) == new)
    }

    /// Verdeckt ist jede Wochenrechnung genau einmal, auch beim ersten Start nach dem Update.
    @Test func neueWocheGenauEinmal() {
        let b = bio()!
        #expect(b.isNew(after: nil) && b.isNew(after: b.asOf.adding(-7)))
        #expect(!b.isNew(after: b.asOf) && !b.isNew(after: b.nextUpdate))
        #expect(run(history(60), now: at(lastDay, 8)).bioAge!.isNew(after: b.asOf) == false)
    }

    /// Gefeiert wird nur, was auf der Seite auch als jünger dasteht.
    @Test func guteNachricht() {
        func report(_ age: Double, before: Double?) -> BioAgeReport {
            var b = bio()!
            b.chronological = 38; b.biological = age; b.weekChange = before.map { age - $0 }
            b.history = [before, age].compactMap { $0 }.map { Sample(Date(timeIntervalSince1970: 0), $0) }
            return b
        }
        #expect(report(36, before: 35).isGoodNews && report(37.5, before: nil).isGoodNews)
        #expect(report(40, before: 40.3).isGoodNews)
        #expect(!report(40, before: 39).isGoodNews && !report(40, before: 40).isGoodNews && !report(37.8, before: nil).isGoodNews)
        // Beide Zahlen lauten 40,1: Auf der Seite steht „Wie letzte Woche“.
        #expect(!report(40.06, before: 40.14).isGoodNews)
    }

    /// Die Änderung passt zu den beiden Zahlen, die im Verlauf stehen.
    @Test func wochenaenderungPasstZurAnzeige() {
        var b = bio()!
        b.biological = 36.94; b.history[b.history.count - 1].value = 36.94; b.history[b.history.count - 2].value = 37.06; b.weekChange = -0.12
        #expect(b.weekGap?.years == -0.2)
        b.weekChange = nil
        #expect(b.weekGap == nil)
    }

    private func complete() -> BioAgeReport? {
        let days = (1...40).map { lastDay.adding(-$0) }
        return bio({ $0.vo2Max = 48; $0.bodyFat = 0.18; $0.workouts = [workout(.running, $0.day, from: 17, minutes: 40, pulse: 140)] },
                   journal: days.flatMap { day in ["smoking", "alcohol"].map { JournalEntry(day: day, tagID: $0, value: 0) } })
    }
    private func blood(days: Int, delta: Double = -5) -> PhenoAgeState {
        .ready([PhenoAgeReport(day: lastDay.adding(-days), value: 30 + delta, age: 30, ageGroup: "20 bis 39", usualLow: -12.5, usualHigh: 1.6)])
    }
}
