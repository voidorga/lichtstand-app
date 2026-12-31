import Foundation
import LichtstandKit
import LichtstandUI
import SwiftUI

// Gemeinsame Hilfen des Bereichs Training: Texte, Kalender, Datenzugriff.

extension DayKey {
    /// 1 = Montag … 7 = Sonntag.
    var trainingWeekday: Int { (Calendar.current.component(.weekday, from: start()) + 5) % 7 + 1 }
    var trainingMonday: DayKey { adding(1 - trainingWeekday) }
}

enum TrainingText {
    static let german = Locale(identifier: "de_DE")
    static let weekdaysShort = ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"]
    static let weekdays = ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]
    static let unknownExercise = "Gelöschte Übung"

    /// Pulszonen 1 bis 5, überall in der App gleich benannt: „Zone 2, locker“.
    static func zone(_ number: Int) -> String {
        "Zone \(number), \(["sehr locker", "locker", "zügig", "hart", "maximal"][min(max(number, 1), 5) - 1])"
    }

    static func weekday(_ number: Int) -> String { weekdays[min(max(number, 1), 7) - 1] }

    static func day(_ day: DayKey) -> String {
        if day == .today { return "Heute" }
        if day == DayKey.today.adding(-1) { return "Gestern" }
        if day == DayKey.today.adding(1) { return "Morgen" }
        return day.start().formatted(Date.FormatStyle(locale: german).weekday(.wide).day().month(.wide))
    }
    /// „Dienstag, 22. Dez.“ für Überschriften mit Knöpfen daneben.
    static func shortDay(_ day: DayKey) -> String { day.start().formatted(Date.FormatStyle(locale: german).weekday(.wide).day().month(.abbreviated)) }
    static func shortDate(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: german).day().month(.abbreviated)) }
    static func longDate(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: german).day().month(.wide).year()) }
    static func fullDate(_ date: Date) -> String { date.formatted(Date.FormatStyle(locale: german).weekday(.wide).day().month(.wide).year()) }

    /// Gewicht mit deutschem Komma und nur so vielen Stellen wie nötig: 60, 62,5, 61,25.
    static func weight(_ kg: Double) -> String {
        kg.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(german))
    }
    /// Liest „62,5“ und „62.5“. `nil` bei Text, der keine Zahl ab 0 ist.
    static func parse(_ text: String) -> Double? {
        let clean = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(clean), value.isFinite, value >= 0 else { return nil }
        return value
    }
    static func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
    /// Angaben mit „·“ verbunden. Umbrochen wird nur dazwischen, nicht in „Anstrengung 7“ oder „1 Std. 30 Min.“.
    static func joined(_ parts: [String]) -> String {
        parts.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: " · ")
    }
    static func sets(_ value: Double) -> String { Format.number(value, digits: value.rounded() == value ? 0 : 1) }

    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", max(0, seconds) / 60, max(0, seconds) % 60) }
    /// Laufende Zeit wie auf einer Stoppuhr: „08:52“, ab einer Stunde „1:02:09“.
    static func running(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return s < 3600 ? String(format: "%02d:%02d", s / 60, s % 60) : String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
    }
    /// Dasselbe zum Vorlesen: „2 Minuten, 4 Sekunden“.
    static func spokenTime(_ seconds: Int) -> String {
        let s = max(0, seconds), parts = [(s / 3600, "Stunde", "Stunden"), (s / 60 % 60, "Minute", "Minuten"), (s % 60, "Sekunde", "Sekunden")]
        let named = parts.filter { $0.0 > 0 }.map { count($0.0, $0.1, $0.2) }
        return named.isEmpty ? "0 Sekunden" : named.joined(separator: ", ")
    }
    static func rest(_ seconds: Int) -> String { seconds == 0 ? "Keine Pause" : "\(clock(seconds)) Min. Pause" }

    static func result(_ set: StrengthSet) -> String {
        let amount: String
        if let seconds = set.seconds { amount = "\(seconds) Sek." } else { amount = "\(set.reps)" }
        if set.weightKg > 0 { return "\(weight(set.weightKg)) kg × \(amount)" }
        return set.seconds == nil ? "\(set.reps) Wdh." : amount
    }
    /// Dasselbe für einen Satz, der noch kommt. Ohne Wiederholungen nur das Gewicht, ohne beides nichts, nie „× 0“.
    static func planned(_ set: StrengthSet) -> String? {
        if (set.seconds ?? set.reps) > 0 { return result(set) }
        return set.weightKg > 0 ? "\(weight(set.weightKg)) kg" : nil
    }
    /// Arbeitssätze vom letzten Mal: „60 kg × 8, 8 · 62,5 kg × 6“, ohne Gewicht „20, 18 Wdh.“, nach Zeit „45, 40 Sek.“. `nil` ohne solche Sätze.
    static func lastTime(_ sets: [StrengthSet]) -> String? {
        let runs = StrengthMath.runs(sets).map { run in
            let isTimed = run[0].isTimed, amounts = run.map { "\($0.seconds ?? $0.reps)" }.joined(separator: ", ")
            guard run[0].weightKg > 0 else { return "\(amounts) \(isTimed ? "Sek." : "Wdh.")" }
            return "\(weight(run[0].weightKg)) kg × \(amounts)\(isTimed ? " Sek." : "")"
        }
        return runs.isEmpty ? nil : runs.joined(separator: " · ")
    }
    /// Geplante Arbeitssätze: „3 × 10 mit 40 kg“, „3 × 40 Sek.“, sonst je Gewicht „60 kg × 8, 8 · 62,5 kg × 6“.
    static func plan(_ sets: [StrengthSet]) -> String {
        let work = sets.filter(\.kind.countsAsWork)
        guard let first = work.first else { return "Keine Arbeitssätze" }
        guard isEven(work) else {
            return StrengthMath.groups(work).map { run in
                let amounts = run.map { "\($0.seconds ?? $0.reps)" }.joined(separator: ", "), unit = run[0].isTimed ? "Sek." : "Wdh."
                return run[0].weightKg > 0 ? "\(weight(run[0].weightKg)) kg × \(amounts)\(run[0].isTimed ? " Sek." : "")" : "\(amounts) \(unit)"
            }.joined(separator: " · ")
        }
        let amount = "\(work.count) × \(first.seconds.map { "\($0) Sek." } ?? "\(first.reps)")"
        return first.weightKg > 0 ? "\(amount) mit \(weight(first.weightKg)) kg" : amount
    }
    /// Der neue Plan neben dem alten. Hat sich nur das Gewicht geändert, reicht das: „3 × 10 mit 37,5 kg → 40 kg“.
    static func plan(_ sets: [StrengthSet], after before: [StrengthSet]) -> String {
        let new = sets.filter(\.kind.countsAsWork), old = before.filter(\.kind.countsAsWork)
        guard let first = new.first, let was = old.first, isEven(new), isEven(old), new.count == old.count, first.weightKg > 0, was.weightKg > 0,
              first.reps == was.reps, first.seconds == was.seconds else { return plan(sets) }
        return "\(weight(first.weightKg)) kg"
    }
    /// Alle Sätze gleich geplant.
    private static func isEven(_ sets: [StrengthSet]) -> Bool { sets.allSatisfy { $0.weightKg == sets[0].weightKg && $0.reps == sets[0].reps && $0.seconds == sets[0].seconds } }

    /// „23 min“ oder „1 Std. 12 min“, unter einer Minute Sekunden statt einer 0.
    static func length(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return "\(Int(seconds.rounded())) Sek." }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) Std." : "\(minutes / 60) Std. \(minutes % 60) min"
    }
    /// Kleine Zahlen in Sätzen als Wort: „zwei“, ab 13 als Ziffern.
    static func word(_ n: Int) -> String {
        let words = ["null", "ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn", "elf", "zwölf"]
        return words.indices.contains(n) ? words[n] : "\(n)"
    }
}

