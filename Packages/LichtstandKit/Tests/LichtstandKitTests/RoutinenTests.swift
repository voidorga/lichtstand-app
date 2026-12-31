import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

private let now = at(lastDay, 19)
private func routine(_ name: String, _ category: String? = nil, pinned: Bool? = nil) -> Routine {
    var routine = Routine(name: name)
    routine.routineCategory = category; routine.isPinned = pinned
    return routine
}

/// Kategorie, Anheften und Reihenfolge der Routinen.
@Suite struct RoutinenTests {
    /// Eine Datei aus der Fassung ohne Kategorie bleibt lesbar und nach dem Zurückschreiben Zeichen für Zeichen gleich.
    @Test func alteRoutineBleibtGleich() throws {
        let old = #"[{"blocks":[{"exerciseID":"plank","id":"20000000-0000-4000-8000-000000000001","note":"","restSeconds":60,"sets":[{"done":false,"id":"30000000-0000-4000-8000-000000000001","kind":"work","reps":0,"seconds":40,"weightKg":0}]}],"id":"10000000-0000-4000-8000-000000000001","name":"Rumpf","note":"Matte"}]"#
        let read = try JSONDecoder().decode([Routine].self, from: Data(old.utf8))
        #expect(read[0].routineCategory == nil && read[0].isPinned == nil && read[0].blocks[0].sets[0].isTimed)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let written = String(decoding: try encoder.encode(read), as: UTF8.self)
        #expect(written == old)
        let sorted = routine("Beine", "Unterkörper", pinned: true)
        let again = try JSONDecoder().decode(Routine.self, from: JSONEncoder().encode(sorted))
        #expect(again == sorted)
    }

    /// Eigene Übungen aus der älteren Fassung kennen „Nur Wdh.“ nicht.
    @Test func alteEigeneUebung() throws {
        let old = #"{"equipment":"other","hint":"","id":"eigen-1","isTimed":false,"name":"Klettern","primary":["lats"],"secondary":[]}"#
        #expect(try JSONDecoder().decode(Exercise.self, from: Data(old.utf8)).countsRepsOnly == nil)
    }

    /// Die Uhr bekommt weder Kategorie noch Anheften, auch keine mit der älteren App.
    @Test func uhrBekommtKeineKategorie() throws {
        let state = PhoneState(snapshot: Snapshot(day: lastDay), routines: [routine("Beine", "Zwirbelfach", pinned: true)], exercises: [], maxHeartRate: 190)
        let text = String(decoding: try JSONEncoder().encode(state), as: UTF8.self)
        #expect(!text.contains("Zwirbelfach") && !text.contains("routineCategory") && !text.contains("isPinned"))
    }

    /// Kein Weg zu Assistent, eigener KI oder Server kennt die Kategorie.
    @Test func kategorieBleibtHier() throws {
        var plain = World.shared, sorted = World.shared
        plain.own.routines = [Routine(name: "Beine", blocks: StarterRoutines.all[0].blocks)]
        sorted.own.routines = plain.own.routines
        sorted.own.routines[0].routineCategory = "Zwirbelfach"; sorted.own.routines[0].isPinned = true
        let same = AreaExport.data(.training, in: plain.read) == AreaExport.data(.training, in: sorted.read)
        #expect(same && sorted.read.routines == plain.read.routines && sorted.get("get_plans") == plain.get("get_plans"))
        // Auch das Kennzeichen des gelesenen Stands bleibt: Wer nur umsortiert, wird bei einer Änderung der KI nicht extra gefragt.
        #expect(SentCopies.mark(sorted.own.routines[0]) == SentCopies.mark(plain.own.routines[0]))
    }

