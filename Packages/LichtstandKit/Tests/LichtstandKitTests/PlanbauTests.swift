import Foundation
import Testing
@testable import LichtstandAktionen
@testable import LichtstandKit

/// Vom Ziel bis zum ersten Training: Antworten, Vorlagen, Gewichte, Bearbeiten und Beginn.
@Suite struct PlanbauTests {
    private let monday = DayKey(year: 2026, month: 12, day: 14)
    private func day(_ offset: Int) -> DayKey { monday.adding(offset) }
    private func template(_ id: String) throws -> PlanTemplate { try #require(PlanTemplate.all.first { $0.id == id }) }
    private func trained(_ exercise: String, _ sets: [(kg: Double, reps: Int)], daysAgo: Int = 3) -> StrengthSession {
        let start = day(-daysAgo).start().addingTimeInterval(12 * 3600)
        let done = sets.map { StrengthSet(weightKg: $0.kg, reps: $0.reps, done: true) }
        return StrengthSession(title: "Training", start: start, end: start.addingTimeInterval(3600), blocks: [ExerciseBlock(exerciseID: exercise, sets: done)])
    }

    // MARK: Antworten

    /// Der Satz unter den Tagen behauptet keinen Ruhetag, den es nicht gibt.
    @Test func satzUnterDenTagen() {
        var answers = PlanAnswers()
        #expect(answers.days == [1, 3, 5, 7], "Vorgewählt sind vier Tage")
        let spread = "Zwischen Montag und Sonntag liegt nach jedem Training ein Ruhetag."
        for count in 2...4 { answers.setCount(count); #expect(answers.days.count == count && answers.daysNote == spread) }
        answers.setCount(5); #expect(answers.daysNote == "Deine Ruhetage sind Mittwoch und Samstag.")
        answers.setCount(6); #expect(answers.daysNote == "Dein Ruhetag ist Sonntag.")
        answers.toggle(day: 7); #expect(!answers.hasDays && answers.daysNote == "Wähle zwei bis sechs Tage.")
        answers.setCount(2); answers.toggle(day: 1); #expect(answers.days == [4] && !answers.hasDays)
        answers.toggle(day: 3); #expect(answers.days == [3, 4] && answers.daysNote == "Deine Ruhetage sind Montag, Dienstag, Freitag, Samstag und Sonntag.")
    }

    @Test func eigeneTageBleibenBeiGleicherZahl() {
        var answers = PlanAnswers()
        answers.setCount(3); answers.toggle(day: 5); answers.toggle(day: 6)
        answers.setCount(3)
        #expect(answers.days == [1, 3, 6])
        #expect(!answers.isComplete)
        answers.aim = .muscle
        #expect(answers.isComplete)
    }

    @Test func ausruestung() {
        var answers = PlanAnswers()
        answers.toggle(gear: .band)
        #expect(answers.gear == [.barbell, .dumbbell, .machine, .cable, .band])
        answers.setPlace(.gym); #expect(answers.gear.contains(.band))
        answers.setPlace(.home); #expect(answers.gear == [.dumbbell])
        answers.setPlace(.bodyOnly); answers.toggle(gear: .barbell); #expect(answers.gear.isEmpty)
        let own = ExerciseLibrary.all.filter { ["deadlift", "dumbbell-curl"].contains($0.id) }
        let alone = PlanExercises.allowed(for: answers, own: own)
        #expect(!alone.isEmpty && alone.allSatisfy { $0.equipment == .bodyweight })
        #expect(!alone.contains { $0.id == "pull-up" })
    }

    /// Jede genannte Übung gibt es, unter dem Gerät, unter dem sie steht, und keine doppelt.
    @Test func auswahlStimmtMitDemKatalog() {
        for (gear, ids) in PlanExercises.withGear {
            for id in ids where ExerciseLibrary.find(id)?.equipment != gear { Issue.record("\(id) gehört nicht zu \(gear)") }
        }
        for id in PlanExercises.anywhere + PlanExercises.gymOnly where ExerciseLibrary.find(id)?.equipment != .bodyweight { Issue.record("\(id) braucht ein Gerät") }
        let all = PlanExercises.withGear.values.flatMap { $0 } + PlanExercises.anywhere + PlanExercises.gymOnly
        #expect(Set(all).count == all.count && Set(PlanExercises.withGear.keys) == Set(PlanAnswers.gear))
    }

    // MARK: Vorlagen

    @Test func vorlagenSindStimmig() {
        #expect(PlanTemplate.all.count == 7 && Set(PlanTemplate.all.map(\.id)).count == 7)
        for template in PlanTemplate.all {
            let build = template.build(start: monday, sessions: [])
            #expect(build.plan.weeks.count == template.weeks && build.plan.status == .draft && build.plan.start == monday)
            #expect(build.plan.weeks.allSatisfy { $0.map(\.weekday) == template.days })
            #expect(build.plan.trainingUnits.allSatisfy { unit in build.routines.contains { $0.id == unit.routineID && $0.name == unit.title } })
            let blocks = build.routines.flatMap(\.blocks)
            for block in blocks {
                guard let exercise = ExerciseLibrary.find(block.exerciseID) else { Issue.record("\(block.exerciseID) fehlt"); continue }
                #expect(block.sets.allSatisfy { $0.isTimed == exercise.isTimed && $0.weightKg.isZero })
            }
            let names = [template.name] + build.routines.map(\.name)
            #expect(names.allSatisfy { !PrivateWords.hide(sentence: $0) && AppWords.contains($0) })
        }
        #expect(PlanTemplate.Filter.allCases.allSatisfy { filter in PlanTemplate.all.contains { $0.filters.contains(filter) } })
    }

    @Test func versprochenesStimmt() throws {
        let short = try template("kurz").build(start: monday, sessions: [])
        #expect(short.routines.allSatisfy { $0.roughMinutes == 30 })
        let alone = try template("ohne-geraete").build(start: monday, sessions: [])
        #expect(alone.routines.flatMap(\.blocks).allSatisfy { ExerciseLibrary.find($0.exerciseID)?.equipment == .bodyweight })
        let home = try template("kurzhanteln").build(start: monday, sessions: [])
        let gear = Set(home.routines.flatMap(\.blocks).compactMap { ExerciseLibrary.find($0.exerciseID)?.equipment })
        #expect(gear == [.dumbbell, .bodyweight])
        #expect(try template("muskelaufbau").detail == "4 Tage · 8 Wochen · Studio")
    }

    @Test func jederEntwurfHatEigeneKennungen() throws {
        let one = try template("muskelaufbau").build(start: monday, sessions: []), two = try template("muskelaufbau").build(start: monday, sessions: [])
        #expect(Set(one.routines.map(\.id)).isDisjoint(with: two.routines.map(\.id)) && one.plan.id != two.plan.id)
        #expect(Set(one.plan.trainingUnits.map(\.id)).count == 32)
    }

    /// Zwei Routinen auf drei Tagen wechseln sich ab, auch über das Wochenende.
    @Test func reihenfolgeGehtWeiter() throws {
        let build = try template("grundkraft").build(start: monday, sessions: [])
        #expect(build.plan.weeks[0].map(\.title) == ["Kraft A", "Kraft B", "Kraft A"])
        #expect(build.plan.weeks[1].map(\.title) == ["Kraft B", "Kraft A", "Kraft B"])
        #expect(!build.isUniform && build.twin(of: 1) == nil && build.twin(of: 2) == 0 && build.twin(of: 3) == 1)
        let same = try template("muskelaufbau").build(start: monday, sessions: [])
        #expect(same.isUniform)
    }

    // MARK: Gewichte

    /// Ein Gewicht steht nur da, wenn damit zuletzt genug Wiederholungen gingen. Geraten wird nie.
    @Test func gewichteNurAusEigenenTrainings() throws {
        let sessions = [trained("barbell-bench-press", [(60, 8), (65, 8), (70, 5)]), trained("barbell-bench-press", [(90, 10)], daysAgo: 20), trained("lat-pulldown", [(50, 6)])]
        let build = try template("muskelaufbau").build(start: monday, sessions: sessions)
        func weights(_ id: String) -> [Double] { build.routines.flatMap(\.blocks).filter { $0.exerciseID == id }.flatMap(\.sets).map(\.weightKg) }
        #expect(weights("barbell-bench-press") == [65, 65, 65, 65])
        #expect(weights("lat-pulldown").allSatisfy { $0.isZero } && weights("leg-press").allSatisfy { $0.isZero })
    }

    @Test func fremdeGewichteZaehlenNicht() {
        let sets = [StrengthSet(kind: .warmup, weightKg: 40, reps: 8), StrengthSet(weightKg: 100, reps: 8)]
        let routine = Routine(name: "A", blocks: [ExerciseBlock(exerciseID: "deadlift", sets: sets)])
        var build = PlanBuild.make(name: "A", goal: "", days: [1], weeks: 1, routines: [routine], start: monday)
        build.fillWeights(from: [])
        #expect(build.routines.flatMap(\.blocks).flatMap(\.sets).allSatisfy { $0.weightKg.isZero })
    }

    // MARK: Bearbeiten

    @Test func laengeFolgtDemMuster() throws {
        var build = try template("grundkraft").build(start: monday, sessions: [])
        build.setLength(8)
        #expect(build.plan.weeks.count == 8 && build.twin(of: 6) == 0 && build.twin(of: 7) == 1)
        build.setLength(1)
        #expect(build.plan.weeks.count == 1 && build.routines.count == 2)
        build.setLength(0); #expect(build.plan.weeks.count == 1)
        build.setLength(99); #expect(build.plan.weeks.count == TrainingPlan.mostWeeks)
        #expect(Set(build.plan.trainingUnits.map(\.id)).count == build.plan.trainingUnits.count)
        var empty = PlanBuild.empty(start: monday)
        empty.setLength(10)
        #expect(empty.plan.weeks.count == 10 && !empty.hasUnits && !empty.isTouched)
    }

    @Test func tagInAllenOderEinerWoche() throws {
        var build = try template("muskelaufbau").build(start: monday, sessions: [])
        let unit = try #require(build.plan.weeks[0].first)
        build.set([unit], weekday: 2, week: nil)
        #expect(build.isUniform && build.plan.weeks.allSatisfy { $0.map(\.weekday) == [1, 2, 3, 5, 7] })
        #expect(Set(build.plan.trainingUnits.map(\.id)).count == 40)
        build.set([], weekday: 2, week: 3)
        #expect(!build.isUniform && build.plan.weeks[3].count == 4 && build.plan.weeks[4].count == 5)
        // Ist eine Routine nirgends mehr dran, bleibt sie nicht unbemerkt im Entwurf.
        build.set([], weekday: 7, week: nil)
        #expect(!build.routines.contains { $0.name == "Oberkörper B" } && build.routines.count == 3)
    }

    @Test func geaenderteRoutineZiehtNach() throws {
        var build = try template("muskelaufbau").build(start: monday, sessions: [])
        var routine = try #require(build.routines.first)
        routine.name = "Beine"; routine.blocks.removeLast(2)
        build.update(routine)
        let units = build.plan.trainingUnits.filter { $0.routineID == routine.id }
        #expect(units.count == 8 && units.allSatisfy { $0.title == "Beine" && $0.targetMinutes == routine.roughMinutes })
    }

    // MARK: Beginn

    @Test func beginntMittenInDerWoche() throws {
        let plan = try template("muskelaufbau").build(start: monday, sessions: []).plan
        let full = plan.beginning(on: monday)
        #expect(full.start == monday && full.weeks[0].count == 4 && plan.beginsFull(on: monday))
        let late = plan.beginning(on: day(3))
        #expect(late.start == monday && late.weeks[0].map(\.weekday) == [5, 7] && late.weeks.count == 8 && !plan.beginsFull(on: day(3)))
        #expect(late.firstTraining == day(4) && late.lastDay == day(55))
        let sunday = plan.beginning(on: day(6))
        #expect(sunday.weeks[0].map(\.weekday) == [7] && sunday.firstTraining == day(6))
    }

    /// Ohne ein Training bis Sonntag beginnt der Plan am Montag danach, sonst gäbe es gleich eine leere erste Woche.
    @Test func beginntSonstAmMontag() throws {
        let plan = try template("grundkraft").build(start: monday, sessions: []).plan
        let late = plan.beginning(on: day(5))
        #expect(late.start == day(7) && late.weeks[0].count == 3 && late.firstTraining == day(7) && plan.beginsFull(on: day(5)))
    }

    @Test func startSichertAllesInEinemZug() throws {
        let running = TrainingPlan(name: "Alt", start: day(-7), weeks: [[PlannedWorkout(weekday: 1, title: "Laufen", kind: .running)]], status: .active)
        var data = EditableData(plans: [running])
        let build = try template("grundkraft").build(start: monday, sessions: [])
        data.save(build, isRunning: true, completed: [], on: monday)
        #expect(data.plans.map(\.name) == ["Grundkraft", "Alt"] && data.plans.map(\.status) == [.active, .paused])
        #expect(data.routines.map(\.name) == ["Kraft A", "Kraft B"])
        // Dieselbe Vorlage noch einmal: gleiche Routinen, kein zweites Paar.
        let again = try template("grundkraft").build(start: monday, sessions: [])
        data.save(again, isRunning: false, completed: [], on: monday)
        #expect(data.routines.count == 2 && data.plans.count == 3 && data.plans.filter { $0.status == .active }.count == 1)
        let known = Set(data.routines.map(\.id))
        #expect(data.plans.flatMap(\.trainingUnits).compactMap(\.routineID).allSatisfy(known.contains))
    }

    // MARK: Zwischenstand

    @Test func entwurfUeberstehtDenNeustart() throws {
        var own = UserCollections()
        own.planDraft.answers.aim = .strength; own.planDraft.answers.setCount(5); own.planDraft.wish = "Mehr Rücken"
        own.planDraft.result = try template("kurz").build(start: monday, sessions: []); own.planDraft.way = .template
        let slot = try #require(UserCollections.files.first { $0.file == "plan-entwurf.json" })
        let data = try slot.encode(own)
        var read = UserCollections()
        let isWhole = try slot.decode(data, &read)
        #expect(isWhole && read.planDraft == own.planDraft)
        // Eine neuere Fassung kennt einen weiteren Weg. Der Rest bleibt.
        let odd = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"way\":\"template\"", with: "\"way\":\"neu\"").utf8)
        let isWholeToo = try slot.decode(odd, &read)
        #expect(!isWholeToo && read.planDraft.way == nil && read.planDraft.wish == "Mehr Rücken" && read.planDraft.result == own.planDraft.result)
    }