extension SetKind {
    static let offered: [SetKind] = [.warmup, .work, .drop, .failure, .cooldown]
    var trainingName: String {
        switch self {
        case .warmup: "Aufwärmsatz"
        case .work: "Arbeitssatz"
        case .drop: "Dropsatz"
        case .failure: "Bis zum Versagen"
        case .cooldown: "Abkühlsatz"
        }
    }
    /// Kurzzeichen in der Satzzeile; Arbeitssätze zeigen ihre Nummer.
    var trainingMark: String? {
        switch self { case .warmup: "A"; case .work: nil; case .drop: "D"; case .failure: "V"; case .cooldown: "K" }
    }
}

extension TrainingStatusReport.Phase {
    var trainingName: String {
        switch self {
        case .building: "Aufbau"
        case .maintaining: "Erhalt"
        case .peaking: "Bestform"
        case .recovering: "Entlastung"
        case .overreaching: "Zu viel auf einmal"
        case .detraining: "Form lässt nach"
        }
    }
    var trainingSymbol: String {
        switch self {
        case .building: "arrow.up.right"
        case .maintaining: "equal"
        case .peaking: "star.fill"
        case .recovering: "leaf.fill"
        case .overreaching: "exclamationmark.triangle.fill"
        case .detraining: "arrow.down.right"
        }
    }
}

