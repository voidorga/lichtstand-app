import Foundation
import Testing
@testable import LichtstandKit

@Suite struct KraftTests {
    @Test func epley() {
        #expect(abs(StrengthMath.oneRepMax(weight: 100, reps: 10) - 133.333) < 0.001); #expect(StrengthMath.oneRepMax(weight: 100, reps: 5) > 116.6)
        #expect(StrengthMath.oneRepMax(weight: 100, reps: 1) == 100); #expect(StrengthMath.oneRepMax(weight: 100, reps: 0) == 0); #expect(StrengthMath.oneRepMax(weight: 0, reps: 8) == 0)
    }

    @Test func scheiben() {
        let sizes = [25.0, 20, 15, 10, 5, 2.5, 1.25]
        #expect(StrengthMath.plates(for: 100, bar: 20, available: sizes) == [25, 15]); #expect(StrengthMath.plates(for: 142.5, bar: 20, available: sizes) == [25, 25, 10, 1.25])
        #expect(StrengthMath.plates(for: 20, bar: 20, available: sizes) == []); #expect(StrengthMath.plates(for: 60, bar: 20, available: []) == [])
        // Gierig wäre 25 + Rest 15 nicht lösbar.
        #expect(StrengthMath.plates(for: 100, bar: 20, available: [25, 20]) == [20, 20])
        // Nicht erreichbar: nächstkleinere Beladung.
        #expect(StrengthMath.plates(for: 63, bar: 20, available: sizes) == [20, 1.25])
        #expect(StrengthMath.plates(for: .nan, bar: 20, available: sizes) == [])
    }

    @Test func fortschritt() {
        let a = session(DayKey(number: lastDay.number - 7), weight: 100), b = session(weight: 105)
        var open = session(weight: 200); open.blocks[0].sets = open.blocks[0].sets.map { var s = $0; s.done = false; return s }
        let p = StrengthMath.progress(for: "barbell-back-squat", in: [b, open, a])
        #expect(p.oneRepMaxCurve.count == 2 && p.oneRepMaxCurve[0].value < p.oneRepMaxCurve[1].value)
        #expect(abs(p.bestOneRepMax! - 122.5) < 0.01); #expect(p.volumeCurve.last!.value == 2625); #expect(p.lastSets.first!.weightKg == 105)
        let none = StrengthMath.progress(for: "plank", in: [a]); #expect(none.bestOneRepMax == nil && none.lastSets.isEmpty)
    }

    /// Das iPhone und die Uhr beginnen eine Routine mit den Werten vom letzten Mal.
    @Test func vorlageMitLetztenWerten() {
        let template = ExerciseBlock(exerciseID: "barbell-back-squat", sets: [StrengthSet(kind: .warmup, reps: 10), StrengthSet(reps: 5), StrengthSet(reps: 5)], restSeconds: 90)
        let filled = StrengthMath.filled(Routine(name: "Beine", blocks: [template]), from: [session(DayKey(number: lastDay.number - 7), sets: 1, weight: 90), session(sets: 1, weight: 100, reps: 6)]).blocks[0]
        // Aufwärmen hat kein Gegenstück und bleibt. Der zweite Arbeitssatz fehlte zuletzt und übernimmt nur das Gewicht.
        #expect(filled.sets.map(\.weightKg) == [0, 100, 100] && filled.sets.map(\.reps) == [10, 6, 5])
        #expect(filled.id == template.id && filled.sets.map(\.id) == template.sets.map(\.id) && filled.restSeconds == 90 && !filled.sets.contains(where: \.done))
        #expect(StrengthMath.filled(template, from: []) == template)
        // Leichter geplante Sätze behalten ihr Gewicht.
        let falling = ExerciseBlock(exerciseID: "barbell-back-squat", sets: [100, 80, 80].map { StrengthSet(weightKg: $0, reps: 5) })
        #expect(StrengthMath.filled(falling, from: [session(sets: 2, weight: 105)]).sets.map(\.weightKg) == [105, 105, 105])
        #expect(StrengthMath.filled(falling, from: [session(sets: 1, weight: 105)]).sets.map(\.weightKg) == [105, 80, 80])
    }

    // MARK: Rekord und letztes Mal

