import Foundation
import Testing
@testable import LichtstandKit

/// Zustände, Zeiten und Verschieben eines Plans.
@Suite struct PlanstandTests {
    private let monday = lastDay.adding(1 - lastDay.weekday)
    private func unit(_ weekday: Int, _ kind: WorkoutKind = .strength, minutes: Int = 50, done: Bool = false) -> PlannedWorkout {
        PlannedWorkout(weekday: weekday, title: "Einheit", kind: kind, targetMinutes: minutes, isDone: done)
    }
    private func workout(_ day: DayKey, _ kind: WorkoutKind = .strength, hour: Double = 17, minutes: Double = 55, session: UUID? = nil) -> Workout {
        let start = day.start().addingTimeInterval(hour * 3600)
        return Workout(kind: kind, start: start, end: start.addingTimeInterval(minutes * 60), strengthSessionID: session)
    }
    /// Drei Wochen mit je zwei Einheiten, Montag und Donnerstag. Heute ist Mittwoch der zweiten Woche.
    private func newPlan(status: TrainingPlan.Status = .active) -> TrainingPlan {
        TrainingPlan(name: "Muskelaufbau", start: monday, weeks: [[unit(1), unit(4)], [unit(1), unit(4)], [unit(1), unit(4)]], status: status)
    }
    private var today: DayKey { monday.adding(9) }

    @Test func zustandJederEinheit() {
        var plan = newPlan()
        plan.weeks[1].append(unit(3)); plan.weeks[2][0].isSkipped = true
        let first = workout(monday), run = workout(monday.adding(5), .running, hour: 9)
        let progress = PlanProgress(plan, today: today) { $0 == monday ? [first] : $0 == monday.adding(5) ? [run] : [] }
        #expect(progress.weeks[0].units.map(\.state) == [.done, .skipped])
        #expect(progress.weeks[0].units[0].workout == first && progress.weeks[0].extra == [run])
        // Montag verpasst, heute dran, Donnerstag kommt noch.
        #expect(progress.weeks[1].units.map(\.state) == [.skipped, .today, .upcoming])
        #expect(progress.weeks[2].units.map(\.state) == [.skipped, .upcoming])
        #expect(progress.current == 1 && progress.done == 1 && !progress.isOver)
    }

    /// Wer Ausgelassenes doch trainiert, hat es geschafft.
    @Test func trainingGehtVorAuslassen() {
        var plan = newPlan()
        plan.weeks[0][0].isSkipped = true
        #expect(PlanProgress(plan, today: today) { $0 == monday ? [workout(monday)] : [] }.weeks[0].units[0].state == .done)
    }

    /// Verpasst ist nicht verloren: Ein vergangener Tag lässt sich nachträglich von Hand abhaken und wieder öffnen.
    @Test func vonHandAbhaken() {
        var plan = newPlan()
        plan.weeks[1].append(unit(3)); plan.weeks[0][0].isSkipped = true
        func units(_ plan: TrainingPlan) -> [PlanProgress.Unit] { PlanProgress(plan, today: today) { _ in [] }.units }
        // Ausgelassen, verpasst, verpasst, heute, und drei, die noch kommen.
        let open = units(plan).map { $0.canCheckOff(on: today) }
        #expect(open == [true, true, true, true, false, false, false])

        plan.weeks[0][0].setDone(true); plan.weeks[1][0].setDone(true); plan.weeks[1][2].isSkipped = true
        let done = units(plan)
        #expect(done.map(\.state) == [.done, .skipped, .done, .skipped, .upcoming, .upcoming, .upcoming])
        // Heute ausgelassen: Dort steht „Doch machen“.
        let after = done.map { $0.canCheckOff(on: today) }
        #expect(after == [false, true, false, false, false, false, false])

        plan.weeks[1][0].setDone(false)
        let reopened = units(plan)[2]
        #expect(reopened.state == .skipped && reopened.canCheckOff(on: today))
    }