extension AppModel {
    var finishedSessions: [StrengthSession] { data.sessions.filter { $0.end != nil } }
    var openSession: StrengthSession? { data.sessions.filter { $0.end == nil }.max { $0.start < $1.start } }

    func exerciseName(_ id: String) -> String { exercise(id)?.name ?? TrainingText.unknownExercise }

    // MARK: Aktivitäten eines Tages

    /// Eingetragene Sätze zu einem Training: über die Kennung oder, wenn die Uhr getrennt aufgezeichnet hat, über die Zeit.
    func strengthSession(for workout: Workout) -> StrengthSession? {
        if let id = workout.strengthSessionID, let match = data.sessions.first(where: { $0.id == id }) { return match }
        guard workout.kind.isStrength else { return nil }
        return finishedSessions.first { session in
            guard let end = session.end else { return false }
            let shared = min(end, workout.end).timeIntervalSince(max(session.start, workout.start))
            let shorter = min(end.timeIntervalSince(session.start), workout.end.timeIntervalSince(workout.start))
            return shared > 0 && shared > shorter * 0.5
        }
    }

    /// Dauer zum Anzeigen, überall dieselbe: bei einer Krafteinheit ohne die Zeit, in der sie angehalten war, wie im Abschluss.
    func activeMinutes(of workout: Workout) -> Double { workout.activeMinutes(in: strengthSession(for: workout)) }

    /// Trainings des Tages, dazu Krafteinheiten, die (noch) nicht als Training aus Apple Health zurückkamen.
    func trainingActivities(on day: DayKey) -> [Workout] { trainingActivities(on: day, sessions: finishedSessions.filter { DayKey($0.start) == day }) }

    /// Dasselbe, wenn die Krafteinheiten des Tages schon herausgesucht sind.
    func trainingActivities(on day: DayKey, sessions: [StrengthSession]) -> [Workout] {
        let workouts = record(day)?.workouts ?? []
        let linked = Set(workouts.compactMap { strengthSession(for: $0)?.id })
        let extra = sessions.filter { !linked.contains($0.id) }.map { session in
            Workout(id: session.id, kind: .strength, start: session.start, end: session.end ?? session.start, title: session.title,
                    effort: session.effort, strengthSessionID: session.id, isFromThisPhone: session.watchEntry != nil ? false : nil)
        }
        return (workouts.map(named) + extra).sorted { $0.start < $1.start }
    }

    /// Die Uhr trägt keinen Namen ein. Zu ihrem Eintrag gehört der des Krafttrainings.
    private func named(_ workout: Workout) -> Workout {
        guard workout.title == nil, let id = workout.strengthSessionID, let session = data.sessions.first(where: { $0.id == id }), !session.title.isEmpty else { return workout }
        var copy = workout
        copy.title = session.title
        return copy
    }

    /// Ein anderes Training in dieser Zeit, auch eins vom Vorabend über Mitternacht. `except`: das Training, um das es geht.
    func overlap(_ span: TrainingSpan, except own: Workout? = nil) -> Workout? {
        let session = own.flatMap { strengthSession(for: $0)?.id }
        let others = span.days().flatMap { trainingActivities(on: $0) }.filter { other in
            other.id != own?.id && (session == nil || strengthSession(for: other)?.id != session)
        }
        return span.overlap(with: others)
    }

    /// Alle gelesenen Trainings bis heute, das neueste zuerst.
    var trainingHistory: [Workout] {
        let sessions = Dictionary(grouping: finishedSessions) { DayKey($0.start) }
        let days = Set(sessions.keys).union(records.values.filter { !$0.workouts.isEmpty }.map(\.day))
        return days.filter { $0 <= .today }.flatMap { trainingActivities(on: $0, sessions: sessions[$0] ?? []) }.sorted { ($0.start, $0.id.uuidString) > ($1.start, $1.id.uuidString) }
    }