    /// Ändert der Assistent eine Routine, bleibt sie angeheftet und in ihrer Kategorie.
    @Test func aenderungBehaeltKategorie() throws {
        var world = World.shared
        world.own.routines = [Routine(name: "Beine", blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: [StrengthSet(weightKg: 60, reps: 5)])])]
        world.own.routines[0].routineCategory = "Unterkörper"; world.own.routines[0].isPinned = true
        let after = try saved(["exercise_id": "barbell-back-squat", "sets": 1, "reps": 5, "weight_kg": 80, "rest_seconds": 120], in: world).get()
        #expect(after.routineCategory == "Unterkörper" && after.isPinned == true && after.blocks[0].sets[0].weightKg == 80)
    }

    /// Auf Dauer umgestellt darf der Assistent die Übung auch so ändern. In einer neuen Routine gilt weiter, wie die Übung zählt.
    @Test func umgestellteUebungLaesstSichAendern() throws {
        var world = World.shared
        world.own.routines = [Routine(name: "Beine", blocks: [ExerciseBlock(exerciseID: "barbell-back-squat", sets: [StrengthSet(weightKg: 20, seconds: 30)])])]
        let hold: JSONValue = ["exercise_id": "barbell-back-squat", "sets": 1, "seconds": 45, "weight_kg": 20, "rest_seconds": 120]
        let lift: JSONValue = ["exercise_id": "barbell-back-squat", "sets": 1, "reps": 5, "weight_kg": 20, "rest_seconds": 120]
        #expect(try saved(hold, in: world).get().blocks[0].sets[0].seconds == 45)
        #expect(try saved(lift, in: world).get().blocks[0].sets[0].seconds == nil)
        world.own.routines[0].blocks[0].sets[0] = StrengthSet(weightKg: 20, reps: 5)
        let refused = saved(hold, in: world)
        #expect(throws: (any Error).self) { try refused.get() }
    }

    private func saved(_ block: JSONValue, in world: World) -> Result<Routine, any Error> {
        Result {
            let id: JSONValue = .string(world.own.routines[0].id.uuidString)
            let outcome = try ActionEngine.plan("save_routine", ["id": id, "name": "Beine", "blocks": .array([block])], channel: .assistant, in: world.edit()).get()
            guard case .routine(_, let after?)? = outcome.edits.first else { throw NoRoutine() }
            return after
        }
    }
    private struct NoRoutine: Error {}

    @Test func abschnitte() {
        let all = [routine("A", "Oberkörper", pinned: true), routine("B", "Oberkörper"), routine("C", " rumpf "), routine("D", "Rumpf"), routine("E"), routine("F", "Zuhause", pinned: true)]
        #expect(RoutineShelf.names(in: all) == ["Oberkörper", "rumpf", "Zuhause"])
        let sections = RoutineShelf.sections(all)
        #expect(sections.map(\.title) == ["Angeheftet", "Oberkörper", "rumpf", "Ohne Kategorie"])
        #expect(sections.map { $0.routines.map(\.name) } == [["A", "F"], ["B"], ["C", "D"], ["E"]])
        #expect(Set(sections.map(\.id)).count == sections.count)
        #expect(RoutineShelf.sections(all, only: "Oberkörper").map { $0.routines.map(\.name) } == [["A"], ["B"]])
        #expect(RoutineShelf.sections([routine("E")]).map(\.title) == [nil] && RoutineShelf.sections([]).isEmpty)
        #expect(RoutineShelf.count("RUMPF", in: all) == 2)
    }

    @Test func kategorienamen() {
        #expect(RoutineShelf.cleaned("  Ober \n körper ") == "Ober körper" && RoutineShelf.cleaned("   ") == nil && RoutineShelf.cleaned(nil) == nil)
        #expect(RoutineShelf.cleaned(String(repeating: "a", count: 80))?.count == RoutineShelf.longestName)
        #expect(RoutineShelf.known("rumpf", among: ["Rumpf"]) == "Rumpf" && RoutineShelf.known("Neu ", among: ["Rumpf"]) == "Neu" && RoutineShelf.known(" ", among: ["Rumpf"]) == nil)
    }

    @Test func duplizieren() {
        var old = routine("Beine", "Unterkörper", pinned: true)
        old.blocks = StarterRoutines.all[0].blocks; old.note = "Donnerstags"
        let copy = old.duplicate(named: "Beine (Kopie)")
        let ids = Set(old.blocks.map(\.id) + old.blocks.flatMap(\.sets).map(\.id)), others = Set(copy.blocks.map(\.id) + copy.blocks.flatMap(\.sets).map(\.id))
        #expect(copy.id != old.id && ids.isDisjoint(with: others) && copy.name == "Beine (Kopie)")
        #expect(copy.routineCategory == "Unterkörper" && copy.isPinned == nil && copy.note == "Donnerstags" && copy.blocks.map(\.exerciseID) == old.blocks.map(\.exerciseID))
    }

    /// Eine Kopie der Kopie bekommt eine Nummer, kein zweites „(Kopie)“.
    @Test func namenDerKopien() {
        #expect(RoutineShelf.copyName(of: "Beine", among: ["Beine"]) == "Beine (Kopie)")
        #expect(RoutineShelf.copyName(of: "Beine (Kopie)", among: ["Beine", "Beine (Kopie)"]) == "Beine (Kopie 2)")
        #expect(RoutineShelf.copyName(of: "Beine", among: ["Beine", "Beine (Kopie)", "Beine (Kopie 2)"]) == "Beine (Kopie 3)")
        #expect(RoutineShelf.copyName(of: "Beine (Kopie 2)", among: ["Beine (Kopie 2)"]) == "Beine (Kopie)")
        #expect(RoutineShelf.copyName(of: "Tag (kurz)", among: []) == "Tag (kurz) (Kopie)")
    }

    /// Ändert eine verbundene KI die Routine, während das Blatt offen ist, bleibt ihre Änderung stehen. Umgeordnet wird nur.
    @Test func umordnenAendertNurDiePlaetze() {
        func block(_ id: String, _ weight: Double, group: Int? = nil) -> ExerciseBlock { ExerciseBlock(exerciseID: id, sets: [StrengthSet(weightKg: weight, reps: 5)], supersetGroup: group) }
        let opened = [block("a", 10), block("b", 20), block("c", 30)]
        let wanted = [opened[2].id, opened[0].id, opened[1].id]
        #expect(opened.ordered(by: wanted).map(\.exerciseID) == ["c", "a", "b"])
        var now = opened
        now[0].sets[0].weightKg = 80; now.remove(at: 1); now.insert(block("neu", 5), at: 1)
        let saved = now.ordered(by: wanted)
        #expect(saved.map(\.exerciseID) == ["c", "a", "neu"] && saved.map { $0.sets[0].weightKg } == [30, 80, 5])
        #expect(now.ordered(by: []).map(\.exerciseID) == ["a", "neu", "c"])
        // Getrennt endet ein Supersatz, wieder nebeneinander gilt er weiter.
        let pair = [block("a", 0, group: 1), block("b", 0, group: 1), block("c", 0)], ids = pair.map(\.id)
        #expect(pair.ordered(by: [ids[0], ids[2], ids[1]]).allSatisfy { $0.supersetGroup == nil })
        #expect(pair.ordered(by: [ids[2], ids[1], ids[0]]).map(\.supersetGroup) == [nil, 1, 1])
    }

    /// „Nur Wdh.“ zeigt kein Gewicht, also darf auch keines vom letzten Mal oder aus der Vorlage mitzählen. Erledigte Sätze bleiben.
    @Test func nurWiederholungenOhneGewicht() {
        var climb = Exercise(id: "eigen-1", name: "Klettern", primary: [.lats], equipment: .other)
        let block = ExerciseBlock(exerciseID: "eigen-1", sets: [StrengthSet(weightKg: 20, reps: 8), StrengthSet(weightKg: 20, reps: 8)])
        let last = StrengthSession(title: "", start: now, end: now, blocks: [ExerciseBlock(exerciseID: "eigen-1", sets: [StrengthSet(weightKg: 25, reps: 6, done: true)])])
        func weights(_ exercise: Exercise) -> [Double] {
            StrengthMath.filled(Routine(name: "A", blocks: [block]), from: [last]) { _ in exercise }.blocks[0].sets.map(\.weightKg)
        }
        #expect(weights(climb) == [25, 25])
        climb.countsRepsOnly = true
        #expect(weights(climb) == [0, 0])
        let filled = StrengthMath.filled(block, from: [last]) { _ in climb }
        #expect(filled.sets.map(\.reps) == [6, 8] && last.blocks[0].fitted(to: climb).sets[0].weightKg == 25 && block.fitted(to: nil) == block)
    }

    /// Je Übung eine Minute, je Satz 40 Sekunden oder die geplante Dauer, dazu die Pausen ohne die letzte.
    @Test func dauer() {
        #expect(Routine(name: "Leer").estimatedMinutes == nil)
        let four = ExerciseBlock(exerciseID: "barbell-back-squat", sets: (0..<4).map { _ in StrengthSet(reps: 5) }, restSeconds: 120)
        // 60 + 4 × 40 + 3 × 120 = 580 Sekunden
        #expect(Routine(name: "A", blocks: [four]).estimatedMinutes == 10)
        var long = four
        long.sets[0].restSeconds = 600
        #expect(Routine(name: "A", blocks: [long]).estimatedMinutes == 20)
        // Im Supersatz zählt die Pause nur einmal je Runde: 120 + 8 × 40 + 3 × 120 = 800 statt 1280 Sekunden.
        var first = four, second = four
        first.id = UUID(); second.id = UUID(); first.supersetGroup = 1; second.supersetGroup = 1
        first.sets = first.sets.map(\.fresh); second.sets = second.sets.map(\.fresh)
        #expect(Routine(name: "A", blocks: [first, second]).estimatedMinutes == 15)
        #expect(Routine(name: "A", blocks: [ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 30)])]).estimatedMinutes == 5)
    }
}