    @Test func zeitErreichtUndGeplant() {
        var plan = newPlan()
        plan.weeks[0][1].isDone = true      // von Hand, ohne Training
        let week = PlanProgress(plan, today: today) { $0 == monday ? [workout(monday, minutes: 61)] : [] }.weeks[0]
        #expect(week.reachedMinutes == 111 && week.plannedMinutes == 100 && week.done == 2)
        #expect(PlanText.time(161) == "2h 41min" && PlanText.time(210) == "3h 30min" && PlanText.time(120) == "2h" && PlanText.time(0) == "0min" && PlanText.time(55) == "55min")
    }

    /// Dasselbe Ergebnis wie der Abgleich, den die übrige App benutzt.
    @Test func gleicheHakenWieDerAbgleich() {
        var plan = newPlan()
        plan.weeks[1][0].isDone = true
        let list: (DayKey) -> [Workout] = { [workout($0), workout($0, .running)] }
        let upToToday: (DayKey) -> [Workout] = { $0 > today ? [] : list($0) }
        #expect(PlanProgress(plan, today: today, workouts: list).completed == PlanMatching.completedUnits(in: plan, workouts: upToToday))
    }

    @Test func eineWocheSpaeterLaesstErledigtesStehen() throws {
        var plan = newPlan()
        plan.weeks[1][0].isDone = false
        let done = Set([plan.weeks[0][0].id, plan.weeks[1][0].id])      // beide nur durch ein Training belegt
        let week = try #require(plan.movableWeek(on: today, completed: done))
        #expect(week == 1)
        let moved = plan.moving(week: week, to: plan.weekStart(week).adding(7), completed: done)
        #expect(moved.start == plan.start && moved.weeks.count == 4 && moved.weeks[1].isEmpty)
        // Die Woche heißt weiter „Woche 2“, ihr erledigter Montag behält seinen Tag, der Donnerstag rückt mit.
        #expect(moved.weekNumber(2) == 2 && moved.weekNumber(1) == nil && moved.trainingWeeks == 3)
        #expect(moved.weeks[2][0].isDone && moved.day(of: moved.weeks[2][0], week: 2) == monday.adding(7))
        #expect(moved.day(of: moved.weeks[2][1], week: 2) == monday.adding(17))
        #expect(moved.lastDay == plan.lastDay.adding(7))
        // Sein Training gehört weiter zu ihm und ist in der Ruhewoche kein zusätzliches.
        let training = workout(monday.adding(7)), progress = PlanProgress(moved, today: today) { $0 == monday.adding(7) ? [training] : [] }
        #expect(progress.weeks[2].units[0].workout == training && progress.weeks[1].extra.isEmpty)
        // Zurück ist zurück.
        let back = moved.moving(week: 2, to: monday.adding(7), completed: moved.doneUnits)
        #expect(back.weeks.count == 3 && back.weeks[1][0].doneOn == nil && back.weeks[1][1].weekday == 4)
    }

    @Test func nichtBegonnenerPlanRuecktGanz() throws {
        let plan = newPlan(), before = monday.adding(-10)
        #expect(plan.movableWeek(on: before, completed: []) == 0)
        #expect(plan.moving(week: 0, to: monday.adding(14), completed: []).start == monday.adding(14))
        let earlier = plan.earliestStart(ofWeek: 0, on: before)
        #expect(earlier == before.monday && plan.moving(week: 0, to: earlier, completed: []).start == earlier)
        #expect(plan.moving(week: 0, to: earlier, completed: []).weeks == plan.weeks)
    }

    /// Früher geht es nur, solange davor Ruhewochen liegen.
    @Test func fruehesterMontag() {
        var plan = newPlan()
        #expect(plan.earliestStart(ofWeek: 2, on: today) == monday.adding(14))
        plan.weeks.insert([], at: 2); plan.weeks.insert([], at: 2)
        #expect(plan.earliestStart(ofWeek: 4, on: today) == monday.adding(14))
        #expect(plan.earliestStart(ofWeek: 4, on: monday.adding(22)) == monday.adding(21))
        #expect(plan.moving(week: 4, to: monday.adding(14), completed: []).weeks.count == 3)
    }

