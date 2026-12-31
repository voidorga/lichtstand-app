import Foundation

public enum Muscle: String, Codable, Sendable, CaseIterable, Identifiable {
    case chest, upperBack, lats, lowerBack, shoulders, biceps, triceps, forearms, abs, obliques, glutes, quads, hamstrings, adductors, calves
    public var id: String { rawValue }
}

public enum Equipment: String, Codable, Sendable, CaseIterable { case barbell, dumbbell, machine, cable, bodyweight, kettlebell, band, other }

public struct Exercise: Codable, Sendable, Identifiable, Hashable {
    public var id: String                    // stabil, z. B. "barbell-back-squat"
    public var name: String
    public var primary: [Muscle], secondary: [Muscle]
    public var equipment: Equipment
    public var isTimed: Bool                 // Halteübung: Sekunden statt Wiederholungen
    public var hint: String                  // eigene Ausführungshilfe, 1–2 Sätze
    /// Zählt nur Wiederholungen, ein Gewicht steht dann nirgends. Gibt es nur bei eigenen Übungen.
    public var countsRepsOnly: Bool?
    public init(id: String, name: String, primary: [Muscle], secondary: [Muscle] = [], equipment: Equipment, isTimed: Bool = false, hint: String = "") {
        self.id = id; self.name = name; self.primary = primary; self.secondary = secondary
        self.equipment = equipment; self.isTimed = isTimed; self.hint = hint
    }
}

public enum SetKind: String, Codable, Sendable, CaseIterable {
    case warmup, work, drop, failure, cooldown

    /// Zählt als Arbeitssatz, also für Volumen, Bestwerte, Muskeln und Belastung. Die einzige Stelle, die das entscheidet.
    public var countsAsWork: Bool {
        switch self {
        case .work, .drop, .failure: true
        case .warmup, .cooldown: false
        }
    }

    /// Eine Satzart aus einer neueren Fassung wird zum Arbeitssatz. Sonst wäre ihretwegen die ganze Datei unlesbar.
    public init(from decoder: Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        if let kind = SetKind(rawValue: name) { self = kind } else { self = .work; decoder.losses?.count += 1 }
    }
}

public struct StrengthSet: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, kind: SetKind, weightKg: Double, reps: Int, seconds: Int?
    /// Außerhalb des Pakets nicht zu setzen: Abgehakt wird mit `StrengthSession.finishSet`, dort stehen Zeiten, Pause und nächster Schritt.
    public internal(set) var done: Bool
    /// Eigene Pause nach diesem Satz. Leer: die der Übung.
    public var restSeconds: Int?
    /// Wann der erledigte Satz begann und endete. Der Beginn fehlt, wenn er nur abgehakt wurde, in älteren Dateien fehlt beides.
    public internal(set) var startedAt: Date?
    public internal(set) var finishedAt: Date?
    public init(id: UUID = UUID(), kind: SetKind = .work, weightKg: Double = 0, reps: Int = 0, seconds: Int? = nil, done: Bool = false, restSeconds: Int? = nil) {
        self.id = id; self.kind = kind; self.weightKg = weightKg; self.reps = reps; self.seconds = seconds; self.done = done; self.restSeconds = restSeconds
    }

    /// Neuer offener Satz mit denselben Vorgaben, auch der eigenen Pause.
    public var fresh: StrengthSet { StrengthSet(kind: kind, weightKg: weightKg, reps: reps, seconds: seconds, restSeconds: restSeconds) }
    /// Zählt dieser Satz nach Zeit? Das sagt der Satz selbst: Jede Übung lässt sich an der Tastatur auf Dauer umstellen und zurück.
    public var isTimed: Bool { seconds != nil }

    var withoutTimes: StrengthSet { var copy = self; copy.startedAt = nil; copy.finishedAt = nil; return copy }
    /// Wieder offen, ohne die alten Zeiten.
    mutating func reopen() { done = false; startedAt = nil; finishedAt = nil }
}