    /// „52 min · 14 Sätze · 6.099 kg“ oder „36 min · 6,2 km · Puls 148“. Was fehlt, steht nicht da. `isShort`: nur Dauer und Umfang.
    func trainingLine(_ workout: Workout, isShort: Bool = false) -> [String] {
        let minutes = activeMinutes(of: workout)
        // Unter einer Minute stünde sonst „0 min“ da.
        var parts = [minutes < 1 ? TrainingText.length(minutes * 60) : AuswertungText.duration(minutes)]
        if workout.kind.isStrength {
            guard let session = strengthSession(for: workout), session.workingSets > 0 else { return parts }
            parts.append(TrainingText.count(session.workingSets, "Satz", "Sätze"))
            if !isShort, session.volumeKg >= 1 { parts.append("\(Format.number(session.volumeKg)) kg") }
        } else {
            if let km = workout.trainingKilometers { parts.append("\(AuswertungText.kilometers(km)) km") }
            if !isShort, let pulse = workout.averageHeartRate { parts.append("Puls \(Format.number(pulse))") }
        }
        return parts
    }

    /// Aktueller Stand eines Trainings, falls es sich seit dem Öffnen geändert hat.
    func currentWorkout(_ workout: Workout) -> Workout {
        if let same = trainingActivities(on: DayKey(workout.start)).first(where: { $0.id == workout.id }) { return same }
        // Nach dem Bearbeiten liegt es vielleicht an einem anderen Tag oder hat in Apple Health einen neuen Eintrag.
        if let id = workout.strengthSessionID, let session = data.sessions.first(where: { $0.id == id }) {
            return trainingActivities(on: DayKey(session.start)).first { strengthSession(for: $0)?.id == id } ?? workout
        }
        return data.manualWorkouts.first { $0.id == workout.id } ?? workout
    }

    func setTrainingEffort(_ effort: Double, for workout: Workout) {
        if let session = strengthSession(for: workout) {
            update(\.sessions) { list in if let i = list.firstIndex(where: { $0.id == session.id }) { list[i].effort = effort } }
        }
        if record(DayKey(workout.start))?.workouts.contains(where: { $0.id == workout.id }) == true { setEffort(effort, for: workout) }
    }


    // MARK: Krafteinheiten vorbereiten

    func progress(_ exerciseID: String) -> ExerciseProgress { StrengthMath.progress(for: exerciseID, in: finishedSessions) }

    /// Sätze einer Vorlage mit den Werten vom letzten Mal füllen, Satzart für Satzart.
    func prefilled(_ block: ExerciseBlock) -> ExerciseBlock {
        var fresh = StrengthMath.filled(block, from: finishedSessions) { exercise($0) }
        fresh.id = UUID(); fresh.countingSetAt = nil
        for i in fresh.sets.indices { fresh.sets[i].id = UUID() }
        return fresh
    }

    /// Neuer Block für eine Übung: wie beim letzten Mal, sonst drei Sätze zum Anpassen.
    func newBlock(for exercise: Exercise) -> ExerciseBlock {
        let last = progress(exercise.id).lastSets
        let sets: [StrengthSet]
        if last.isEmpty {
            sets = (0..<3).map { _ in StrengthSet(reps: exercise.isTimed ? 0 : 8, seconds: exercise.isTimed ? 30 : nil) }
        } else {
            sets = last.map(\.fresh)
        }
        return ExerciseBlock(exerciseID: exercise.id, sets: sets, restSeconds: rest(for: exercise)).fitted(to: exercise)
    }

    /// Zuletzt trainierte Übungen, die neueste zuerst.
    func recentExercises(_ count: Int) -> [Exercise] {
        var seen = Set<String>(), result: [Exercise] = []
        for block in finishedSessions.sorted(by: { $0.start > $1.start }).flatMap(\.blocks) where result.count < count && seen.insert(block.exerciseID).inserted {
            if let known = exercise(block.exerciseID) { result.append(known) }
        }
        return result
    }

    /// Die eingestellte Standard-Pause, bei Halteübungen höchstens eine Minute.
    func rest(for exercise: Exercise?) -> Int {
        let standard = data.settings.strength.defaultRest
        return exercise?.isTimed == true ? min(60, standard) : standard
    }

