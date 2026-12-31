import Foundation
import LichtstandKit

/// Woraus ein Auftrag für einen Plan entsteht. Gefüllt nur in `Fuellung.swift`, ohne Notizen, Rückblicke und geschützte Namen.
public struct PlanSource: Sendable, Equatable {
    let ageYears: Int?, sex: String?
    /// Beendete Krafttrainings.
    let sessions: [StrengthSession]
    let customExercises: [Exercise], routines: [Routine]
    init(ageYears: Int?, sex: String?, sessions: [StrengthSession], customExercises: [Exercise], routines: [Routine]) {
        self.ageYears = ageYears; self.sex = sex; self.sessions = sessions; self.customExercises = customExercises; self.routines = routines
    }
    /// `nil` auch bei einer eigenen Übung, deren Name etwas Geschütztes nennt.
    func exercise(_ id: String) -> Exercise? { ExerciseLibrary.find(id) ?? customExercises.first { $0.id == id } }
}

/// Was für einen Trainingsplan mit KI an Claude geht, und woran die App die Antwort misst. Nur diese Angaben: Ziel, Tage, Dauer, Ausrüstung,
/// Alter und Geschlecht, die letzten Trainings und beim Ändern der Wunsch und der ganze Entwurf
/// mit den Namen seiner Einheiten und Routinen. Keine Übersicht des Tages, keine Notizen, von früheren Trainings kein Titel. Kommt etwas dazu, gehört es in `SharedWithClaude.plan`.
public struct PlanOrder: Sendable, Equatable {
    /// So weit zurück reichen die Trainings, und so viele sind es höchstens.
    static let days = 42, mostSessions = 12

    let text: String
    /// `nil` beim Ändern: Dann darf der Wunsch auch Tage und Länge betreffen.
    let answers: PlanAnswers?
    let start: DayKey, today: DayKey
    let exercises: [Exercise]
    let goal: String, source: PlanSource

    /// Ein neuer Plan aus den vier Fragen. `nil`, solange eine offen ist.
    public init?(_ answers: PlanAnswers, from source: PlanSource, on today: DayKey) {
        guard answers.isComplete, let aim = answers.aim else { return nil }
        let recent = Self.recent(source.sessions, today)
        self.answers = answers; self.today = today; start = today.monday; goal = aim.title; self.source = source
        exercises = PlanExercises.allowed(for: answers, own: Self.used(in: recent.map(\.blocks), source))
        let gear = PlanAnswers.gear.filter(answers.gear.contains).map(Self.name)
        let lines = [
            "Erstelle einen Trainingsplan für mich.",
            "Ziel: \(aim.title) (\(aim.detail))",
            "Wochentage: \(answers.days.map(String.init).joined(separator: ", ")) (1 = Montag), jede Woche genau diese",
            "Dauer je Training: rund \(answers.minutes) Minuten",
            "Länge: \(answers.weeks) Wochen",
            "Ort: \(answers.place.title)",
            "Geräte: \(gear.isEmpty ? "keine" : gear.joined(separator: ", "))",
        ]
        text = Self.compose(lines, source, recent, exercises, start)
    }

    /// „Mit KI ändern“. `nil`, wenn der Wunsch leer ist oder etwas nennt, das auf dem iPhone bleibt.
    public init?(changing build: PlanBuild, wish: String, gear: Set<Equipment>?, from source: PlanSource, on today: DayKey) {
        let clean = wish.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !Self.staysHere(clean), let wish = Format.outgoing(clean, max: PlanDraft.longestWish) else { return nil }
        let recent = Self.recent(source.sessions, today)
        let ids = Set(build.plan.trainingUnits.compactMap(\.routineID))
        let routines = ids.compactMap { build.routine($0, saved: source.routines) }
        let inPlan = Self.used(in: routines.map(\.blocks), source), owned: Set<Equipment> = (gear ?? Set(inPlan.map { $0.equipment })).union(PlanExercises.named(in: clean))
        let hasBar = owned.contains(.machine) || owned.contains(.cable) || inPlan.contains { PlanExercises.gymOnly.contains($0.id) }
        let known: [Exercise] = PlanExercises.allowed(gear: owned, hasBar: hasBar, own: Self.used(in: recent.map(\.blocks), source))
        let names = Set(known.map { $0.id })
        answers = nil; self.today = today; start = today.monday; goal = build.plan.goal; self.source = source
        exercises = known + inPlan.filter { !names.contains($0.id) }
        var lines = ["Ändere meinen Trainingsplan nach diesem Wunsch: \(wish)", "Alles andere bleibt so nah wie möglich am Entwurf. Lege den ganzen Plan neu an, auch was gleich bleibt.", "", "Entwurf:"]
        lines += Self.describe(build, source)
        text = Self.compose(lines, source, recent, exercises, start)
    }

    /// Ob ein getippter Wunsch auf dem iPhone bleibt. Dieselben Wörter wie bei Namen, Gedächtnis und Aufgaben eines Check-ins.
    public static func staysHere(_ wish: String) -> Bool { PrivateWords.hide(text: wish) || QuestionTopic.sentences(wish).contains(where: PrivateWords.hide(sentence:)) }

    // MARK: Text