/// Mehrere Muskeln und Geräte zugleich.
@Suite struct UebungsfilterTests {
    @Test func muskelnAntippen() {
        var roles = MuscleRoles()
        roles.tap(.chest); roles.tap(.triceps); roles.tap(.shoulders)
        #expect(roles.primary == [.chest])
        #expect(roles.secondary == [.triceps, .shoulders])
        roles.tap(.triceps)
        #expect(roles.primary == [.chest, .triceps])
        #expect(roles.secondary == [.shoulders])
        roles.tap(.triceps)
        #expect(roles.primary == [.chest])
        #expect(!roles.secondary.contains(.triceps))
        #expect(MuscleRoles(primary: [.chest], secondary: [.chest, .abs]).secondary == [.abs])
        #expect(roles.unused.count == Muscle.allCases.count - 2)
    }

    @Test func jederMuskelHatEineGruppe() {
        #expect(Muscle.allCases.allSatisfy { $0.choice != nil })
        #expect(Exercise.groupNames([.upperBack, .lats, .biceps]) == "Rücken, Bizeps")
    }

    private let search = ExerciseSearch()

    /// Was auf dem Bildschirm steht, findet auch die Suche.
    @Test func angezeigteNamenFinden() {
        for item in Equipment.choices {
            let shown = Set(ExerciseLibrary.all.filter { $0.equipment == item }.map(\.id)), found = Set(search.matches(item.choiceName).map(\.id))
            #expect(shown.isSubset(of: found), "\(item.choiceName)")
        }
        for muscle in Muscle.allCases {
            let shown = Set(ExerciseLibrary.all.filter { $0.primary.contains(muscle) }.map(\.id)), found = search.matches(muscle.shortName)
            #expect(shown.isSubset(of: Set(found.map(\.id))), "\(muscle.shortName)")
        }
        #expect(search.matches("beine vorne").first?.primary.contains(.quads) == true && search.matches("beine hinten").first?.primary.contains(.hamstrings) == true)
    }