    /// Eine Menge hat in jedem Prozess eine andere Reihenfolge. Die Datei darf davon nicht abhängen, und der Export nennt nur Tageswerte „days“.
    @Test func antwortenStehenInFesterReihenfolge() throws {
        var answers = PlanAnswers()
        answers.aim = .fitness; answers.setCount(4); answers.toggle(gear: .band)
        let data = try JSONEncoder().encode(answers), text = String(decoding: data, as: UTF8.self), back = try JSONDecoder().decode(PlanAnswers.self, from: data)
        #expect(back == answers)
        #expect(text.contains(#"["band","barbell","cable","dumbbell","machine"]"#))
        #expect(!text.contains(#""days""#) && text.contains(#""weekdays":[1,3,5,7]"#))
    }

    @Test func fertigVergisstNurDenEntwurf() throws {
        var draft = PlanDraft()
        draft.answers.aim = .muscle; draft.own = .empty(start: monday)
        draft.show(try template("kurz").build(start: monday, sessions: []), from: .template)
        draft.finish()
        #expect(draft.result == nil && draft.own != nil && draft.answers.aim == .muscle)
        draft.show(.empty(start: monday), from: .own); draft.finish()
        #expect(draft.own == nil)
    }

    /// Unverändert geht bei einer Vorlage nichts verloren, deshalb fragt die Seite nur nach einer Änderung.
    @Test func aenderungenAmEntwurf() throws {
        var draft = PlanDraft()
        draft.show(try template("kurz").build(start: monday, sessions: []), from: .template)
        draft.change { $0.setLength(6) }
        #expect(!draft.isChanged && draft.own == nil)
        draft.change { $0.setLength(5) }
        #expect(draft.isChanged && draft.result?.plan.weeks.count == 5 && draft.own == nil)
        draft.wish = "Kürzer"
        let proposal = try template("einstieg").build(start: monday, sessions: [])
        draft.adopt(proposal)
        #expect(draft.result == proposal && draft.wish.isEmpty && draft.way == .template)
        draft.show(proposal, from: .own); draft.change { $0.plan.name = "Neu" }
        #expect(draft.own == draft.result && draft.own?.plan.name == "Neu")
        draft.finish()
        draft.change { $0.setLength(2) }
        #expect(draft.result == nil && !draft.isChanged)
    }

