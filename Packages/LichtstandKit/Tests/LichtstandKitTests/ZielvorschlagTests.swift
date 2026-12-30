import Foundation
import Testing
@testable import LichtstandKit

@Suite struct ZielvorschlagTests {
    private let now = at(lastDay, 22)
    private func suggest(_ profile: UserProfile, _ records: [DayKey: DayRecord] = [:], weight: Double? = nil) -> GoalSuggestion {
        GoalSuggestion(profile: profile, records: records, typedWeight: weight, now: now, calendar: berlin)
    }

    /// Die Einrichtung verspricht genau das Ziel, das danach auf der Ernährungsseite steht.
    @Test func gleichWieImBericht() throws {
        let short = history(3) { offset, r in if offset == 2 { r.weightKg = 82 } }
        let long = history(20) { offset, r in r.activeKcal = 500 + Double(offset) * 20; if offset == 5 { r.weightKg = 82 }; if offset == 3 { r.basalKcal = 100; r.activeKcal = 200 } }
        for records in [short, long] {
            for target in [nil, 70.0, 95] {
                for (level, isDaily) in [(nil, false), (.active, false), (.active, true)] as [(ActivityLevel?, Bool)] {
                    var p = adult; p.weightGoalKg = target; p.activity = level; p.adjustGoalDaily(isDaily, from: lastDay)
                    let report = try #require(run(records, profile: p).days[lastDay]?.nutrition), shown = suggest(p, records)
                    #expect(shown.goal == report.goal && shown.plan.goal == report.scoreGoal && shown.weight == 82)
                }
            }
        }
    }

    /// Von Hand: (10 × 80 + 6,25 × 180 − 5 × 30 + 5) × 1,5 = 2.670, mit Ziel darunter 300 weniger. Protein 80 × 1,6.
    @Test func ausGewichtUndProfil() {
        #expect(suggest(adult, weight: 80).goal.kcal == 2670 && suggest(adult, weight: 80).goal.protein == 128)
        var lose = adult; lose.weightGoalKg = 75
        #expect(suggest(lose, weight: 80).goal.kcal == 2370)
    }

    @Test func eingegebenesGehtVorUndOhneAllesGibtEsEinZiel() {
        #expect(suggest(adult, history(3) { $1.weightKg = 90 }, weight: 80).weight == 80)
        #expect(suggest(UserProfile()).weight == nil && suggest(UserProfile()).goal.kcal == 2250)
    }
}