    @Test func jederMuskelGehoertZuEinerGruppe() {
        #expect(MuscleChoice.allCases.flatMap(\.muscles).count == Muscle.allCases.count)
        #expect(Set(MuscleChoice.allCases.flatMap(\.muscles)) == Set(Muscle.allCases) && Set(Equipment.choices) == Set(Equipment.allCases))
    }

    @Test func mehrereZugleich() {
        let chest = search.matches(muscle: .chest), triceps = search.matches(muscle: .triceps)
        let both = search.matches(filter: ExerciseFilter(muscles: [.chest, .triceps]))
        #expect(Set(both) == Set(chest).union(triceps) && both.count < chest.count + triceps.count)
        let free = search.matches(filter: ExerciseFilter(muscles: [.chest], equipment: [.barbell, .dumbbell]))
        #expect(!free.isEmpty && Set(free) == Set(chest.filter { [.barbell, .dumbbell].contains($0.equipment) }))
        #expect(search.matches(filter: ExerciseFilter()).count == ExerciseLibrary.all.count)
        #expect(search.matches("bankdrücken", filter: ExerciseFilter(equipment: [.barbell])).first?.id == "barbell-bench-press")
        #expect(search.matches("bankdrücken", filter: ExerciseFilter(equipment: [.kettlebell])).allSatisfy { $0.equipment == .kettlebell })
    }

