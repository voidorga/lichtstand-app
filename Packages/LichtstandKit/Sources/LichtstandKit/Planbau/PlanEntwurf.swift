import Foundation

/// Ein Plan, der noch nicht gestartet ist, mit seinen eigenen Routinen. In die Listen kommt beides erst mit „Plan starten“ oder „Behalten“.
public struct PlanBuild: Codable, Sendable, Equatable {
    public var plan: TrainingPlan
    /// Nur, was mit diesem Entwurf entstanden ist. Einheiten können auch gesicherte Routinen nennen.
    public var routines: [Routine]
    /// Wie eine gesicherte Routine aussah, bevor sie in diesem Entwurf geändert wurde. Ihre Liste ändert sich erst mit dem Plan.
    private(set) var originals: [Routine]?
    public init(plan: TrainingPlan, routines: [Routine] = []) { self.plan = plan; self.routines = routines }

    /// Leerer Plan zum Selbstbauen.
    public static func empty(weeks: Int = 8, start: DayKey) -> PlanBuild {
        PlanBuild(plan: TrainingPlan(name: "", start: start.monday, weeks: Array(repeating: [], count: weeks)))
    }

    /// Verteilt Routinen der Reihe nach auf die Tage. Gibt es weniger Routinen als Tage, geht es in der nächsten Woche dort weiter, wo die letzte aufhörte.
    public static func make(name: String, goal: String, days: [Int], weeks: Int, routines: [Routine], start: DayKey) -> PlanBuild {
        guard !routines.isEmpty else { return .empty(weeks: weeks, start: start) }
        let content = (0..<weeks).map { week in
            days.enumerated().map { index, day in PlannedWorkout(for: routines[(week * days.count + index) % routines.count], weekday: day) }
        }
        return PlanBuild(plan: TrainingPlan(name: name, goal: goal, start: start.monday, weeks: content), routines: routines)
    }

    /// Entwurf geht vor: Eine Routine, die hier geändert wurde, gilt für die Vorschau so, wie sie hier steht.
    public func routine(_ id: UUID?, saved: [Routine]) -> Routine? {
        guard let id else { return nil }
        return routines.first { $0.id == id } ?? saved.first { $0.id == id }
    }

    /// Es gibt ein Training darin.
    public var hasUnits: Bool { plan.weeks.contains { !$0.isEmpty } }
    /// Es steht schon etwas da, das beim Verwerfen verloren ginge.
    public var isTouched: Bool { hasUnits || !routines.isEmpty || !plan.name.isEmpty }
}

public extension PlannedWorkout {
    /// Einheit für eine Routine. Titel und Dauer kommen von ihr.
    init(for routine: Routine, weekday: Int) {
        self.init(weekday: weekday, title: routine.name, kind: .strength, routineID: routine.id, targetMinutes: routine.roughMinutes ?? 60)
        textsFromAI = routine.textsFromAI
    }
}

public extension Routine {
    /// Geschätzte Dauer auf fünf Minuten genau: je Satz seine Zeit oder 40 Sekunden, dazu die Pausen und eine Minute je Übung zum Aufbauen.
    var roughMinutes: Int? {
        let ids: [UUID] = blocks.flatMap(\.sets).map(\.id)
        guard let last = ids.last else { return nil }
        let session = StrengthSession(title: "", blocks: blocks)
        var seconds = Double(blocks.count) * 60
        for block in blocks {
            for set in block.sets {
                seconds += Double(set.seconds ?? 40)
                if set.id != last, session.expectsRest(after: set.id) { seconds += Double(block.rest(after: set)) }
            }
        }
        return max(5, Int((seconds / 300).rounded()) * 5)
    }
}

// MARK: Bearbeiten