    /// Eine Routine aus der eigenen Liste ändert sich dort erst mit dem Plan. Wer den Entwurf verwirft, hat nichts geändert.
    @Test func gesicherteRoutineAendertSichErstMitDemPlan() throws {
        let build = try template("kurz").build(start: monday, sessions: [])
        let old = build.routines[0]
        var own = PlanBuild(plan: build.plan, routines: [build.routines[1]]), new = old
        new.name = "Neuer Name"; new.blocks.removeLast()
        own.update(new, was: old)
        let units = own.plan.trainingUnits.filter { $0.routineID == old.id }
        #expect(own.routines.count == 2 && !units.isEmpty && own.routine(old.id, saved: [old]) == new)
        #expect(units.allSatisfy { $0.title == "Neuer Name" && $0.targetMinutes == new.roughMinutes })
        new.note = "Zweite Änderung"
        own.update(new)
        let read = try JSONDecoder().decode(PlanBuild.self, from: JSONEncoder().encode(own))
        #expect(read == own, "Nach dem Neustart wüsste der Entwurf nicht mehr, was geändert ist")

        var data = EditableData(routines: [old])
        data.save(read, isRunning: false, completed: [], on: monday)
        #expect(data.routines.count == 2 && data.routines.first { $0.id == old.id } == new, "Genau einmal, mit der Änderung")

        // Inzwischen auch in der Liste geändert: Keine der beiden Änderungen geht verloren.
        var later = old
        later.name = "In der Liste geändert"
        data = EditableData(routines: [later])
        data.save(read, isRunning: false, completed: [], on: monday)
        let copy = try #require(data.routines.first { $0.name == "Neuer Name" })
        #expect(data.routines.first == later && copy.id != old.id && copy.note == "Zweite Änderung")
        let saved: [PlannedWorkout] = data.plans.flatMap { $0.trainingUnits }
        #expect(saved.allSatisfy { $0.routineID != old.id })
    }