    @Test func verpassteWochenWerdenRuhewochen() {
        var data = EditableData(plans: [newPlan()])
        let done = Set([data.plans[0].weeks[0][0].id, data.plans[0].weeks[0][1].id, data.plans[0].weeks[1][0].id])
        var paused = data.plans[0]
        paused.status = .paused
        data.save(paused, completed: done, on: today)
        #expect(data.plans[0].pausedOn == today && data.plans[0].trainingResumeWeek == 1)
        // Drei Wochen später.
        let later = today.adding(21), resumed = data.plans[0].resumed(on: later)
        #expect(resumed.status == .active && resumed.pausedOn == nil && resumed.start == monday)
        #expect(resumed.weeks.count == 6 && resumed.weekIndex(for: later) == 4 && resumed.weekNumber(4) == 2)
        #expect(resumed.weeks[1...3].allSatisfy(\.isEmpty) && resumed.day(of: resumed.weeks[4][0], week: 4) == monday.adding(7))
        // In derselben Woche geht es einfach weiter.
        #expect(data.plans[0].resumed(on: today).weeks == data.plans[0].weeks)
    }

    /// Nach sehr langer Pause wächst der Plan nicht weiter, Erledigtes behält trotzdem seinen Tag.
    @Test func langePause() {
        var plan = newPlan(status: .paused)
        plan.weeks[0][0].isDone = true
        let later = monday.adding(7 * 60), resumed = plan.resumed(on: later)
        #expect(resumed.weeks.count == 3 && resumed.start == later && resumed.day(of: resumed.weeks[0][0], week: 0) == monday)
    }

    @Test func pausiertUndBeendetMerkenSichDenTag() {
        let running = newPlan()
        var other = newPlan(status: .active), data = EditableData(plans: [running])
        other.id = UUID()
        data.save(other, completed: [], on: today)      // Wechseln pausiert den laufenden.
        #expect(data.plans.first { $0.id == running.id }?.pausedOn == today && data.plans.first { $0.id == other.id }?.pausedOn == nil)
        var finished = other
        finished.status = .finished
        data.save(finished, since: other, completed: [], on: today.adding(3))
        #expect(data.plans.first { $0.id == other.id }?.finishedOn == today.adding(3))
        // Späteres Umbenennen ändert den Tag nicht.
        var renamed = data.plans.first { $0.id == running.id } ?? running
        renamed.name = "Neu"
        data.save(renamed, completed: [], on: today.adding(9))
        #expect(data.plans.first { $0.id == running.id }?.pausedOn == today)
    }

    @Test func pausierterPlanWartet() {
        var plan = newPlan(status: .paused)
        plan.weeks[0][0].isDone = true; plan.pausedOn = monday.adding(3)
        let progress = PlanProgress(plan, today: today.adding(30)) { _ in [workout(monday)] }
        #expect(progress.current == 0 && progress.weeks[0].units.map(\.state) == [.done, .waiting] && progress.weeks[2].units[0].state == .waiting)
        #expect(progress.weeks[1].extra.isEmpty, "Nach dem Pausieren gehört kein Training mehr dazu")
    }