public extension PlanBuild {
    /// Was eine Einheit ausmacht, ohne ihre Kennung.
    private struct Slot: Hashable { let weekday: Int, title: String, kind: WorkoutKind, routineID: UUID?, minutes: Int }
    private func slots(_ week: Int) -> [Slot] {
        plan.weeks[week].map { Slot(weekday: $0.weekday, title: $0.title, kind: $0.kind, routineID: $0.routineID, minutes: $0.targetMinutes) }
    }
    /// Die erste Woche, die genauso aussieht. `nil`: Diese ist neu.
    func twin(of week: Int) -> Int? {
        guard plan.weeks.indices.contains(week) else { return nil }
        let own = slots(week)
        return (0..<week).first { slots($0) == own }
    }
    /// Jede Woche sieht aus wie die erste. Dann ändert „Deine Woche“ alle zusammen.
    var isUniform: Bool { plan.weeks.indices.dropFirst().allSatisfy { twin(of: $0) == 0 } }

    /// Ändert die Einheiten eines Tages. `week` leer: in allen Wochen. Jede Woche bekommt eigene Kennungen.
    mutating func set(_ units: [PlannedWorkout], weekday: Int, week: Int?) {
        for index in plan.weeks.indices where week == nil || week == index {
            plan.weeks[index].removeAll { $0.weekday == weekday }
            plan.weeks[index] += units.map { unit in
                var copy = unit.openCopy
                copy.weekday = weekday
                return copy
            }
            plan.weeks[index].sort { $0.weekday < $1.weekday }
        }
        dropUnusedRoutines()
    }

    /// Alle Wochen sehen danach aus wie diese.
    mutating func repeatWeek(_ week: Int) {
        guard plan.weeks.indices.contains(week) else { return }
        let units = plan.weeks[week]
        for index in plan.weeks.indices where index != week { plan.weeks[index] = units.map(\.openCopy) }
        dropUnusedRoutines()
    }

    /// Länger wird ein Plan mit seinem eigenen Muster: Wechseln sich zwei Wochen ab, tun es auch die neuen.
    mutating func setLength(_ count: Int) {
        let count = min(max(count, 1), TrainingPlan.mostWeeks)
        if count < plan.weeks.count { plan.weeks.removeLast(plan.weeks.count - count) }
        guard !plan.weeks.isEmpty else { plan.weeks = Array(repeating: [], count: count); return }
        let known = plan.weeks.count, period = self.period
        for index in known..<max(known, count) { plan.weeks.append(plan.weeks[index - period].map(\.openCopy)) }
        dropUnusedRoutines()
    }
    /// Nach so vielen Wochen beginnt das Muster von vorn. Gibt es keines, gilt die letzte Woche.
    private var period: Int {
        let all = plan.weeks.indices.map(slots)
        return (1..<max(all.count, 2)).first { step in all.count >= step * 2 && all.indices.dropFirst(step).allSatisfy { all[$0] == all[$0 - step] } } ?? 1
    }

    /// Übernimmt eine geänderte Routine. Hieß eine Einheit wie sie, heißt sie weiter so, und die Dauer passt wieder.
    /// `saved`: wie sie in der Liste der eigenen steht. Dort ändert sie sich erst, wenn der Plan gesichert wird, „Verwerfen“ nimmt es also mit zurück.
    mutating func update(_ routine: Routine, was saved: Routine? = nil) {
        let old = routines.first { $0.id == routine.id } ?? saved
        if let index = routines.firstIndex(where: { $0.id == routine.id }) { routines[index] = routine } else {
            routines.append(routine)
            if let saved { originals = (originals ?? []) + [saved] }
        }
        for week in plan.weeks.indices {
            for unit in plan.weeks[week].indices where plan.weeks[week][unit].routineID == routine.id {
                if let old, plan.weeks[week][unit].title == old.name { plan.weeks[week][unit].title = routine.name; plan.weeks[week][unit].textsFromAI = routine.textsFromAI }
                if let minutes = routine.roughMinutes { plan.weeks[week][unit].targetMinutes = minutes }
            }
        }
    }
    /// Ändert eine einzelne Einheit. Ihr Tag darf ein anderer sein. `nil`: Sie fällt weg.
    mutating func replace(_ id: UUID, with unit: PlannedWorkout?) {
        for week in plan.weeks.indices {
            guard let index = plan.weeks[week].firstIndex(where: { $0.id == id }) else { continue }
            if var unit { unit.id = id; plan.weeks[week][index] = unit } else { plan.weeks[week].remove(at: index) }
            plan.weeks[week].sort { $0.weekday < $1.weekday }
        }
        dropUnusedRoutines()
    }