public struct ExerciseBlock: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, exerciseID: String, sets: [StrengthSet], restSeconds: Int, note: String
    /// Blöcke mit gleicher Nummer bilden einen Supersatz.
    public var supersetGroup: Int?
    /// Wann die Person in der Routine zwischen Wiederholungen und Dauer umgestellt hat. Danach zählt die Vorlage, nicht das letzte Mal. Fehlt in älteren Dateien.
    public var countingSetAt: Date?
    public init(id: UUID = UUID(), exerciseID: String, sets: [StrengthSet], restSeconds: Int = 120, note: String = "", supersetGroup: Int? = nil) {
        self.id = id; self.exerciseID = exerciseID; self.sets = sets; self.restSeconds = restSeconds; self.note = note; self.supersetGroup = supersetGroup
    }
    /// Pause nach einem Satz dieser Übung.
    public func rest(after set: StrengthSet) -> Int { set.restSeconds ?? restSeconds }
    /// Ohne Gewicht an den offenen Sätzen, wenn die Übung nur Wiederholungen zählt. Es stünde dort nirgends und zählte trotzdem mit.
    public func fitted(to exercise: Exercise?) -> ExerciseBlock {
        guard exercise?.countsRepsOnly == true else { return self }
        var copy = self
        for i in copy.sets.indices where !copy.sets[i].done { copy.sets[i].weightKg = 0 }
        return copy
    }
}

public struct Routine: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, name: String, blocks: [ExerciseBlock], note: String
    public var textsFromAI: [String]?
    /// Eigener Name der Kategorie, unter der die Routine in der Liste steht. Bleibt wie die Notiz auf dem iPhone.
    public var routineCategory: String?
    /// Steht in der Liste ganz oben. Fehlt in älteren Dateien.
    public var isPinned: Bool?
    public init(id: UUID = UUID(), name: String, blocks: [ExerciseBlock] = [], note: String = "") { self.id = id; self.name = name; self.blocks = blocks; self.note = note }
}

public struct StrengthSession: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, routineID: UUID?, title: String, start: Date, end: Date?, effort: Double?, note: String
    /// Mit einem Satz geht auch, was an ihm hing: ein begonnener Satz oder die Pause danach.
    public var blocks: [ExerciseBlock] { didSet { settle() } }
    public var textsFromAI: [String]?
    /// Rückblick der Person auf das Training. Bleibt wie jede Notiz und jede Satzzeit auf dem iPhone.
    public var reflection: String?
    /// Wann das Training angehalten war, der Reihe nach. Nur die letzte Unterbrechung darf noch offen sein.
    public internal(set) var interruptions: [TrainingInterruption]?
    /// Was gerade läuft. Fehlt nach dem Ende. Geändert wird es nur in `Satzablauf.swift`.
    public internal(set) var live: LiveTraining?
    /// Die Planeinheit, die dieses Training abgehakt hat. Fehlt, wenn sie es schon war. Wer das Training löscht, nimmt nur diesen Haken zurück.
    public var planTick: PlanTick?
    /// Ob die Uhr dieses Training in Apple Health eingetragen hat. `false`: Sie hat es noch nicht bestätigt. Fehlt, wenn das iPhone es einträgt.
    public internal(set) var watchEntry: Bool?
    /// Was die Person nach dem Ende am iPhone geändert hat. Ab dann zählt nur dieser Stand, die Uhr ergänzt nichts mehr.
    public internal(set) var edited: TrainingEdit?
    public init(id: UUID = UUID(), routineID: UUID? = nil, title: String, start: Date = Date(), end: Date? = nil, blocks: [ExerciseBlock] = [], effort: Double? = nil, note: String = "", live: LiveTraining? = nil) {
        self.id = id; self.routineID = routineID; self.title = title; self.start = start; self.end = end; self.blocks = blocks; self.effort = effort; self.note = note; self.live = live
    }
    /// Was gerade läuft und wann angehalten war, ist weniger wert als das Training: Kennt diese Fassung davon etwas nicht, fehlt nur das,
    /// und die alte Datei bleibt als Kopie. Ein neues Feld gehört auch hierher, sonst schlägt `jedesFeldUeberstehtDieDatei` an.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), losses = decoder.losses
        id = try c.decode(UUID.self, forKey: .id); routineID = try c.decodeIfPresent(UUID.self, forKey: .routineID); title = try c.decode(String.self, forKey: .title)
        start = try c.decode(Date.self, forKey: .start); end = try c.decodeIfPresent(Date.self, forKey: .end)
        blocks = try c.decode([ExerciseBlock].self, forKey: .blocks); effort = try c.decodeIfPresent(Double.self, forKey: .effort); note = try c.decode(String.self, forKey: .note)
        textsFromAI = try c.decodeIfPresent([String].self, forKey: .textsFromAI); reflection = try c.decodeIfPresent(String.self, forKey: .reflection)
        let parts: [Lenient<TrainingInterruption>] = c.lenient(.interruptions, losses) ?? [], known: [TrainingInterruption] = parts.compactMap(\.value)
        interruptions = known.isEmpty ? nil : known
        live = c.lenient(.live, losses); planTick = c.lenient(.planTick, losses)
        watchEntry = c.lenient(.watchEntry, losses); edited = c.lenient(.edited, losses)
    }
    /// Bewegte Last aller erledigten Arbeitssätze in kg (ohne Aufwärmen und Abkühlen).
    public var volumeKg: Double {
        blocks.flatMap(\.sets).filter { $0.done && $0.kind.countsAsWork }.reduce(0) { $0 + $1.weightKg * Double($1.reps) }
    }
    /// Erledigte Arbeitssätze.
    public var workingSets: Int { blocks.reduce(0) { $0 + $1.sets.filter { $0.done && $0.kind.countsAsWork }.count } }
}

