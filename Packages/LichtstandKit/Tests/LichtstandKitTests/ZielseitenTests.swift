import Foundation
import Testing
@testable import LichtstandKit

/// Grenzen, Schritte und Rechenweg auf den Seiten für Kalorien, Protein, Wasser und Gewicht.
@Suite struct ZielseitenTests {
    private func suggest(_ change: (inout UserProfile) -> Void = { _ in }, _ records: [DayKey: DayRecord] = [:], from profile: UserProfile = adult) -> GoalSuggestion {
        var profile = profile; change(&profile)
        return GoalSuggestion(profile: profile, records: records, now: at(lastDay, 22), calendar: berlin)
    }
    private func burned(_ kcal: Double, weight: Double? = 80) -> [DayKey: DayRecord] { history(20) { $1.basalKcal = 1000; $1.activeKcal = kcal - 1000; $1.weightKg = weight } }

    @Test func schritteBleibenImRaster() {
        #expect(GoalRange.water.stepped(2500, up: true) == 2750 && GoalRange.water.stepped(2500, up: false) == 2250)
        #expect(GoalRange.water.stepped(2600, up: true) == 2750 && GoalRange.water.stepped(2600, up: false) == 2500)
        // Jeder Tipp zählt, auch wo Zehntel im Rechner nicht aufgehen.
        var value = 0.8, count = 0
        while GoalRange.protein.canStep(value, up: true) { value = GoalRange.protein.stepped(value, up: true); count += 1; if count > 50 { break } }
        #expect(value == 3 && count == 22)
        while GoalRange.protein.canStep(value, up: false) { value = GoalRange.protein.stepped(value, up: false); count -= 1; if count < -50 { break } }
        #expect(value == 0.8 && count == 0)
    }

    /// Ein Ziel von früher außerhalb der Grenzen bleibt, bis jemand tippt, und geht dann nur zurück in den Bereich.
    @Test func altesZielAusserhalb() {
        #expect(!GoalRange.energy.allows(800) && GoalRange.energy.stepped(800, up: false) == 800 && GoalRange.energy.stepped(800, up: true) == 1200)
        #expect(!GoalRange.water.allows(7000) && GoalRange.water.stepped(7000, up: true) == 7000 && GoalRange.water.stepped(7000, up: false) == 6000)
        #expect(GoalRange.energy.allows(1200) && GoalRange.energy.allows(6000) && GoalRange.water.allows(1000) && GoalRange.water.allows(6000))
    }

    @Test func altesZielGehtBeimLadenNichtVerloren() throws {
        var old = adult; old.kcalGoal = 800; old.waterGoalMl = 7000; old.proteinPerKg = 3.5; old.weightGoalKg = 15
        let read = try JSONDecoder().decode(UserProfile.self, from: JSONEncoder().encode(old))
        #expect(read == old && read.ownKcalGoal == 800 && suggest(from: read).goal.kcal == 800)
        for wrong in [0, -5, Double.infinity] { var p = adult; p.kcalGoal = wrong; #expect(p.ownKcalGoal == nil) }
    }

    /// Ausgangswert und Änderung ergeben zusammen genau das Ziel im Bericht, sonst nennt die Seite die Grenze.
    @Test func rechenwegGehtAuf() throws {
        for kcal in [1450.0, 1500, 2347, 2500, 4900, 5600] {
            for target in [nil, 70.0, 79.5, 95] {
                var p = adult; p.weightGoalKg = target
                let records = burned(kcal), energy = suggest({ _ in }, records, from: p).energy, report = try #require(run(records, profile: p).days[lastDay]?.nutrition)
                #expect(energy.source == .burned && energy.kcal == report.goal.kcal && energy.automatic == energy.kcal)
                #expect(energy.steps.first?.value == "\(Text.number(energy.base)) kcal" && energy.steps.last?.value == "\(Text.number(report.goal.kcal)) kcal")
                #expect((energy.base + energy.change == energy.kcal) == (energy.stepsNote == nil), "\(kcal), Ziel \(String(describing: target))")
            }
        }
    }

    @Test func saetzeZumKalorienziel() {
        let known = burned(2250)
        #expect(suggest({ _ in }, known).energy.note == "Dein Verbrauch der letzten 14 Tage")
        #expect(suggest({ $0.weightGoalKg = 62 }, known).energy.note == "Dein Verbrauch, 2.250 kcal, minus 300 für dein Gewichtsziel")
        #expect(suggest({ $0.weightGoalKg = 90 }, known).energy.note == "Dein Verbrauch, 2.250 kcal, plus 250 für dein Gewichtsziel")
        #expect(suggest({ $0.weightGoalKg = 62 }, burned(1500)).energy.note == "Dein Verbrauch, 1.500 kcal, minus 300 für dein Gewichtsziel, aber nie unter 1.400")
        #expect(suggest({ $0.weightGoalKg = 62 }, burned(1500)).energy.stepsNote == "Das automatische Ziel liegt nie unter 1.400 kcal.")
        #expect(suggest({ _ in }, history(1) { $1.weightKg = 80; $1.basalKcal = nil; $1.activeKcal = nil }).energy.note == "Geschätzt aus Geschlecht, Größe, Gewicht und Alter")
        #expect(suggest(from: UserProfile()).energy.note == "Richtwert, bis Lichtstand deinen Verbrauch kennt" && suggest(from: UserProfile()).energy.source == .reference)
    }

    @Test func wirkungDesGewichtsziels() {
        let known = burned(2250)
        #expect(suggest({ $0.weightGoalKg = 62 }, known).energy.steps == [.init(label: "Dein Verbrauch", value: "2.250 kcal"), .init(label: "Zum Abnehmen", value: "300 kcal weniger"), .init(label: "Kalorienziel", value: "1.950 kcal")])
        #expect(suggest({ $0.weightGoalKg = 90 }, known).energy.steps[1] == .init(label: "Zum Zunehmen", value: "250 kcal mehr"))
        #expect(suggest({ $0.weightGoalKg = 80.5 }, known).energy.steps[1] == .init(label: "Zum Halten", value: "bleibt gleich"))
    }

    /// Ein eigenes Ziel bleibt auch mit Gewichtsziel, und daneben steht, was automatisch gälte.
    @Test func eigenesZielBleibtMitGewichtsziel() {
        let shown = suggest({ $0.kcalGoal = 2100; $0.weightGoalKg = 62 }, burned(2250))
        #expect(shown.goal.kcal == 2100 && shown.energy.automatic == 1950 && shown.energy.note == "Automatisch wären es 1.950 kcal")
        #expect(shown.energy.steps.map(\.value) == ["2.100 kcal", "1.950 kcal"] && shown.energy.stepsNote != nil)
    }

    @Test func womitDasProteinRechnet() {
        let known = suggest({ $0.proteinPerKg = 1.6 }, burned(2500))
        #expect(known.protein.note == "Gerechnet mit deinem Gewicht, 80,0 kg." && known.goal.protein == 128 && !known.isProteinCapped)
        // 3 × 80 = 240 g wären 960 kcal, 40 % von 2.200 sind 880.
        let capped = suggest({ $0.proteinPerKg = 3; $0.weightGoalKg = 70 }, burned(2500))
        #expect(capped.goal.protein == 220 && capped.isProteinCapped)
        #expect(suggest().protein.source == .height)
        #expect(suggest(from: UserProfile()).protein.note.hasSuffix("mit 72 kg.") && suggest(from: UserProfile()).goal.protein == 115)
    }
}