    /// So lange dauert ein Training im Schnitt, auf fünf Minuten genau. `nil` ohne Training.
    var usualMinutes: Int? {
        let all = plan.trainingUnits.map(\.targetMinutes)
        return all.isEmpty ? nil : max(5, Int((Double(all.reduce(0, +)) / Double(all.count) / 5).rounded()) * 5)
    }

    private mutating func dropUnusedRoutines() {
        let used = Set(plan.trainingUnits.compactMap(\.routineID))
        routines.removeAll { !used.contains($0.id) }
        originals?.removeAll { !used.contains($0.id) }
    }
}

// MARK: Gewichte

public extension PlanBuild {
    /// Gewichte aus den eigenen letzten Trainings. Nur, wenn damit zuletzt mindestens so viele Wiederholungen gingen, wie geplant sind. Sonst bleibt das Feld leer:
    /// Die App rät keines, und was jemand anderes hineingeschrieben hat, zählt nicht.
    mutating func fillWeights(from sessions: [StrengthSession]) {
        for r in routines.indices {
            for b in routines[r].blocks.indices {
                let last = StrengthMath.progress(for: routines[r].blocks[b].exerciseID, in: sessions).lastSets.filter { $0.kind.countsAsWork && $0.weightKg > 0 }
                for s in routines[r].blocks[b].sets.indices {
                    let set = routines[r].blocks[b].sets[s]
                    let fits = last.filter { set.isTimed ? ($0.seconds ?? 0) >= (set.seconds ?? 0) && $0.isTimed : !$0.isTimed && $0.reps >= set.reps }
                    routines[r].blocks[b].sets[s].weightKg = set.kind.countsAsWork ? fits.map(\.weightKg).max() ?? 0 : 0
                }
            }
        }
    }
}

// MARK: Beginn

public extension TrainingPlan {
    /// Derselbe Entwurf ab einem Tag. Ein Plan beginnt immer an einem Montag: Mitten in der Woche fehlen in Woche 1 die Trainings davor.
    /// Bliebe darin keines übrig, beginnt er am Montag danach mit einer vollen Woche.
    func beginning(on day: DayKey) -> TrainingPlan {
        var next = self
        next.start = day.monday
        guard day != day.monday, let first = weeks.first else { return next }
        let left = first.filter { $0.weekday >= day.weekday }
        if left.isEmpty { next.start = day.monday.adding(7) } else { next.weeks[0] = left }
        return next
    }
    /// Woche 1 hat ab diesem Tag alle ihre Trainings.
    func beginsFull(on day: DayKey) -> Bool { beginning(on: day).weeks.first?.count == weeks.first?.count }
    /// Der Tag des ersten Trainings.
    var firstTraining: DayKey? { unitsByDay.keys.min() }
}

public extension EditableData {
    /// Sichert einen Entwurf mit seinen Routinen in einem Zug, auf Wunsch gleich als laufenden Plan. Gibt es eine Routine schon mit demselben Inhalt, benutzt er die,
    /// sonst stünde nach jedem neuen Plan dieselbe noch einmal in der Liste.
    mutating func save(_ build: PlanBuild, isRunning: Bool, completed: Set<UUID>, on today: DayKey = .today) {
        var plan = build.plan, known: [UUID: UUID] = [:]
        plan.status = isRunning ? .active : .draft
        for routine in build.routines {
            if let index = routines.firstIndex(where: { $0.id == routine.id }) {
                // Schon gesichert: Nur, was im Entwurf geändert wurde, kommt dazu. Hat sie sich seitdem auch in der Liste geändert, bleibt die dort, und der Plan bekommt seine eigene.
                guard let before = build.originals?.first(where: { $0.id == routine.id }), !routines[index].hasSameContent(as: routine) else { continue }
                if routines[index].hasSameContent(as: before) { routines[index].takeContent(of: routine) } else {
                    var own = routine
                    own.id = UUID(); known[routine.id] = own.id; routines.append(own)
                }
                continue
            }
            if let same = routines.first(where: { $0.hasSameContent(as: routine) }) { known[routine.id] = same.id } else { routines.append(routine) }
        }
        for week in plan.weeks.indices {
            for unit in plan.weeks[week].indices {
                if let id = plan.weeks[week][unit].routineID, let new = known[id] { plan.weeks[week][unit].routineID = new }
            }
        }
        save(plan, completed: completed, on: today)
    }
}