    private static func compose(_ lines: [String], _ source: PlanSource, _ recent: [StrengthSession], _ exercises: [Exercise], _ start: DayKey) -> String {
        var person: [String] = []
        if let age = source.ageYears { person.append("\(age) Jahre") }
        if let sex = source.sex { person.append(sex) }
        var all = lines
        if !person.isEmpty { all += ["", "Person: \(person.joined(separator: ", "))"] }
        all += ["", recent.isEmpty ? "Krafttrainings der letzten Wochen: keine" : "Krafttrainings der letzten Wochen, das neueste zuerst:"]
        for session in recent { all.append("- \(DayKey(session.start)): \(session.blocks.compactMap { done($0, source) }.joined(separator: "; "))") }
        all += ["", "Nur diese Übungen gehen, mit genau diesen Kennungen:"]
        for exercise in exercises { all.append("\(exercise.id): \(name(exercise))\(exercise.isTimed ? " (nach Zeit, seconds statt reps)" : "")") }
        all += [
            "", "So gehst du vor:",
            "1. Lege jede verschiedene Trainingseinheit mit save_routine an, höchstens drei je Antwort. Kurze deutsche Namen, ohne weight_kg: Gewichte setzt die App.",
            "2. Lege danach den Plan mit create_plan an: start \(start), jede Krafteinheit mit ihrer routine_id, title wie die Routine, gleiche Wochen mit repeat.",
            "Ein Satz dauert rund 40 Sekunden, dazu kommen die Pausen und eine Minute je Übung.",
            "Frag nicht nach, suche nichts und schreibe keinen Text dazu. Ich sehe den Plan danach als Entwurf.",
        ]
        return all.joined(separator: "\n")
    }

    private static func recent(_ sessions: [StrengthSession], _ today: DayKey) -> [StrengthSession] {
        let from = today.adding(-days)
        let found = sessions.filter { $0.end != nil && DayKey($0.start) >= from && $0.blocks.contains { !work($0).isEmpty } }
        return Array(found.sorted { $0.start > $1.start }.prefix(mostSessions))
    }
    private static func work(_ block: ExerciseBlock) -> [StrengthSet] { block.sets.filter { $0.done && $0.kind.countsAsWork } }

    /// Jede Übung einmal, in fester Reihenfolge.
    private static func used(in lists: [[ExerciseBlock]], _ source: PlanSource) -> [Exercise] {
        let ids = Set(lists.flatMap { $0 }.map(\.exerciseID))
        return ids.sorted().compactMap { source.exercise($0) }
    }
    private static func name(_ exercise: Exercise) -> String { Format.outgoing(exercise.name.replacingOccurrences(of: "\n", with: " ")) ?? "eigene Übung" }

    private static func name(_ gear: Equipment) -> String {
        switch gear {
        case .barbell: "Langhantel"
        case .dumbbell: "Kurzhanteln"
        case .machine: "Maschinen"
        case .cable: "Kabelzug"
        case .kettlebell: "Kettlebell"
        case .band: "Bänder"
        default: gear.rawValue
        }
    }

    /// „Bankdrücken 8×60 kg, 8×60 kg“. Nur, was gemacht ist.
    private static func done(_ block: ExerciseBlock, _ source: PlanSource) -> String? {
        guard let exercise = source.exercise(block.exerciseID) else { return nil }
        let sets = work(block).map(amount)
        return sets.isEmpty ? nil : "\(name(exercise)) \(sets.joined(separator: ", "))"
    }
    private static func amount(_ set: StrengthSet) -> String {
        let count = set.isTimed ? "\(set.seconds ?? 0) s" : "\(set.reps)"
        return set.weightKg > 0 ? "\(count)×\(Format.number(set.weightKg)) kg" : count
    }

    /// Jede verschiedene Woche einmal, danach die Routinen darin. Selbst vergebene Namen nur, wenn sie hinausdürfen.
    private static func describe(_ build: PlanBuild, _ source: PlanSource) -> [String] {
        var lines = ["Länge: \(build.plan.weeks.count) Wochen"], shown: [UUID] = []
        if !build.plan.goal.isEmpty, let goal = Format.outgoing(build.plan.goal.shareable.replacingOccurrences(of: "\n", with: " ")) { lines.insert("Ziel: \(goal)", at: 0) }
        for week in build.plan.weeks.indices {
            if let twin = build.twin(of: week) { lines.append("Woche \(week + 1): wie Woche \(twin + 1)"); continue }
            let units = build.plan.weeks[week].map { unit -> String in
                if let id = unit.routineID, !shown.contains(id) { shown.append(id) }
                let title = Format.outgoing(unit.title.shareable) ?? unit.kind.name
                return "Tag \(unit.weekday) „\(title)“ (\(unit.kind.rawValue), \(unit.targetMinutes) min)"
            }
            lines.append("Woche \(week + 1): \(units.isEmpty ? "frei" : units.joined(separator: ", "))")
        }
        for id in shown {
            guard let routine = build.routine(id, saved: source.routines)?.shareable else { continue }
            let blocks = routine.blocks.compactMap { block -> String? in
                guard let exercise = source.exercise(block.exerciseID), let first = block.workSets.first else { return nil }
                return "\(exercise.id) \(block.workSets.count)×\(first.isTimed ? "\(first.seconds ?? 0) s" : "\(first.reps)"), Pause \(block.restSeconds) s"
            }
            lines.append("Routine „\(Format.outgoing(routine.name.shareable) ?? "Training")“: \(blocks.joined(separator: "; "))")
        }
        return lines
    }
}