    @Test func waehlenUndNennen() {
        var filter = ExerciseFilter()
        #expect(filter.isEmpty && filter.muscleTitle == nil && filter.equipmentTitle == nil)
        filter.toggle(.back); filter.toggle(.bodyweight)
        #expect(filter.contains(.back) && filter.muscles == [.upperBack, .lats, .lowerBack] && filter.muscleTitle == "Rücken" && filter.equipmentTitle == "Ohne Gerät")
        filter.toggle(.chest); filter.toggle(.cable)
        #expect(filter.muscleTitle == "2 Muskeln" && filter.equipmentTitle == "2 Geräte")
        filter.toggle(.back); filter.toggle(.chest); filter.toggle(.bodyweight); filter.toggle(.cable)
        #expect(filter.isEmpty)
    }
}

/// Fortschritt, Verlauf und Bestwerte einer Übung.
@Suite struct UebungsverlaufTests {
    private let squat = "barbell-back-squat"
    private func history(_ sessions: [StrengthSession], _ id: String? = nil) -> ExerciseHistory { ExerciseHistory(id ?? squat, in: sessions) }
    private func training(_ back: Int, _ sets: [StrengthSet], exercise: String? = nil) -> StrengthSession {
        StrengthSession(title: "Beine", start: at(lastDay.adding(-back), 17), end: at(lastDay.adding(-back), 18),
                        blocks: [ExerciseBlock(exerciseID: exercise ?? squat, sets: sets.map { var set = $0; set.done = true; return set })])
    }
    private func sets(_ weight: Double, _ reps: Int...) -> [StrengthSet] { reps.map { StrengthSet(weightKg: weight, reps: $0) } }

    /// Der Pokal steht an demselben Satz wie „Neuer Rekord“ im Training, nie im ersten Training und höchstens einmal je Training.
    @Test func bestwerte() {
        let all = [training(35, sets(52.5, 8, 8)), training(28, sets(55, 8, 8, 7)), training(21, sets(55, 8, 8)), training(14, sets(55, 9) + sets(50, 12)), training(7, sets(50, 20)), training(0, sets(57.5, 5, 8, 6))]
        let entries = history(all.reversed()).entries
        #expect(entries.map(\.id) == all.reversed().map(\.id) && entries[0].title == "Beine")
        func record(_ entry: ExerciseHistory.Entry) -> Int? { entry.sets.firstIndex { $0.id == entry.recordID } }
        // 50 kg × 20 liegt über dem Bereich der Schätzung, ist aber das größte Volumen eines Satzes. Auch dafür steht im Training „Neuer Rekord“.
        #expect(entries.map(record) == [1, 0, 0, nil, 0, nil])
        #expect(entries[4].volumeKg == 55 * 23)
    }

    /// Aufwärmen, Abkühlen und offene Sätze zählen nicht, ein Training nur damit erscheint nicht.
    @Test func nurArbeitssaetze() {
        var open = training(3, sets(100, 5))
        open.blocks[0].sets.append(StrengthSet(weightKg: 200, reps: 5))
        open.blocks[0].sets.append(StrengthSet(kind: .warmup, weightKg: 150, reps: 5, done: true))
        open.blocks[0].sets.append(StrengthSet(kind: .cooldown, weightKg: 150, reps: 5, done: true))
        let only = training(1, [StrengthSet(kind: .warmup, weightKg: 40, reps: 10)]), other = training(1, sets(90, 5), exercise: "deadlift")
        let found = history([open, only, other])
        #expect(found.entries.count == 1 && found.entries[0].sets.map(\.weightKg) == [100] && found.bestSet?.set.weightKg == 100)
        #expect(history([]).entries.isEmpty && history([]).measures.isEmpty && history([]).bestSet == nil && history([]).oneRepMax == nil)
    }