/// Eine Änderung an einem beendeten Training.
public enum TrainingEdit: String, Codable, Sendable {
    /// Nur Sätze und Notizen, die liegen in Lichtstand.
    case content
    /// Auch Name, Tag oder Zeit, die stehen im Eintrag in Apple Health.
    case moved
}

public struct PlannedWorkout: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID, weekday: Int /* 1 = Montag … 7 = Sonntag */, title: String, kind: WorkoutKind, routineID: UUID?, targetMinutes: Int, isDone: Bool
    public var textsFromAI: [String]?
    /// Bewusst ausgelassen. Ein Training desselben Tages geht vor. `nil` auch in älteren Dateien.
    public var isSkipped: Bool?
    /// Der Tag, an dem sie erledigt wurde, wenn er nicht der geplante ist: Sie wurde vorgezogen, nachgeholt oder ihre Woche danach verschoben.
    public var doneOn: DayKey?
    public init(id: UUID = UUID(), weekday: Int, title: String, kind: WorkoutKind, routineID: UUID? = nil, targetMinutes: Int = 60, isDone: Bool = false) {
        self.id = id; self.weekday = weekday; self.title = title; self.kind = kind; self.routineID = routineID; self.targetMinutes = targetMinutes; self.isDone = isDone
    }
}

/// Welcher Haken in welchem Plan.
public struct PlanTick: Codable, Sendable, Hashable {
    public let planID: UUID, unitID: UUID
    public init(planID: UUID, unitID: UUID) { self.planID = planID; self.unitID = unitID }
}

/// Ein Training, das eine Planeinheit abgehakt haben kann: ein Krafttraining mit Sätzen oder ein nachgetragenes ohne. Beide gehen durch dieselben Wege.
public protocol PlanTicking {
    var id: UUID { get }
    var start: Date { get }
    var planTick: PlanTick? { get set }
    var isOver: Bool { get }
}
extension StrengthSession: PlanTicking { public var isOver: Bool { end != nil } }
extension Workout: PlanTicking { public var isOver: Bool { true } }