    /// Energie eines Krafttrainings: gemessen, wenn eine Uhr es getrennt aufgezeichnet hat, sonst geschätzt. `nil`: unbekannt.
    /// Der Ruheumsatz ist immer eine Schätzung, `total` also auch.
    func energy(of session: StrengthSession) -> (active: Double, isMeasured: Bool, total: Double?)? {
        let estimate = StrengthEnergy(session, bodyWeightKg: latestWeightKg)
        // Ein Eintrag mit der Kennung stammt von Lichtstand selbst und enthält nur dieselbe Schätzung.
        let measured = trainingActivities(on: DayKey(session.start)).first { $0.strengthSessionID != session.id && strengthSession(for: $0)?.id == session.id }?.energyKcal
        if let measured, measured > 0 { return (active: measured, isMeasured: true, total: estimate.map { measured + $0.total - $0.active }) }
        return estimate.map { (active: $0.active, isMeasured: false, total: $0.total) }
    }

    /// Die Zahlen eines Krafttrainings, im Abschluss und auf seiner Seite dieselben. Was fehlt, steht als „–“ da und nie als 0.
    func values(of session: StrengthSession) -> [KraftWerte.Wert] {
        let work = session.blocks.flatMap(\.sets).filter(\.kind.countsAsWork), reps = work.filter { !$0.isTimed }.map(\.reps).reduce(0, +)
        // Unter einer halben Kilokalorie oder Sekunde stünde gerundet eine 0 da.
        let energy = self.energy(of: session).flatMap { $0.active >= 0.5 ? $0 : nil }, lifting = session.secondsInSets.flatMap { $0 >= 0.5 ? $0 : nil }
        return [
            KraftWerte.Wert(name: "Aktive Dauer", text: lifting.map { TrainingText.length($0) }),
            KraftWerte.Wert(name: "Gesamtdauer", text: TrainingText.length(session.activeSeconds(from: session.start, to: session.end ?? session.start))),
            KraftWerte.Wert(name: "Wiederholungen", text: reps > 0 ? Format.number(Double(reps)) : nil),
            KraftWerte.Wert(name: "Gewicht gesamt", text: session.volumeKg > 0 ? "\(Format.number(session.volumeKg)) kg" : nil),
            KraftWerte.Wert(name: "Aktive Energie", text: energy.map { "\($0.isMeasured ? "" : "ca. ")\(Format.number($0.active)) kcal" }),
            KraftWerte.Wert(name: "Energie gesamt", text: energy?.total.map { "ca. \(Format.number($0)) kcal" }),
        ]
    }

    /// Das Training gehört ab jetzt zu dieser Routine, falls sie wirklich gesichert wurde.
    func link(_ sessionID: UUID, to routineID: UUID) -> Bool {
        guard data.routines.contains(where: { $0.id == routineID }) else { return false }
        update(\.sessions, recompute: false) { list in if let i = list.firstIndex(where: { $0.id == sessionID }) { list[i].routineID = routineID } }
        return true
    }

    // MARK: Plan

    func plannedUnits(on day: DayKey) -> [PlannedWorkout] { activePlan?.units(on: day) ?? [] }

    /// Erledigte Einheiten eines Tages im aktiven Plan: abgehakt oder durch ein Training belegt.
    func completedUnits(on day: DayKey) -> Set<UUID> {
        PlanMatching.completedUnits(plannedUnits(on: day), workouts: trainingActivities(on: day))
    }

    /// Das Krafttraining, das heute im Plan steht und noch offen ist. Die Uhr bietet es zuerst an.
    var plannedStrengthToday: PlannedStrength? {
        guard let plan = activePlan else { return nil }
        let done = completedUnits(on: .today)
        guard let unit = plannedUnits(on: .today).first(where: { $0.kind.isStrength && !$0.isDone && $0.isSkipped != true && !done.contains($0.id) }) else { return nil }
        return PlannedStrength(day: .today, planID: plan.id, unitID: unit.id, title: unit.title, routineID: unit.routineID)
    }

    /// Hinweise zu Training und Belastung eines Tages, heute mit dem Tageshinweis zuerst.
    func trainingBriefings(on day: DayKey) -> [Briefing] {
        let list = (report(day)?.briefings ?? []).filter { $0.topic == .training || $0.topic == .load }
        return (day == .today ? [todayTrainingHint].compactMap { $0 } : []) + list
    }