    @Test func kennzahlen() throws {
        let found = history([training(7, sets(50, 8, 8)), training(0, sets(60, 8, 7) + sets(40, 15))])
        #expect(found.measures == [.weight, .bestSet, .volume, .oneRepMax])
        func values(_ measure: ExerciseHistory.Measure) -> [Double] { found.curve(measure, .eightWeeks, now: now).map(\.value) }
        #expect(values(.weight) == [50, 60] && values(.bestSet) == [400, 480] && values(.volume) == [800, 1500])
        let top = try #require(found.oneRepMax)
        #expect(abs(top.kg - 76) < 0.001 && top.set.weightKg == 60 && top.set.reps == 8 && abs(values(.oneRepMax)[1] - 76) < 0.001)
        let best = try #require(found.bestSet)
        #expect(best.set.reps == 8 && best.date == at(lastDay, 17))
    }

    /// Ohne Gewicht zählen Wiederholungen, bei Halteübungen die Sekunden. Was es nicht gibt, steht nicht zur Wahl.
    @Test func ohneGewichtUndNachZeit() {
        let pull = history([training(7, sets(0, 6)), training(0, sets(0, 8, 7))])
        #expect(pull.measures == [.reps] && pull.curve(.reps, .all, now: now).map(\.value) == [6, 8] && pull.oneRepMax == nil && pull.bestSet?.set.reps == 8)
        let mixed = history([training(7, sets(0, 6)), training(0, sets(10, 5))])
        #expect(mixed.measures.contains(.reps) && mixed.measures.contains(.weight))
        let hold = history([training(7, [StrengthSet(seconds: 30)]), training(0, [StrengthSet(seconds: 45), StrengthSet(seconds: 40)])])
        #expect(hold.isTimed && hold.measures == [.seconds] && hold.curve(.seconds, .all, now: now).map(\.value) == [30, 45])
        #expect(hold.entries[0].recordID == hold.entries[0].sets[0].id && hold.entries[0].volumeKg == 0)
        // Auf Dauer umgestellt: 30 Sekunden sind kein Bestwert gegenüber 8 Wiederholungen und umgekehrt.
        let switched = history([training(7, sets(20, 8)), training(0, [StrengthSet(weightKg: 20, seconds: 30)])])
        #expect(switched.entries.allSatisfy { $0.recordID == nil } && switched.isTimed && switched.curve(.seconds, .all, now: now).count == 1)
    }

    @Test func zeitraum() {
        let recent = [training(0, sets(60, 5)), training(20, sets(55, 5)), training(100, sets(40, 5))]
        let found = history(recent)
        #expect(found.curve(.weight, .fourWeeks, now: now).count == 2 && found.curve(.weight, .halfYear, now: now).count == 3)
        #expect(found.usualPeriod(now: now) == .eightWeeks)
        #expect(history([training(0, sets(60, 5))]).usualPeriod(now: now) == .eightWeeks)
        #expect(history([training(100, sets(60, 5)), training(120, sets(60, 5))]).usualPeriod(now: now) == .halfYear)
        #expect(history([training(500, sets(60, 5))]).usualPeriod(now: now) == .all && history([]).usualPeriod(now: now) == .all)
    }

    /// Früher mit Gewicht, zuletzt ohne: Die Seite beginnt mit einer Kurve und behauptet nicht, es gäbe kein Training.
    @Test func beginntMitWerten() {
        let found = history([training(200, sets(10, 5)), training(190, sets(12, 5)), training(9, sets(0, 8)), training(2, sets(0, 9))])
        let period = found.usualPeriod(now: now), measure = found.usualMeasure(in: period, now: now)
        #expect(period == .eightWeeks && measure == .reps && found.curve(measure, period, now: now).map(\.value) == [8, 9])
        // Wer selbst „Gewicht“ wählt, sieht den Zeitraum, in dem es eins gab.
        #expect(found.usualPeriod(for: .weight, now: now) == .year && found.usualMeasure(in: .year, now: now) == .weight)
        #expect(found.curve(.weight, .fourWeeks, now: now).isEmpty && found.isTrained(in: .fourWeeks, now: now))
        let old = history([training(100, sets(60, 5))])
        #expect(!old.isTrained(in: .fourWeeks, now: now) && old.isTrained(in: .all, now: now) && !history([]).isTrained(in: .all, now: now))
        #expect(history([]).usualMeasure(in: .all, now: now) == .reps)
    }