extension Routine {
    /// Gleich bis auf die Kennungen. Verglichen wird nur, was hier steht: Wie eine Routine einsortiert ist, macht sie nicht zu einer anderen.
    func hasSameContent(as other: Routine) -> Bool { name == other.name && note == other.note && blocksWithoutIDs == other.blocksWithoutIDs }
    private var blocksWithoutIDs: [ExerciseBlock] {
        let none = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
        var copy = blocks
        for b in copy.indices {
            copy[b].id = none
            for s in copy[b].sets.indices { copy[b].sets[s].id = none }
        }
        return copy
    }
    /// Übernimmt Name, Übungen und Notiz, der Rest bleibt.
    mutating func takeContent(of other: Routine) { name = other.name; note = other.note; blocks = other.blocks; textsFromAI = other.textsFromAI }
}

// MARK: Zwischenstand

/// Wo jemand beim Erstellen eines Plans steht. Übersteht Schließen, einen Fehler und den Neustart.
/// Geht an keinen Assistenten, keinen Server und kein Widget. An Claude geht nur, was daraus als `PlanOrder` entsteht.
public struct PlanDraft: Codable, Sendable, Equatable {
    public enum Way: String, Codable, Sendable { case assistant, template, own }

    public var answers = PlanAnswers()
    /// Was unter „Selbst bauen“ entsteht.
    public var own: PlanBuild?
    /// Was die Vorschau zeigt, und wie es entstanden ist.
    public var result: PlanBuild?
    public var way: Way?
    /// Getippter Wunsch unter „Mit KI ändern“.
    public var wish = ""
    /// An einer Vorlage hat jemand etwas geändert. Unverändert geht beim Verwerfen nichts verloren.
    public private(set) var isChanged = false
    public init() {}

    /// Ältere und neuere Fassungen bleiben lesbar.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), losses = decoder.losses
        answers = c.lenient(.answers, losses) ?? PlanAnswers()
        own = c.lenient(.own, losses); result = c.lenient(.result, losses); way = c.lenient(.way, losses)
        wish = c.lenient(.wish, losses) ?? ""; isChanged = c.lenient(.isChanged, losses) ?? false
    }

    public static let longestWish = 300

    public mutating func show(_ build: PlanBuild, from way: Way) { result = build; self.way = way; wish = ""; isChanged = false }
    /// Ändert, was die Vorschau zeigt. Unter „Selbst bauen“ steht danach dasselbe.
    public mutating func change(_ edit: (inout PlanBuild) -> Void) {
        guard var build = result else { return }
        edit(&build)
        guard build != result else { return }
        result = build; isChanged = true
        if way == .own { own = build }
    }
    /// Ändert den eigenen Bau. Zeigt die Vorschau ihn schon, ändert sie sich mit, sonst startete später der alte Stand.
    public mutating func changeOwn(start: DayKey, _ edit: (inout PlanBuild) -> Void) {
        if way == .own, result != nil { change(edit); return }
        var build = own ?? .empty(start: start)
        edit(&build)
        own = build
    }
    /// Übernimmt einen Vorschlag zu „Mit KI ändern“.
    public mutating func adopt(_ build: PlanBuild) { change { $0 = build }; wish = "" }

    /// Gestartet, behalten oder verworfen. Die Antworten bleiben für das nächste Mal, der Bau verschwindet nur, wenn er es war.
    public mutating func finish() {
        if way == .own { own = nil }
        result = nil; way = nil; wish = ""; isChanged = false
    }
}