    /// Was heute ansteht oder geschafft ist, im Licht von Erholung und Zielbereich.
    var todayTrainingHint: Briefing? {
        let today = DayKey.today
        var next: (unit: PlannedWorkout, day: DayKey)?
        for offset in 1...14 where next == nil {
            let day = today.adding(offset)
            next = plannedUnits(on: day).first { !$0.isDone && $0.isSkipped != true }.map { ($0, day) }
        }
        let sessions = finishedSessions, results = sessions.filter { DayKey($0.start) == today }.compactMap { TrainingHint.Result($0, earlier: sessions) }
        return TrainingHint.make(on: today, report: report(today), units: plannedUnits(on: today), completed: completedUnits(on: today),
                                 workouts: trainingActivities(on: today), results: results, next: next, phase: output.training?.phase, now: clock)
    }

    /// Nur der laufende Plan gleicht sich mit Trainings ab. Bei allen anderen zählt, was beim Anhalten festgehalten wurde.
    func completedUnits(in plan: TrainingPlan) -> Set<UUID> {
        guard plan.status == .active else { return Set(plan.trainingUnits.filter(\.isDone).map(\.id)) }
        return PlanMatching.completedUnits(in: plan) { day in day > .today ? [] : trainingActivities(on: day) }
    }

    /// Hakt eine Einheit für ein Training an diesem Tag ab, siehe `StrengthSession.planTick`.
    func tickUnit(_ unitID: UUID, in planID: UUID, on day: DayKey) -> PlanTick? {
        var tick: PlanTick?
        update(\.plans, recompute: false) { tick = $0.tick(unitID, in: planID, on: day) }
        return tick
    }

    /// Von Hand abgehakt oder den Haken entfernt. Über ein Training geht es mit `tickUnit`.
    func setUnit(_ unitID: UUID, in planID: UUID, done: Bool) {
        update(\.plans, recompute: false) { plans in
            guard let p = plans.firstIndex(where: { $0.id == planID }) else { return }
            for w in plans[p].weeks.indices {
                for u in plans[p].weeks[w].indices where plans[p].weeks[w][u].id == unitID { plans[p].weeks[w][u].setDone(done) }
            }
        }
        // Von Hand entfernt: Auch das Training trägt den Haken nicht mehr, sonst nähme sein Löschen später einen neuen mit.
        let tick = PlanTick(planID: planID, unitID: unitID)
        if !done, data.sessions.contains(where: { $0.planTick == tick }) { update(\.sessions, recompute: false) { $0.forget(tick) } }
        if !done, data.manualWorkouts.contains(where: { $0.planTick == tick }) { update(\.manualWorkouts, recompute: false) { $0.forget(tick) } }
    }

    /// Sichert einen Plan. Wird er aktiv, pausiert der bisher aktive. Die Regeln dafür stehen im Rechenkern.
    /// Solange Apple Health liest und es noch keine Trainings gibt, wartet das Sichern, sonst gingen ihre Haken verloren.
    /// `before`: der Plan, wie ihn die Seite zeigte, als die Änderung begann, bei einem neuen `nil`. Hat absichtlich keinen Vorgabewert:
    /// Hält eine Seite einen älteren Stand fest, nähme sie sonst zurück, was inzwischen dazukam.
    func savePlan(_ plan: TrainingPlan, since before: TrainingPlan?) {
        whenTrainingsKnown(plan) { [self] in
            let completed = activePlan.map { completedUnits(in: $0) } ?? []
            tellMissingTicks { update(\.editable) { $0.save(plan, since: before, completed: completed) } }
        }
    }

    /// Sichert einen neuen Plan aus „Plan erstellen“ mit seinen Routinen in einem Zug. `isRunning`: Er läuft gleich, der bisher laufende pausiert.
    /// Erst danach ist der Zwischenstand weg. Endet die App vorher, steht er beim nächsten Mal noch da.
    func savePlan(_ build: PlanBuild, isRunning: Bool) {
        whenTrainingsKnown(build.plan) { [self] in
            // Wartet das Sichern, kann der Entwurf inzwischen verworfen sein. Dann startet er nicht mehr.
            guard data.planDraft.result?.plan.id == build.plan.id else { return }
            let completed = activePlan.map { completedUnits(in: $0) } ?? []
            tellMissingTicks { update(\.editable) { $0.save(build, isRunning: isRunning, completed: completed, on: day) } }
            update(\.planDraft, recompute: false) { if $0.result?.plan.id == build.plan.id { $0.finish() } }
        }
    }