    @Test func entwicklung() {
        let start = at(lastDay.adding(-40), 17)
        func summary(_ values: Double...) -> ExerciseHistory.Summary? {
            ExerciseHistory.summary(values.enumerated().map { Sample(start.addingTimeInterval(Double($0.offset) * 86_400), $0.element) })
        }
        #expect(summary(50, 60) == .init(highest: 60, change: .up(10, since: start)))
        #expect(summary(50, 60, 55) == .init(highest: 60, change: .up(10, since: start)))
        #expect(summary(60, 60) == .init(highest: 60, change: .same(since: start)))
        #expect(summary(60, 50) == .init(highest: 60, change: .down(10)))
        #expect(summary(60) == .init(highest: 60, change: nil) && summary() == nil)
    }

    @Test func ungefaehresDatum() {
        func text(_ month: Int, _ day: Int, _ year: Int = 2026) -> String { ExerciseHistory.roughDate(at(DayKey(year: year, month: month, day: day), 12), now: now, calendar: berlin) }
        #expect(text(11, 4) == "Anfang November" && text(3, 11) == "Mitte März" && text(5, 21) == "Ende Mai" && text(12, 31, 2025) == "Ende Dezember 2025")
    }

    /// Umschalten an der Tastatur: Ein Fehltipp kostet nichts, erledigte Sätze bleiben.
    @Test func wiederholungenOderDauer() {
        var list = sets(60, 12, 10) + [StrengthSet(weightKg: 60, reps: 9, done: true)], memory = SetAmounts()
        memory.change(&list, toSeconds: true)
        #expect(list.map(\.seconds) == [30, 30, nil] && list.map(\.reps) == [0, 0, 9] && list.map(\.weightKg) == [60, 60, 60])
        list[0].seconds = 50
        memory.change(&list, toSeconds: false)
        #expect(list.map(\.reps) == [12, 10, 9] && list.allSatisfy { !$0.isTimed })
        memory.change(&list, toSeconds: true)
        #expect(list[0].seconds == 50)
        var hold = [StrengthSet(seconds: 40)], fresh = SetAmounts()
        fresh.change(&hold, toSeconds: false)
        #expect(hold[0].reps == 8 && !hold[0].isTimed)
    }

    /// Wer eine Routine auf Dauer umstellt, beginnt damit, auch wenn zuletzt Wiederholungen zählten. Hat danach ein Training anders gezählt, gilt wieder das.
    @Test func umgestellteRoutineGilt() {
        let before = training(7, sets(60, 8)), after = training(1, sets(65, 6))
        var hold = ExerciseBlock(exerciseID: squat, sets: [StrengthSet(weightKg: 20, seconds: 40)])
        func filled(_ sessions: [StrengthSession]) -> [Int] { let set = StrengthMath.filled(hold, from: sessions).sets[0]; return [set.reps, set.seconds ?? -1, Int(set.weightKg)] }
        #expect(filled([before]) == [8, -1, 60])
        hold.countingSetAt = before.start.addingTimeInterval(86_400)
        #expect(filled([before]) == [0, 40, 60])
        #expect(filled([before, after]) == [6, -1, 65])
    }

    @Test func schritte() {
        #expect(Exercise.steps(of: "Leg dich hin. Senk die Stange bis zur Brust!") == ["Leg dich hin.", "Senk die Stange bis zur Brust!"])
        #expect(Exercise.steps(of: "Nimm etwas Schweres, z. B. eine Hantel. Halte ca. 30 Sek. Dann lös.").count == 2)
        #expect(Exercise.steps(of: "Ohne Punkt am Ende") == ["Ohne Punkt am Ende"] && Exercise.steps(of: " ").isEmpty)
        // Kein Wort geht verloren und kein Schritt ist nur ein Bruchstück.
        let bad = ExerciseLibrary.all.filter { $0.steps.joined(separator: " ") != $0.hint || $0.steps.contains { $0.count < 8 || $0.first?.isLowercase == true } }
        #expect(bad.map(\.id) == [])
    }
}