    private func done(_ kg: Double, _ reps: Int, seconds: Int? = nil, kind: SetKind = .work) -> StrengthSet { StrengthSet(kind: kind, weightKg: kg, reps: reps, seconds: seconds, done: true) }

    @Test func rekordNurWennWirklichBesser() {
        let before = [done(60, 8), done(60, 8)], better = done(62.5, 8)
        #expect(StrengthMath.record(in: [done(60, 8), better], since: before) == StrengthRecord(setID: better.id, value: .maximum(62.5 * (1 + 8.0 / 30), before: 60 * (1 + 8.0 / 30))))
        #expect(StrengthMath.record(in: [done(60, 8)], since: before) == nil && StrengthMath.record(in: [better], since: []) == nil && StrengthMath.record(in: [], since: before) == nil)
        // Offene, Aufwärm- und Abkühlsätze zählen auf keiner Seite, weniger ist keiner.
        for set in [StrengthSet(weightKg: 90, reps: 8), done(90, 8, kind: .warmup), done(90, 8, kind: .cooldown), done(60, 7), done(57.5, 8)] { #expect(StrengthMath.record(in: [set], since: before) == nil) }
        #expect(StrengthMath.record(in: [better], since: before + [done(90, 8, kind: .warmup)])?.setID == better.id)
        // Bei Gleichstand gilt der erste.
        #expect(StrengthMath.record(in: [better, done(62.5, 8)], since: before)?.setID == better.id)
    }

    /// Gewicht, Volumen und geschätztes Maximum können auf verschiedenen Sätzen liegen.
    @Test func rekordeJeArt() {
        let before = [done(60, 8), done(80, 3)]
        let heavy = done(82.5, 1), long = done(60, 15), strong = done(80, 6)
        // Ein schwerer Einzelner schlägt nur das Gewicht, ein langer Satz nur das Volumen: Über zwölf Wiederholungen ist der Schätzwert zu ungenau.
        #expect(StrengthMath.records(in: [heavy], since: before) == [StrengthRecord(setID: heavy.id, value: .weight(82.5, before: 80))])
        #expect(StrengthMath.records(in: [long], since: before) == [StrengthRecord(setID: long.id, value: .volume(900, before: 480))])
        let all = StrengthMath.records(in: [heavy, long, strong], since: before)
        #expect(all.map(\.setID) == [strong.id, heavy.id, long.id])
        #expect(StrengthMath.record(in: [heavy, long, strong], since: before) == all.first)
        // Beim selben Gewicht der Satz mit den meisten Wiederholungen, bei völligem Gleichstand der frühere.
        let short = done(90, 2), longer = done(90, 3), again = done(90, 3)
        #expect(Set(StrengthMath.records(in: [short, longer, again], since: before).map(\.setID)) == [longer.id])
        // Beim ersten Mal, ohne altes Gewicht und bei gleichen Werten gibt es keinen.
        #expect(StrengthMath.records(in: [heavy, long], since: []).isEmpty && StrengthMath.records(in: [heavy], since: [done(0, 20)]).isEmpty && StrengthMath.records(in: before, since: before).isEmpty)
    }

    /// Am Ende eines Plans zählt jede Übung mit Rekord einmal, verglichen nur mit früheren Trainings.
    @Test func rekordeEinesTrainings() {
        func session(_ day: Int, _ sets: [(String, StrengthSet)]) -> StrengthSession {
            StrengthSession(title: "A", start: lastDay.adding(day).start(), blocks: sets.map { ExerciseBlock(exerciseID: $0.0, sets: [$0.1]) })
        }
        let first = session(0, [("bench", done(60, 8)), ("row", done(50, 8))]), second = session(2, [("bench", done(70, 3)), ("bench", done(65, 8)), ("row", done(50, 8)), ("squat", done(90, 5))])
        let third = session(4, [("row", done(80, 8))]), all = [third, second, first]
        #expect([first, second, third].map { StrengthMath.recordCount(in: $0, earlier: all) } == [0, 1, 1])
    }

    @Test func rekordOhneGewichtUndNachZeit() {
        let pull = done(0, 12), hold = done(0, 0, seconds: 50)
        #expect(StrengthMath.record(in: [pull], since: [done(0, 10)]) == StrengthRecord(setID: pull.id, value: .reps(12, before: 10)))
        #expect(StrengthMath.record(in: [pull], since: [done(0, 12)]) == nil && StrengthMath.record(in: [pull], since: [done(5, 8)]) == nil, "Mit Zusatzgewicht nicht vergleichbar")
        #expect(StrengthMath.record(in: [done(0, 0, seconds: 40), hold], since: [done(0, 0, seconds: 45)]) == StrengthRecord(setID: hold.id, value: .seconds(50, before: 45)))
        #expect(StrengthMath.record(in: [hold], since: [pull]) == nil && StrengthMath.record(in: [pull], since: [hold]) == nil, "Zeit und Wiederholungen nie gegeneinander")
        #expect(StrengthMath.record(in: [pull, hold], since: [done(0, 10), done(0, 0, seconds: 45)])?.setID == pull.id)
    }

    @Test func letztesMalZusammengefasst() {
        let sets = [done(20, 10, kind: .warmup), done(60, 8), done(60, 7), done(62.5, 6), done(60, 8), StrengthSet(weightKg: 60, reps: 8), done(60, 0, seconds: 30)]
        #expect(StrengthMath.runs(sets).map { $0.map(\.id) } == [[sets[1].id, sets[2].id], [sets[3].id], [sets[4].id], [sets[6].id]])
        #expect(StrengthMath.runs([]).isEmpty && StrengthMath.runs([sets[0]]).isEmpty)
        // Geplante Sätze einer Routine sind noch offen.
        #expect(StrengthMath.groups([StrengthSet(weightKg: 60, reps: 8), StrengthSet(weightKg: 60, reps: 6), StrengthSet(weightKg: 50, reps: 8)]).map(\.count) == [2, 1])
    }

    /// Wer zuletzt umgeschaltet hat, beginnt wieder so.
    @Test func zaehlweiseVomLetztenMal() {
        let hold = ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 40)]), counted = ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(reps: 8)])
        func last(_ set: StrengthSet) -> [StrengthSession] { var s = session(exercise: "plank", sets: 1); s.blocks[0].sets = [set]; return [s] }
        #expect(StrengthMath.filled(hold, from: last(done(0, 12))).sets.map { [$0.reps, $0.seconds ?? -1] } == [[12, -1]])
        #expect(StrengthMath.filled(counted, from: last(done(0, 0, seconds: 55))).sets.map { [$0.reps, $0.seconds ?? -1] } == [[0, 55]])
        #expect(StrengthMath.filled(hold, from: last(done(0, 0))).sets[0].seconds == 40)
    }

    @Test func wochensaetzeUndErholung() {
        let s = run(history(20), strength: [session(DayKey(number: lastDay.number - 1), sets: 6), session(DayKey(number: lastDay.number - 20), sets: 9)]).strength!
        #expect(s.weeklySets[.quads] == 6 && s.weeklySets[.hamstrings] == 3 && s.weeklySets[.chest] == nil)
        #expect(s.muscleFreshness[.quads]! < s.muscleFreshness[.hamstrings]!); #expect(s.muscleFreshness[.chest] == 1)
        #expect(s.weeklyVolume.count == 4 && s.weeklyVolume.map(\.value) == [4500, 0, 0, 3000])
        #expect(run(history(20)).strength == nil)
        let later = run(history(20, until: DayKey(number: lastDay.number)), strength: [session(DayKey(number: lastDay.number - 5), sets: 6)]).strength!
        #expect(later.muscleFreshness[.quads]! > s.muscleFreshness[.quads]!)
    }

    @Test func eigeneUebungZaehlt() {
        let own = Exercise(id: "own", name: "Eigene", primary: [.calves], equipment: .other)
        #expect(run(history(5), strength: [session(exercise: "own", sets: 4)], custom: [own]).strength!.weeklySets[.calves] == 4)
        #expect(run(history(5), strength: [session(exercise: "own", sets: 4)]).strength!.weeklySets.isEmpty)
    }

    @Test func fussballBelastetBeineOhneSaetze() {
        let out = run(history(20) { if $0 == 0 { $1.workouts = [workout(.football, $1.day, from: 18, minutes: 90, effort: 8)] } }, strength: [session(DayKey(number: lastDay.number - 13), exercise: "dumbbell-curl")])
        #expect(out.strength!.muscleFreshness[.quads]! < 0.6)
    }
}