    private func whenTrainingsKnown(_ plan: TrainingPlan, _ save: @escaping @MainActor () -> Void) {
        guard isReadingFirstValues else { save(); return }
        let ticket = cache.ticket
        waitingPlans.append(plan)
        Task {
            await actions.whenUnitsKnown { [self] in
                if let place = waitingPlans.firstIndex(of: plan) { waitingPlans.remove(at: place) }
                // Nach einem Wechsel der Daten gehört der Plan nicht mehr hierher.
                guard cache.isCurrent(ticket) else { return }
                save()
            }
        }
    }

    /// Wartet ein Sichern dieses Plans oder ein Start mit seinen Einheiten? Sonst ließe sich eine Vorlage zweimal starten, und der Plan stünde doppelt da.
    func isWaiting(_ plan: TrainingPlan) -> Bool { waitingPlans.contains { $0.id == plan.id || $0.isCopy(of: plan) } }

    /// Setzt einen pausierten oder beendeten Plan in dieser Woche fort.
    func resumePlan(_ plan: TrainingPlan) { savePlan(plan.resumed(on: .today), since: plan) }
}

/// Reine Regeln für Sätze und Blöcke, gemeinsam für laufendes Training und Routinen.
enum TrainingSets {
    /// Erledigte Sätze ohne Aufwärmen und Abkühlen.
    static func counted(_ blocks: [ExerciseBlock], exerciseID: String) -> [StrengthSet] {
        blocks.filter { $0.exerciseID == exerciseID }.flatMap(\.sets).filter { $0.done && $0.kind.countsAsWork }
    }
    /// Womit ein neuer Satz beginnt. Bei vorhandenen Sätzen zählt nur `StrengthSet.isTimed`: An der Tastatur lässt sich jede Übung umstellen.
    static func startsTimed(_ block: ExerciseBlock, _ exercise: Exercise?) -> Bool { block.sets.last?.isTimed ?? exercise?.isTimed ?? false }
    /// Beschriftung der Schritte über der Tastatur.
    static func stepText(_ field: SatzFeld, block: ExerciseBlock, weightStep: Double) -> String {
        if field.part == .weight { return TrainingText.weight(weightStep) }
        return block.sets.first { $0.id == field.setID }?.isTimed == true ? "5" : "1"
    }
}

extension Array where Element == ExerciseBlock {
    /// Verbindet eine Übung mit der nächsten zu einem Supersatz.
    mutating func linkWithNext(_ id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }), i + 1 < count else { return }
        let group = self[i].supersetGroup ?? self[i + 1].supersetGroup ?? ((compactMap(\.supersetGroup).max() ?? 0) + 1)
        let other = self[i + 1].supersetGroup
        for j in indices where j == i || j == i + 1 || (other != nil && self[j].supersetGroup == other) { self[j].supersetGroup = group }
        normalizeSupersets()
    }
    /// Mit der nächsten Übung. Die letzte verbindet sich mit der davor.
    mutating func linkWithNeighbour(_ id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        linkWithNext(i + 1 < count ? id : self[Swift.max(i - 1, 0)].id)
    }
    /// Trennt die Kette hinter einer Übung. Was davor und dahinter noch zusammenhängt, bleibt zusammen.
    mutating func separate(after id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }), i + 1 < count, let group = self[i].supersetGroup, self[i + 1].supersetGroup == group else { return }
        let new = (compactMap(\.supersetGroup).max() ?? 0) + 1
        for j in (i + 1)..<count where self[j].supersetGroup == group { self[j].supersetGroup = new }
        normalizeSupersets()
    }
    /// „Supersatz“ aus zwei Übungen, „Zirkel“ ab drei.
    func groupName(of block: ExerciseBlock) -> String? {
        guard let group = block.supersetGroup else { return nil }
        return filter { $0.supersetGroup == group }.count > 2 ? "Zirkel" : "Supersatz"
    }
    mutating func unlink(_ id: UUID) {
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        self[i].supersetGroup = nil
        normalizeSupersets()
    }
    mutating func shift(_ id: UUID, by offset: Int) {
        guard let i = firstIndex(where: { $0.id == id }), indices.contains(i + offset) else { return }
        swapAt(i, i + offset)
        normalizeSupersets()
    }
    mutating func removeBlock(_ id: UUID) { removeAll { $0.id == id }; normalizeSupersets() }

    mutating func setKind(_ kind: SetKind, of id: UUID) { for b in indices { if let s = self[b].sets.firstIndex(where: { $0.id == id }) { self[b].sets[s].kind = kind } } }

    mutating func addSet(to id: UUID, timed: Bool) {
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        let last = self[i].sets.last
        self[i].sets.append(StrengthSet(kind: last?.kind == .failure ? .failure : .work, weightKg: last?.weightKg ?? 0,
                                        reps: last?.reps ?? (timed ? 0 : 8), seconds: timed ? (last?.seconds ?? 30) : nil, restSeconds: last?.restSeconds))
    }

    /// Plus und Minus über der Tastatur.
    mutating func step(_ field: SatzFeld, up: Bool, weightStep: Double) {
        for b in indices {
            guard let s = self[b].sets.firstIndex(where: { $0.id == field.setID }) else { continue }
            let sign = up ? 1 : -1
            if field.part == .weight {
                self[b].sets[s].weightKg = Swift.min(Swift.max(self[b].sets[s].weightKg + Double(sign) * weightStep, 0), 999)
            } else if let seconds = self[b].sets[s].seconds {
                self[b].sets[s].seconds = Swift.min(Swift.max(seconds + sign * 5, 0), 3600)
            } else {
                self[b].sets[s].reps = Swift.min(Swift.max(self[b].sets[s].reps + sign, 0), 999)
            }
            return
        }
    }
    func block(containing setID: UUID) -> ExerciseBlock? { first { $0.sets.contains { $0.id == setID } } }
}