    @Test func geschafft() {
        var plan = newPlan()
        let days = [0, 3, 7, 10, 14].map { monday.adding($0) }, ids = days.map { _ in UUID() }
        let weights = [57.5, 60, 60, 65, 67.5]
        let sessions: [StrengthSession] = zip(days, zip(ids, weights)).map { day, item in
            StrengthSession(id: item.0, title: "Einheit", start: day.start().addingTimeInterval(17 * 3600), end: day.start().addingTimeInterval(18 * 3600),
                            blocks: [ExerciseBlock(exerciseID: "bench", sets: [StrengthSet(kind: .warmup, weightKg: 90, reps: 5, done: true), StrengthSet(weightKg: item.1, reps: 8, done: true)]),
                                     ExerciseBlock(exerciseID: "row", sets: [StrengthSet(weightKg: 50, reps: 8, done: true)])])
        }
        let trained: (DayKey) -> [Workout] = { day in days.firstIndex(of: day).map { [workout(day, minutes: 60, session: ids[$0])] } ?? [] }
        let end = plan.lastDay.adding(1), progress = PlanProgress(plan, today: end, workouts: trained)
        #expect(progress.isOver && progress.current == nil)
        let summary = PlanSummary(plan, progress, today: end) { workout in sessions.first { $0.id == workout.strengthSessionID } }
        #expect(summary.weeks == 3 && summary.done == 5 && summary.total == 6 && summary.minutes == 300 && summary.reachedEnd && summary.sessions.count == 5)
        // Der Aufwärmsatz und die gleich gebliebene Übung zählen nicht.
        #expect(summary.gains == [PlanSummary.Gain(exerciseID: "bench", from: 57.5, to: 67.5)])
        #expect(PlanText.finished(weeks: summary.weeks) == "Drei Wochen geschafft" && PlanText.finished(weeks: 1) == "Eine Woche geschafft" && PlanText.finished(weeks: 16) == "16 Wochen geschafft")

        // Nach der ersten Woche abgebrochen: Nur die zählt.
        plan.status = .finished; plan.finishedOn = monday.adding(4)
        for u in [0, 1] { plan.weeks[0][u].isDone = true }
        let early = PlanSummary(plan, PlanProgress(plan, today: end, workouts: trained), today: end) { _ in nil }
        #expect(early.weeks == 1 && early.done == 2 && !early.reachedEnd && early.last == monday.adding(4))
    }

    @Test func allesErledigtIstVorDemLetztenTagZuEnde() {
        var plan = newPlan()
        for w in plan.weeks.indices { for u in plan.weeks[w].indices { plan.weeks[w][u].isDone = true } }
        #expect(PlanProgress(plan, today: monday.adding(17)) { _ in [] }.isOver)
        plan.weeks[2][1].isDone = false
        #expect(!PlanProgress(plan, today: monday.adding(17)) { _ in [] }.isOver)
    }

    /// Früh fertig, weil alles erledigt oder bewusst ausgelassen ist, heißt geschafft. Verpasstes zählt nicht dazu.
    @Test func fruehFertigIstGeschafft() {
        var plan = newPlan()
        for w in plan.weeks.indices { for u in plan.weeks[w].indices { plan.weeks[w][u].isDone = true } }
        plan.weeks[2][1].isDone = false; plan.weeks[2][1].isSkipped = true
        plan.status = .finished; plan.finishedOn = monday.adding(12)
        func reachedEnd(_ plan: TrainingPlan) -> Bool { PlanSummary(plan, PlanProgress(plan, today: today.adding(30)) { _ in [] }, today: today.adding(30)) { _ in nil }.reachedEnd }
        #expect(reachedEnd(plan))
        plan.weeks[2][1].isSkipped = nil
        #expect(!reachedEnd(plan))
    }

