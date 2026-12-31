import Foundation
import Testing
@testable import LichtstandKit

/// Startseite von Fitness, Verlauf, Kalender, Nachtragen und Bearbeiten.
@Suite struct FitnessseiteTests {
    private func ago(_ days: Int) -> DayKey { DayKey(number: lastDay.number - days) }
    private let library: (String) -> Exercise? = { id in ExerciseLibrary.all.first { $0.id == id } }

    // MARK: „Fitness bearbeiten“

    @Test func bereicheStehenGenauEinmal() {
        var home = FitnessHome()
        #expect(home.shown == FitnessSection.allCases)
        home.show(.load, false); home.move(.muscles, to: 0)
        #expect(home.shown == [.muscles, .plans, .routines, .endurance, .strength])
        // Ein Ziel, das es nicht gibt, ändert nichts.
        let before = home
        home.move(.plans, to: 99)
        #expect(home == before)
        // Doppelte fallen weg, fehlende kommen ans Ende.
        let partial = FitnessHome([.init(.strength), .init(.strength, isShown: false), .init(.plans, isShown: false)])
        #expect(partial.items.count == FitnessSection.allCases.count && partial.shown.first == .strength && !partial.shown.contains(.plans))
    }

    /// Ältere Dateien kennen das Feld nicht, neuere vielleicht mehr Bereiche. Beides darf keine Einstellung kosten.
    @Test func bereicheBleibenLesbar() throws {
        var settings = AppSettings()
        settings.fitness.move(.strength, to: 0); settings.fitness.show(.plans, false)
        let same = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(same.fitness == settings.fitness)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"historyDays":90}"#.utf8))
        #expect(old.fitness == FitnessHome() && old.historyDays == 90)
        let new = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"historyDays":90,"fitness":{"items":[{"section":"neu","isShown":true},{"section":"load","isShown":false}]}}"#.utf8))
        #expect(new.historyDays == 90 && new.fitness.items.first == .init(.load, isShown: false) && new.fitness.items.count == FitnessSection.allCases.count)
        let broken = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"historyDays":90,"fitness":7}"#.utf8))
        #expect(broken.fitness == FitnessHome() && broken.historyDays == 90)
    }

    // MARK: Verlauf

    @Test func verlaufNachWochen() {
        // 17.6.2026 ist ein Mittwoch.
        let list = [workout(.strength, ago(0), from: 17, minutes: 52), workout(.running, ago(2), from: 9, minutes: 36), workout(.cycling, ago(5), from: 9, minutes: 60)]
        let weeks = TrainingWeek.make(list, minutes: { $0.minutes }, calendar: berlin)
        #expect(weeks.map(\.start) == [ago(2), ago(9)])
        #expect(weeks[0].workouts.map(\.kind) == [.strength, .running] && weeks[0].minutes == 88)
        #expect(weeks[0].title(today: lastDay) == "Diese Woche" && weeks[1].title(today: lastDay) == "8. bis 14. Juni")
        let strength = TrainingWeek.make(list, filter: .strength, minutes: { $0.minutes }, calendar: berlin)
        #expect(strength.count == 1 && strength[0].workouts.count == 1)
        #expect(TrainingWeek.make(list, filter: .endurance, minutes: { $0.minutes }, calendar: berlin).count == 2)
        #expect(TrainingWeek.make([], minutes: { $0.minutes }, calendar: berlin).isEmpty)
    }

    @Test func wochentitelUeberMonatUndJahr() {
        func title(_ day: DayKey) -> String { TrainingWeek.make([workout(.running, day, from: 9, minutes: 30)], minutes: { $0.minutes }, calendar: berlin)[0].title(today: lastDay) }
        #expect(title(DayKey(year: 2026, month: 6, day: 2)) == "1. bis 7. Juni")
        #expect(title(DayKey(year: 2026, month: 5, day: 1)) == "27. April bis 3. Mai")
        #expect(title(DayKey(year: 2025, month: 12, day: 24)) == "22. bis 28. Dezember 2025")
    }

    // MARK: Kalender

    @Test func monatHatImmerSechsWochen() {
        let month = TrainingMonth(DayKey(year: 2026, month: 12, day: 30))
        #expect(month.title == "Dezember 2026" && month.days.count == 42)
        #expect(month.days.first == DayKey(year: 2026, month: 11, day: 30) && month.days.last == DayKey(year: 2027, month: 1, day: 10))
        #expect(month.adding(1).title == "Januar 2027" && month.adding(-12).title == "Dezember 2025" && month.adding(1).adding(-1) == month)
        #expect(!month.contains(DayKey(year: 2027, month: 1, day: 1)) && month.contains(DayKey(year: 2026, month: 12, day: 1)))
    }

    @Test func zeichenImKalender() {
        let unit = PlannedWorkout(weekday: 3, title: "A", kind: .strength)
        var skipped = unit; skipped.isSkipped = true
        func mark(_ day: DayKey, _ units: [PlannedWorkout] = [], done: Set<UUID> = [], _ workouts: [Workout] = [], inPlan: Bool = true, filter: TrainingFilter = .all) -> TrainingMonth.Mark {
            TrainingMonth.mark(day, today: lastDay, units: units, completed: done, workouts: workouts, isInPlan: inPlan, filter: filter)
        }
        let run = workout(.running, from: 9, minutes: 30)
        #expect(mark(ago(0), [unit]) == .planned(.strength) && mark(ago(-1), [unit]) == .planned(.strength))
        #expect(mark(ago(1), [unit]) == .skipped(.strength) && mark(ago(-1), [skipped]) == .skipped(.strength))
        #expect(mark(ago(1), [unit], done: [unit.id]) == .done(.strength) && mark(ago(0), [unit], [run]) == .done(.running))
        #expect(mark(ago(-1)) == .plannedRest && mark(ago(-1), inPlan: false) == .empty && mark(ago(1)) == .empty)
        // Ausgeblendetes ist kein Ruhetag.
        #expect(mark(ago(-1), [unit], filter: .endurance) == .empty && mark(ago(0), [unit], [run], filter: .strength) == .planned(.strength))
    }

    @Test func kalenderNachMesswert() {
        #expect(TrainingMonth.shares([ago(1): 40, ago(2): 80, ago(3): 0]) == [ago(1): 0.5, ago(2): 1])
        #expect(TrainingMonth.shares([:]).isEmpty && TrainingMonth.shares([ago(1): 0]).isEmpty)
        // Ein Training allein behält seine Belastung, zwei zusammen liegen unter der Summe.
        #expect(abs(StrengthMath.combined(loads: [48]) - 48) < 0.001 && StrengthMath.combined(loads: []) == 0)
        let both = StrengthMath.combined(loads: [48, 30])
        #expect(both > 48 && both < 78)
    }

    // MARK: Kurven und Muskeln

    @Test func kurveEndetBeiDerSumme() throws {
        let analysis = try #require(run(history(40), strength: [session(ago(20), sets: 4), session(ago(3), sets: 6), session(ago(35), sets: 9)]).analysis)
        for metric in [StrengthPeriod.Metric.sets, .weight] {
            let curve = analysis.strengthGrowth(metric, .month, calendar: berlin), total = analysis.strengthSummary(metric, .month, calendar: berlin).total
            #expect(curve.count == 30 && curve.last == total && curve == curve.sorted())
        }
        let none = try #require(run(history(40)).analysis)
        #expect(none.strengthGrowth(.sets, .month, calendar: berlin).isEmpty)
    }

    @Test func muskelnEinesTrainings() {
        var s = session(sets: 4)
        s.blocks.append(ExerciseBlock(exerciseID: "barbell-bench-press", sets: [StrengthSet(weightKg: 60, reps: 8, done: true), StrengthSet(kind: .warmup, weightKg: 20, reps: 8, done: true), StrengthSet(weightKg: 60, reps: 8)]))
        let sets = MuscleStatus.sets(of: s, library: library)
        #expect(sets.map(\.group) == [.thighs, .chest] && sets.map(\.count) == [4, 1] && sets.map(\.share) == [1, 0.25])
    }

    // MARK: Nachtragen und bearbeiten

    @Test func nachgetragenMitDenSaetzenDerRoutine() {
        let block = ExerciseBlock(exerciseID: "barbell-bench-press", sets: [StrengthSet(weightKg: 60, reps: 8), StrengthSet(weightKg: 60, reps: 0)])
        let hold = ExerciseBlock(exerciseID: "plank", sets: [StrengthSet(seconds: 40)]), empty = ExerciseBlock(exerciseID: "barbell-row", sets: [StrengthSet()])
        let s = StrengthSession(backfilling: [block, hold, empty], routineID: nil, title: "A", start: at(ago(1), 18), minutes: 50, effort: 5)
        #expect(s.end == at(ago(1), 18).addingTimeInterval(3000) && s.live == nil && s.blocks.count == 2)
        #expect(s.workingSets == 2 && s.volumeKg == 480 && s.secondsInSets == nil)
    }

    @Test func bearbeitenZaehltNeueSaetze() {
        var s = session(sets: 3)
        s.blocks[0].sets.append(StrengthSet(weightKg: 100, reps: 5))
        var draft = s.editable
        // Der nie erledigte Satz steht nicht da.
        #expect(draft.blocks[0].sets.count == 3)
        draft.blocks[0].sets.append(StrengthSet(weightKg: 105, reps: 3)); draft.blocks[0].sets.append(StrengthSet(weightKg: 105, reps: 0))
        draft.finishEditing()
        #expect(draft.workingSets == 4 && draft.volumeKg == 1815)
        draft.blocks[0].sets = []
        draft.finishEditing()
        #expect(draft.blocks.isEmpty)
    }

    /// Ein verschobenes Training behält Satzzeiten und Unterbrechungen im selben Abstand zum Beginn.
    @Test func verschobenBehaeltSeineZeiten() {
        let start = at(ago(0), 17)
        func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
        var s = StrengthSession(title: "A", start: start, blocks: [ExerciseBlock(exerciseID: "barbell-bench-press", sets: [StrengthSet(weightKg: 60, reps: 8)])])
        s.startSet(s.blocks[0].sets[0].id, at: after(1)); s.finishSet(isTimed: false, at: after(3))
        s.pauseTraining(at: after(10)); s.resumeTraining(at: after(20)); s.close(at: after(60))
        let seconds = s.secondsInSets, day = -86_400.0
        s.retime(start: start.addingTimeInterval(day), end: after(60).addingTimeInterval(day))
        #expect(s.secondsInSets == seconds && s.end.map { s.activeSeconds(from: s.start, to: $0) } == 3000)
        // Früher zu Ende: Nichts liegt danach.
        s.retime(start: s.start, end: s.start.addingTimeInterval(900))
        #expect(s.end.map { s.activeSeconds(from: s.start, to: $0) } == 600)
    }

    @Test func hakenZiehtMitDemTraining() {
        let unit = PlannedWorkout(weekday: 3, title: "A", kind: .strength)
        var plans = [TrainingPlan(name: "P", start: lastDay.monday, weeks: [[unit]], status: .active)]
        var s = session()
        s.planTick = plans.tick(unit.id, in: plans[0].id, on: lastDay)
        s.start = at(ago(1), 17)
        plans.follow(s, calendar: berlin)
        #expect(plans[0].weeks[0][0].isDone && plans[0].weeks[0][0].doneOn == ago(1))
        // Den Haken gibt es nicht mehr: Ein späteres Bearbeiten setzt keinen neuen.
        plans[0].weeks[0][0].setDone(false)
        plans.follow(s, calendar: berlin)
        #expect(!plans[0].weeks[0][0].isDone)
    }

    /// Von Hand entfernt und danach von Hand neu gesetzt: Der neue Haken gehört niemandem und übersteht das Löschen des Trainings.
    @Test func vonHandEntfernterHakenGehoertKeinemTraining() {
        let unit = PlannedWorkout(weekday: 3, title: "A", kind: .strength)
        var plans = [TrainingPlan(name: "P", start: lastDay.monday, weeks: [[unit]], status: .active)]
        var first = session(), other = session(ago(7))
        first.planTick = plans.tick(unit.id, in: plans[0].id, on: lastDay)
        let foreign = PlanTick(planID: UUID(), unitID: unit.id)
        other.planTick = foreign
        var sessions = [first, other]
        plans[0].weeks[0][0].setDone(false)
        sessions.forget(PlanTick(planID: plans[0].id, unitID: unit.id))
        #expect(sessions[0].planTick == nil && sessions[1].planTick == foreign)
        plans[0].weeks[0][0].setDone(true)
        plans.untick(sessions[0], among: sessions)
        #expect(plans[0].weeks[0][0].isDone)
    }

    /// Geändertes ersetzt in Apple Health den alten Eintrag, auch wenn das erste Sichern noch läuft.
    @Test @MainActor func aendernErsetztDenEintrag() async throws {
        let store = StoreLog(), book = StrengthBook(store: store), s = session()
        let first = book.save(s, bodyWeightKg: nil), second = book.replace(s, bodyWeightKg: nil)
        try await first.value; try await second.value
        let log = await store.log
        #expect(log == ["gesichert", "gelöscht", "gesichert"])
        // Stand dort nichts, gibt es nichts zu löschen.
        let other = session()
        try await book.replace(other, bodyWeightKg: nil).value
        let after = await store.log
        #expect(after.count == 4)
    }

    // MARK: Zeiten von Hand

    @Test func zeitAnEinemAnderenTag() {
        let span = TrainingSpan(start: at(lastDay, 23.5), end: at(lastDay.adding(1, calendar: berlin), 0.75)), earlier = lastDay.adding(-10, calendar: berlin)
        #expect(span.moved(to: earlier, calendar: berlin) == TrainingSpan(start: at(earlier, 23.5), end: at(earlier.adding(1, calendar: berlin), 0.75)))
        #expect(span.moved(to: lastDay, calendar: berlin) == span)
    }

    /// Der Regler für das Ende kennt nur die Uhrzeit. Liegt sie vor dem Beginn, ging das Training über Mitternacht.
    @Test func endeNachMitternacht() {
        let next = lastDay.adding(1, calendar: berlin), start = at(lastDay, 23.5)
        #expect(TrainingSpan(start: start, end: at(lastDay, 0.75)).sorted(calendar: berlin).end == at(next, 0.75))
        #expect(TrainingSpan(start: at(lastDay, 18), end: at(next, 19)).sorted(calendar: berlin).end == at(lastDay, 19))
        #expect(TrainingSpan(start: start, end: start).sorted(calendar: berlin).end == at(next, 23.5))
    }

    @Test func unmoeglicheZeiten() {
        let start = at(lastDay, 8)
        #expect(TrainingSpan(start: start, end: at(lastDay, 20)).problem(now: at(lastDay, 21)) == nil)
        #expect(TrainingSpan(start: start, end: at(lastDay, 20.1)).problem(now: at(lastDay, 21)) == .tooLong)
        #expect(TrainingSpan(start: start, end: at(lastDay, 9.1)).problem(now: at(lastDay, 9)) == .future)
        // Gerade eben zu Ende: Die Sekunden dazwischen sind kein Fehler.
        #expect(TrainingSpan(start: start, end: at(lastDay, 9)).problem(now: at(lastDay, 9).addingTimeInterval(-30)) == nil)
    }

    // MARK: Hinweis danach

    @Test func hinweisNachDemTraining() throws {
        var s = session(sets: 5)
        s.title = "Oberkörper A"
        let unit = PlannedWorkout(weekday: 3, title: "Oberkörper A", kind: .strength), next = PlannedWorkout(weekday: 5, title: "Beine", kind: .strength)
        func hint(_ result: TrainingHint.Result?, _ days: Int) throws -> Briefing {
            try #require(TrainingHint.make(on: lastDay, report: nil, units: [unit], completed: [unit.id], results: [result].compactMap { $0 }, next: (next, lastDay.adding(days, calendar: berlin)), now: at(lastDay, 19), calendar: berlin))
        }
        let first = try hint(.init(s, earlier: []), 2)
        #expect(first.title == "Oberkörper A ist geschafft" && first.text == "5 Sätze in 60 Minuten. Morgen ist Ruhetag.")
        let better = try hint(.init(s, earlier: [session(ago(7), weight: 90)]), 1), name = try #require(library("barbell-back-squat")).name
        #expect(better.text == "5 Sätze in 60 Minuten und ein neuer Rekord bei „\(name)“. Morgen steht „Beine“\u{A0}an.")
        // Wie lange es angehalten war, lässt sich daraus nicht ablesen.
        s.interruptions = [TrainingInterruption(start: s.start.addingTimeInterval(600), end: s.start.addingTimeInterval(1200))]
        #expect(try hint(.init(s, earlier: []), 2).text == "5 Sätze. Morgen ist Ruhetag.")
        // Ohne eingetragene Sätze bleibt es beim bisherigen Satz.
        s.blocks = []
        #expect(try hint(.init(s, earlier: []), 2).title == "Für heute geschafft")
    }

    @Test func eigeneUebungBleibtUngenannt() throws {
        let own = "eigene-1"
        let result = try #require(TrainingHint.Result(session(exercise: own), earlier: [session(ago(7), exercise: own, weight: 80)]))
        #expect(result.records == 1 && result.recordName == nil && result.text == "5 Sätze in 60 Minuten und ein neuer Rekord.")
    }
}

private actor StoreLog: StrengthStore {
    private(set) var log: [String] = []
    private var entries: Set<UUID> = []
    func saveStrengthSession(_ session: StrengthSession, bodyWeightKg: Double?) async throws { entries.insert(session.id); log.append("gesichert") }
    func hasStrengthSession(_ id: UUID) async throws -> Bool { entries.contains(id) }
    func deleteStrengthSession(_ id: UUID) async throws { entries.remove(id); log.append("gelöscht") }
}