public extension [TrainingPlan] {
    /// Hakt eine Einheit über ein Training an diesem Tag ab. `nil`, wenn es sie nicht gibt oder sie es schon war: Dann gehört der Haken jemand anderem
    /// und behält seinen Tag. Sonst stünde er nach dem Löschen dieses Trainings an einem Tag ohne Training.
    mutating func tick(_ unitID: UUID, in planID: UUID, on day: DayKey) -> PlanTick? {
        guard let p = firstIndex(where: { $0.id == planID }), let unit = self[p].weeks.joined().first(where: { $0.id == unitID }), !unit.isDone else { return nil }
        self[p].complete(unitID, on: day)
        return PlanTick(planID: planID, unitID: unitID)
    }
    /// Nimmt den Haken eines gelöschten Trainings zurück. Hat ein anderes gesichertes dieselbe Einheit abgehakt, bleibt er und bekommt dessen Tag:
    /// So etwa, wenn jemand den ersten Haken von Hand entfernt und die Einheit noch einmal trainiert hat.
    mutating func untick(_ deleted: any PlanTicking, among trainings: [any PlanTicking]) {
        guard let tick = deleted.planTick else { return }
        guard let other = trainings.filter({ $0.id != deleted.id && $0.isOver && $0.planTick == tick }).max(by: { $0.start < $1.start }) else { untick(tick); return }
        guard let p = firstIndex(where: { $0.id == tick.planID }), self[p].weeks.joined().contains(where: { $0.id == tick.unitID && $0.isDone }) else { return }
        self[p].complete(tick.unitID, on: DayKey(other.start))
    }
    internal mutating func untick(_ tick: PlanTick) {
        guard let p = firstIndex(where: { $0.id == tick.planID }) else { return }
        for w in self[p].weeks.indices { for u in self[p].weeks[w].indices where self[p].weeks[w][u].id == tick.unitID { self[p].weeks[w][u].setDone(false) } }
    }
}

public extension [TrainingPlan] {
    /// Ein Training steht jetzt an einem anderen Tag: Sein Haken zieht mit.
    mutating func follow(_ training: any PlanTicking, calendar: Calendar = .current) {
        guard let tick = training.planTick, let p = firstIndex(where: { $0.id == tick.planID }), self[p].weeks.joined().contains(where: { $0.id == tick.unitID && $0.isDone }) else { return }
        self[p].complete(tick.unitID, on: DayKey(training.start, calendar: calendar))
    }
}

public extension Array where Element: PlanTicking {
    /// Den Haken hat jemand von Hand entfernt. Kein Training trägt ihn danach noch, sonst nähme dessen Löschen später einen neuen, fremden Haken mit.
    mutating func forget(_ tick: PlanTick) {
        for i in indices where self[i].planTick == tick { self[i].planTick = nil }
    }
}

public struct TrainingPlan: Codable, Sendable, Identifiable, Hashable {
    public enum Status: String, Codable, Sendable, CaseIterable { case draft, active, paused, finished }
    public var id: UUID, name: String, goal: String, start: DayKey /* Montag */, weeks: [[PlannedWorkout]], status: Status
    public var textsFromAI: [String]?
    /// Seit wann er pausiert oder beendet ist. `nil`: gerade nicht, oder aus einer älteren Datei.
    public var pausedOn: DayKey?, finishedOn: DayKey?
    public init(id: UUID = UUID(), name: String, goal: String = "", start: DayKey, weeks: [[PlannedWorkout]], status: Status = .draft) {
        self.id = id; self.name = name; self.goal = goal; self.start = start; self.weeks = weeks; self.status = status
    }
    /// 0-basierte Planwoche für einen Tag, `nil` außerhalb des Plans.
    public func weekIndex(for day: DayKey) -> Int? {
        let d = day.days(since: start); guard d >= 0, d / 7 < weeks.count else { return nil }; return d / 7
    }
}

/// Worte zur gefühlten Anstrengung von 1 bis 10, auf iPhone und Uhr dieselben.
public enum EffortWords {
    public static let all = ["Kaum spürbar", "Sehr leicht", "Leicht", "Zügig", "Mittel", "Fordernd", "Hart", "Sehr hart", "Fast alles", "Alles gegeben"]
}