    /// Eine Datei aus einer Fassung ohne die neuen Felder.
    @Test func alteDateiBleibtLesbar() throws {
        let old = """
        {"id":"7C2F6B34-5E0A-4D43-9E8B-0B8D6A1C2E11","name":"Alt","goal":"","start":{"year":2026,"month":9,"day":7},"status":"paused",
         "weeks":[[{"id":"0C0F2B34-5E0A-4D43-9E8B-0B8D6A1C2E12","weekday":1,"title":"Kraft","kind":"strength","targetMinutes":60,"isDone":true}],[]]}
        """
        let plan = try JSONDecoder().decode(TrainingPlan.self, from: Data(old.utf8))
        #expect(plan.name == "Alt" && plan.status == .paused && plan.pausedOn == nil && plan.finishedOn == nil)
        #expect(plan.weeks[0][0].isDone && plan.weeks[0][0].isSkipped == nil && plan.weeks[0][0].doneOn == nil)
        // Ohne die neuen Angaben schreibt die App auch nichts Neues hinein.
        let written = try #require(String(data: JSONEncoder().encode(plan), encoding: .utf8))
        for key in ["pausedOn", "finishedOn", "isSkipped", "doneOn"] { #expect(!written.contains(key)) }
    }

    @Test func neueFelderUeberstehenDieDatei() throws {
        var plan = newPlan(status: .paused)
        plan.pausedOn = today; plan.weeks[0][0].setDone(true); plan.weeks[0][0].doneOn = monday; plan.weeks[1][0].isSkipped = true
        #expect(try JSONDecoder().decode(TrainingPlan.self, from: JSONEncoder().encode(plan)) == plan)
        #expect(plan.weeks[1][0].openCopy.isSkipped == nil && plan.weeks[0][0].openCopy.doneOn == nil)
        plan.weeks[0][0].setDone(false)
        #expect(plan.weeks[0][0].doneOn == nil)
    }

    /// Verschieben und ein Haken aus einer zweiten Änderung: Beides gilt.
    @Test func verschiebenNebenEinemHaken() throws {
        let before = newPlan()
        var data = EditableData(plans: [before])
        data.plans[0].weeks[2][0].isDone = true
        data.save(before.moving(week: 1, to: monday.adding(14), completed: []), since: before, completed: [], on: today)
        #expect(data.plans[0].weeks.count == 4 && data.plans[0].weeks[1].isEmpty && data.plans[0].weeks[3][0].isDone)
    }

    /// Ausgelassenes ist kein Hinweis mehr wert, das Nächste schon.
    @Test func hinweisUeberspringtAusgelassenes() {
        var skipped = unit(3)
        skipped.isSkipped = true
        #expect(TrainingHint.make(on: today, report: nil, units: [skipped]) == nil)
        #expect(TrainingHint.make(on: today, report: nil, units: [unit(3)])?.title == "Dein Training für heute")
    }

    /// Ein Training für sich liegt auf der Skala des Tages und nie darüber.
    @Test func belastungJeTraining() throws {
        let training = LichtstandKitTests.workout(.running, from: 18, minutes: 40, effort: 6)
        var record = DayRecord(day: lastDay)
        record.workouts = [training]
        let output = run([lastDay: record], strength: [session(hour: 10)])
        let own = try #require(output.workoutLoads[training.id]), day = try #require(output.days[lastDay]?.load?.score)
        #expect(own > 0 && own < day && output.workoutLoads.count == 2)
        let plain = LichtstandKitTests.workout(.strength, from: 18, minutes: 40)
        record.workouts = [plain]
        #expect(run([lastDay: record]).workoutLoads.isEmpty, "Ohne Puls, Anstrengung und Sätze gibt es keinen Wert")
    }

    /// Ein anderer Tag für eine Einheit. Die einzige einer Woche bleibt in ihrer Woche, sonst würde daraus eine Ruhewoche und alle Nummern dahinter verschöben sich.
    @Test func einheitAufEinenAnderenTag() throws {
        var plan = newPlan()
        plan.weeks[1][1].isSkipped = true
        let id = plan.weeks[1][1].id, range = try #require(plan.movableDays(for: id, on: today))
        #expect(range == today...plan.lastDay)
        let moved = plan.moving(unit: id, to: monday.adding(15))
        #expect(moved.weeks[1].count == 1 && moved.weeks[2].map(\.weekday) == [1, 2, 4])
        #expect(moved.weeks[2][1].id == id && moved.weeks[2][1].isSkipped == nil && moved.units(on: monday.adding(15)).map(\.id) == [id])
        #expect(plan.moving(unit: id, to: monday.adding(40)) == plan && plan.moving(unit: UUID(), to: today) == plan)
        plan.weeks[1].removeFirst()
        #expect(plan.movableDays(for: id, on: today) == today...monday.adding(13))
        plan.weeks[1][0].isDone = true
        #expect(plan.movableDays(for: id, on: today) == nil && plan.moving(unit: id, to: today) == plan)
        #expect(newPlan(status: .paused).movableDays(for: id, on: today) == nil)
    }

    /// Freitags geplant, mittwochs gemacht: Es steht am Mittwoch, einmal, und die Einheit vom Mittwoch bleibt offen.
    @Test func vorgezogenesTrainingZaehltEinmal() {
        var plan = newPlan()
        plan.weeks[1].append(unit(3)); plan.weeks[1].append(unit(5))
        let early = plan.weeks[1][3].id, training = workout(today, minutes: 40)
        plan.complete(early, on: today)
        let week = PlanProgress(plan, today: today) { $0 == today ? [training] : [] }.weeks[1]
        let done = week.units.first { $0.id == early }
        #expect(done?.day == today && done?.state == .done && done?.workout == training && done?.reachedMinutes == 40)
        #expect(week.extra.isEmpty && week.units.first { $0.unit.weekday == 3 }?.state == .today)
        // Am geplanten Tag braucht es kein Datum, und der Haken lässt sich zurücknehmen.
        plan.complete(early, on: monday.adding(11))
        #expect(plan.weeks[1][3].isDone && plan.weeks[1][3].doneOn == nil)
    }

    /// Eine Stunde auf der Uhr, 20 Minuten davon angehalten: Woche und Zusammenfassung zählen 40.
    @Test func unterbrechungenZaehlenNicht() {
        let plan = newPlan(), training = workout(monday, minutes: 60)
        let progress = PlanProgress(plan, today: today, minutes: { $0.minutes - 20 }) { $0 == monday ? [training] : [] }
        #expect(progress.weeks[0].reachedMinutes == 40)
        #expect(PlanSummary(plan, progress, today: today) { _ in nil }.minutes == 40)
    }

    /// Eine Seite sichert noch mit dem Stand von vor dem Training: Der Tag des Trainings bleibt.
    @Test func trainingstagUeberstehtSpaeteresSichern() {
        let before = newPlan(), id = before.weeks[1][1].id
        var data = EditableData(plans: [before]), renamed = before
        data.plans[0].complete(id, on: today)
        renamed.name = "Neu"
        data.save(renamed, since: before, completed: [], on: today)
        #expect(data.plans[0].name == "Neu" && data.plans[0].weeks[1][1].isDone && data.plans[0].weeks[1][1].doneOn == today)
    }

    /// In Woche 2 etwas verpasst, in Woche 3 pausiert: Weiter geht es in Woche 3, und gleich fortgesetzt verschiebt sich nichts.
    @Test func verpasstesVerschiebtBeimFortsetzenNichts() {
        var plan = newPlan(status: .paused)
        plan.weeks[0][0].isDone = true; plan.weeks[0][1].isDone = true; plan.weeks[1][0].isDone = true
        plan.pausedOn = monday.adding(15)
        #expect(plan.trainingResumeWeek == 2)
        #expect(plan.resumed(on: monday.adding(15)).weeks == plan.weeks && plan.resumed(on: monday.adding(15)).start == plan.start)
        // Zwei Wochen später rückt nur die dritte.
        let later = plan.resumed(on: monday.adding(28))
        #expect(later.weeks.count == 5 && later.weekNumber(4) == 3 && later.weeks[1] == plan.weeks[1])
        // Ohne den Tag, etwa aus einer älteren Datei, zählt weiter die letzte mit Erledigtem.
        plan.pausedOn = nil
        #expect(plan.trainingResumeWeek == 1)
    }

    /// Verschoben, dann eine Einheit vorgezogen, dann „Rückgängig“: Der Plan steht wie vorher, das Training bleibt an seinem Tag.
    @Test func rueckgaengigBehaeltDenTrainingstag() {
        let before = newPlan(), after = before.moving(week: 1, to: monday.adding(14), completed: []), id = before.weeks[1][1].id
        let record = ChangeRecord(id: UUID(), date: today.start(), source: .assistant, actionID: "change_plan", summary: "", edits: [.plan(before: before, after: after)], state: .applied)
        var data = EditableData(plans: [after])
        data.plans[0].complete(id, on: today)
        for edit in data.undoing(record) { data.apply(edit) }
        #expect(data.plans[0].weeks.count == 3 && data.plans[0].weeks[1][1].isDone && data.plans[0].weeks[1][1].doneOn == today)
        // Ohne eigenes Datum gilt der Tag, an dem sie zuletzt stand.
        data = EditableData(plans: [after])
        data.plans[0].complete(id, on: monday.adding(17))
        #expect(data.plans[0].weeks[2][1].doneOn == nil)
        for edit in data.undoing(record) { data.apply(edit) }
        #expect(data.plans[0].weeks[1][1].doneOn == monday.adding(17))
    }

    /// Inzwischen erledigt, und eine ältere Seite verschiebt den Rest: Das Erledigte bleibt an seinem Tag.
    @Test func trainingstagUeberstehtSpaeteresVerschieben() {
        let before = newPlan(), id = before.weeks[1][1].id
        var data = EditableData(plans: [before])
        data.plans[0].complete(id, on: monday.adding(10))
        data.save(before.moving(week: 1, to: monday.adding(14), completed: []), since: before, completed: [], on: today)
        #expect(data.plans[0].weeks.count == 4 && data.plans[0].weeks[2][1].isDone && data.plans[0].weeks[2][1].doneOn == monday.adding(10))
    }

    /// Im Editor eines laufenden Plans rückt nie Vergangenes oder Erledigtes.
    @Test func wochenLoeschenUndDuplizieren() {
        var plan = newPlan()
        func rights(_ plan: TrainingPlan, _ completed: Set<UUID> = []) -> [String] {
            plan.weeks.indices.map { (plan.canDuplicate(week: $0, on: today) ? "d" : "-") + (plan.canRemove(week: $0, on: today, completed: completed) ? "l" : "-") }
        }
        #expect(rights(plan) == ["--", "dl", "dl"])
        #expect(rights(plan, [plan.weeks[1][0].id]) == ["--", "d-", "dl"], "durch ein Training belegt")
        plan.weeks[2][0].isDone = true
        #expect(rights(plan) == ["--", "dl", "d-"])
        #expect(rights(newPlan(status: .draft)) == ["dl", "dl", "dl"])
        plan.weeks = [plan.weeks[1]]; plan.status = .draft
        #expect(rights(plan) == ["d-"], "Eine Woche bleibt")
    }

    @Test func wochenHeissenUeberallGleich() {
        var plan = newPlan()
        plan.weeks.insert([], at: 1)
        #expect(plan.weeks.indices.map { PlanText.week($0, of: plan) } == ["Woche 1", "Ruhewoche", "Woche 2", "Woche 3"])
        #expect(plan.weeks.indices.map { PlanText.weekMark($0, of: plan) } == ["1", "zZ", "2", "3"])
        plan.weeks = [[], []]
        #expect(PlanText.week(1, of: plan) == "Woche 2" && PlanText.weekMark(0, of: plan) == "1")
    }

    /// In eine Ruhewoche oder darüber hinweg geht keine Einheit, sonst hießen alle Wochen dahinter anders.
    @Test func einheitBleibtVorDerRuhewoche() {
        var plan = newPlan()
        plan.weeks.insert([], at: 2)
        #expect(plan.movableDays(for: plan.weeks[1][1].id, on: today) == today...monday.adding(13))
        #expect(plan.movableDays(for: plan.weeks[3][0].id, on: today) == monday.adding(21)...monday.adding(27))
        #expect(plan.moving(unit: plan.weeks[1][1].id, to: monday.adding(15)) == plan)
    }

    @Test func datumstexte() {
        func day(_ y: Int, _ m: Int, _ d: Int) -> DayKey { DayKey(year: y, month: m, day: d) }
        #expect(PlanText.range(day(2026, 12, 21), day(2026, 12, 27)) == "21. bis 27. Dez.")
        #expect(PlanText.range(day(2026, 12, 28), day(2027, 1, 3)) == "28. Dez. bis 3. Jan.")
        #expect(PlanText.range(day(2026, 12, 21), day(2026, 12, 27), hasYear: true) == "21. bis 27. Dez. 2026")
        #expect(PlanText.range(day(2026, 12, 28), day(2027, 1, 3), hasYear: true) == "28. Dez. 2026 bis 3. Jan. 2027")
        #expect(PlanText.range(day(2026, 3, 30), day(2026, 4, 5), hasYear: true) == "30. März bis 5. Apr. 2026")
        #expect(PlanText.date(day(2026, 12, 14), hasYear: true) == "14. Dez. 2026" && PlanText.weekdayDate(day(2026, 12, 28)) == "Mo. 28. Dez.")
    }
}