    /// Ohne Änderung im Entwurf bleibt eine gesicherte Routine, wie sie ist.
    @Test func gesicherteRoutineOhneAenderungBleibt() throws {
        let build = try template("kurz").build(start: monday, sessions: [])
        var mine = build.routines[0]
        mine.name = "Meine"
        var data = EditableData(routines: [mine])
        data.save(build, isRunning: false, completed: [], on: monday)
        #expect(data.routines.first == mine)
    }

    @Test func alleWochenWieEine() throws {
        var build = try template("muskelaufbau").build(start: monday, sessions: [])
        build.set([], weekday: 1, week: 2)
        #expect(!build.isUniform)
        build.repeatWeek(2)
        #expect(build.isUniform && build.plan.weeks.allSatisfy { $0.map(\.weekday) == [3, 5, 7] })
        #expect(Set(build.plan.trainingUnits.map(\.id)).count == build.plan.trainingUnits.count)
        build.repeatWeek(99)
        #expect(build.plan.weeks.count == 8)
    }

    @Test func geraeteImWunsch() {
        #expect(PlanExercises.named(in: "Mit Kettlebell, bitte") == [.kettlebell])
        #expect(PlanExercises.named(in: "Mehr mit Kurzhanteln und Widerstandsbändern") == [.dumbbell, .band])
        #expect(PlanExercises.named(in: "Mehr Maschinen, weniger Langhantel") == [.machine])
        #expect(PlanExercises.named(in: "Ohne Langhantel und Kabelzug, dafür Kettlebell") == [.kettlebell])
        #expect(PlanExercises.named(in: "Keine Maschinen aber Bänder") == [.band])
        for wish in ["Ohne Langhantel", "Bitte keine Kurzhanteln", "Vorsicht wegen der Bandscheibe", "Mehr Rücken", "Kürzer"] { #expect(PlanExercises.named(in: wish).isEmpty, "\(wish)") }
    }

    @Test func eineEinheitTauschen() throws {
        var build = try template("kurz").build(start: monday, sessions: [])
        let unit = build.plan.weeks[1][0], before = build.plan.weeks[0]
        build.replace(unit.id, with: PlannedWorkout(weekday: 7, title: "Lauf", kind: .running, targetMinutes: 40))
        let last = try #require(build.plan.weeks[1].last)
        #expect(last.id == unit.id && last.title == "Lauf" && build.plan.weeks[1].count == 3 && build.plan.weeks[0] == before)
        build.replace(unit.id, with: nil)
        #expect(build.plan.weeks[1].count == 2)
    }

    /// Aus der Vorschau zurück in den eigenen Bau: Was dort geändert wird, zeigt und startet auch die Vorschau, selbst wenn die App dazwischen endet.
    @Test func eigenerBauUndVorschauBleibenGleich() throws {
        let lauf = PlannedWorkout(weekday: 1, title: "Lauf", kind: .running)
        var draft = PlanDraft()
        draft.changeOwn(start: monday) { $0.set([lauf], weekday: 1, week: nil) }
        #expect(draft.result == nil && draft.own?.hasUnits == true)
        draft.show(try #require(draft.own), from: .own)
        draft.changeOwn(start: monday) { $0.set([lauf], weekday: 3, week: nil) }
        #expect(draft.result == draft.own && draft.result?.plan.weeks.first?.map(\.weekday) == [1, 3])
        // Zeigt die Vorschau eine Vorlage, bleibt die unberührt.
        let other = try template("kurz").build(start: monday, sessions: [])
        draft.show(other, from: .template)
        draft.changeOwn(start: monday) { $0.setLength(5) }
        #expect(draft.result == other && draft.own?.plan.weeks.count == 5)
    }

    @Test func dauerImSchnitt() {
        var build = PlanBuild.empty(weeks: 1, start: monday)
        #expect(build.usualMinutes == nil)
        build.plan.weeks[0] = [PlannedWorkout(weekday: 1, title: "A", kind: .running, targetMinutes: 50), PlannedWorkout(weekday: 3, title: "B", kind: .running, targetMinutes: 63)]
        #expect(build.usualMinutes == 55)
    }
}