extension Array where Element == StrengthSet {
    /// Laufende Nummer ohne Aufwärmen und Abkühlen.
    func number(of set: StrengthSet) -> Int {
        (filter { $0.kind.countsAsWork }.firstIndex { $0.id == set.id } ?? 0) + 1
    }
    /// Name zum Vorlesen: „Satz 2“, „Aufwärmsatz 1“. Ohne die Art hießen der erste Aufwärmsatz und der erste Arbeitssatz gleich.
    func title(of set: StrengthSet) -> String {
        guard !set.kind.countsAsWork else { return "Satz \(number(of: set))" }
        return "\(set.kind.trainingName) \((filter { $0.kind == set.kind }.firstIndex { $0.id == set.id } ?? 0) + 1)"
    }
}

struct SatzFeld: Hashable {
    enum Part: Hashable { case weight, amount }
    var setID: UUID, part: Part
}

/// Verständliche Worte zu jeder Stufe der Anstrengung.
enum TrainingEffort {
    static let words = EffortWords.all
    static let details = [
        "Wie ein ruhiger Spaziergang.", "Du könntest nebenbei singen.", "Unterhalten geht ohne Mühe.", "Du atmest tiefer, sprichst aber in ganzen Sätzen.",
        "Sprechen geht, du merkst es aber deutlich.", "Nur noch kurze Sätze.", "Nur noch einzelne Wörter, du willst bald eine Pause.",
        "Reden geht kaum, lange hältst du das nicht.", "Kurz vor deiner Grenze.", "Mehr ging heute nicht.",
    ]
    /// Dasselbe nach einem Krafttraining.
    static let strengthDetails = [
        "Fast wie nichts getan.", "Da ging noch sehr viel.", "Mit viel Luft nach oben.", "Zügig, aber ohne Kampf.", "Anstrengend, aber gut zu schaffen.",
        "Schwer, aber im Griff.", "Am Ende wurde es richtig schwer.", "Viel mehr wäre nicht gegangen.", "Kurz vor deiner Grenze.", "Mehr ging heute nicht.",
    ]
    static func index(_ value: Double) -> Int { min(max(Int(value.rounded()), 1), 10) - 1 }
    static func word(_ value: Double) -> String { words[index(value)] }
    static func detail(_ value: Double) -> String { details[index(value)] }
    static func strengthDetail(_ value: Double) -> String { strengthDetails[index(value)] }
}

extension WorkoutKind {
    /// Farbe der Sportart, überall im Bereich gleich: Kraft orange, Bewegung grün.
    var trainingColor: Color { isStrength ? Theme.strength : Theme.accent }
    var trainingSymbol: String { self == .strength ? "figure.strengthtraining.traditional" : symbol }
}

extension View {
    /// Hintergrund jeder Seite des Bereichs: links olivgolden, rechts rotbraun. Mit `color` ein einzelner Ton.
    func trainingScreen(_ color: Color? = nil) -> some View { pageBackground(color ?? Theme.gold, trailing: color ?? Theme.alert, strength: color == nil ? 0.22 : 0.16) }
}
