import Foundation

/// Was iPhone und Uhr während eines Krafttrainings austauschen, in beide Richtungen. Alles darf doppelt oder verspätet ankommen, ohne dass sich etwas
/// zweimal ändert. Ein Gerät mit einer älteren Fassung kennt den Schlüssel nicht und übergeht es.
public enum TrainingMessage: Codable, Sendable, Equatable {
    /// Der ganze Stand des laufenden Trainings, dazu die eigenen Übungen darin, die das andere Gerät sonst nicht benennen könnte.
    case state(StrengthSession, exercises: [Exercise])
    case pulse(sessionID: UUID, bpm: Int, measuredAt: Date)
    /// Beendet und gesichert.
    case finished(StrengthSession)
    case discarded(sessionID: UUID)
    /// Das iPhone fand im beendeten Training einen Rekord.
    case record(sessionID: UUID)
    /// Die Uhr hat das Training in Apple Health eingetragen oder sagt, dass sie es nicht kann.
    case recorded(sessionID: UUID)
    case notRecorded(sessionID: UUID)
    /// Das gesicherte Training wurde gelöscht. Die Uhr nimmt ihren Eintrag in Apple Health zurück, das darf nur sie.
    case deleted(sessionID: UUID)
    /// Die Uhr ist bereit und will den Stand wissen.
    case ask

    public static let key = "training"
    public var data: Data? { try? JSONEncoder().encode(self) }
    public init?(data: Data) { if let message = try? JSONDecoder().decode(TrainingMessage.self, from: data) { self = message } else { return nil } }
    public var payload: [String: Any] { data.map { [Self.key: $0] } ?? [:] }
    public init?(payload: [String: Any]) { if let data = payload[Self.key] as? Data, let message = TrainingMessage(data: data) { self = message } else { return nil } }

    /// Was auch ohne Verbindung ankommen muss, sobald es wieder eine gibt. Ein Stand oder ein Puls ist dann längst überholt.
    public var mustArrive: Bool {
        switch self {
        case .finished, .discarded, .recorded, .notRecorded, .deleted: true
        case .state, .pulse, .record, .ask: false
        }
    }

    /// Der Stand zum Verschicken: ohne Notizen, mit den eigenen Übungen, die darin vorkommen.
    public static func state(of session: StrengthSession, own: [Exercise]) -> TrainingMessage {
        let used = Set(session.blocks.map(\.exerciseID))
        return .state(session.wire, exercises: own.filter { used.contains($0.id) })
    }
}

/// Die Krafteinheit, die heute im Plan steht.
public struct PlannedStrength: Codable, Sendable, Hashable {
    public let day: DayKey, planID: UUID, unitID: UUID, title: String, routineID: UUID?
    public init(day: DayKey, planID: UUID, unitID: UUID, title: String, routineID: UUID?) {
        self.day = day; self.planID = planID; self.unitID = unitID; self.title = title; self.routineID = routineID
    }
}

// MARK: Beginn

public extension StrengthSession {
    /// Auf der Uhr begonnen: neue Kennungen und alle Sätze offen, wie auf dem iPhone. Die Werte vom letzten Mal hat das iPhone schon eingesetzt.
    /// Der Name kann von einer verbundenen KI sein. Der Vermerk geht mit, denn bis das Training ankommt, kann es die Routine nicht mehr geben.
    static func begun(_ routine: Routine?, title: String, plan: PlannedStrength? = nil, at start: Date, library: (String) -> Exercise?) -> StrengthSession {
        let blocks: [ExerciseBlock] = (routine?.blocks ?? []).map { template in
            let exercise = library(template.exerciseID)
            var block = template.fitted(to: exercise)
            block.id = UUID(); block.countingSetAt = nil; block.note = ""
            block.sets = template.sets.isEmpty ? [StrengthSet(reps: exercise?.isTimed == true ? 0 : 8, seconds: exercise?.isTimed == true ? 30 : nil)] : block.sets.map(\.fresh)
            if exercise?.isTimed == true { block.countHoldsByTime() }
            return block
        }
        let live = LiveTraining(planID: plan?.planID, unitID: plan?.unitID)
        let session = StrengthSession(routineID: routine?.id, title: title, start: start, blocks: blocks, live: live)
        return routine.map { session.keepingOrigin(from: Set($0.foreignTexts)) } ?? session
    }

    /// Die Notizen der Routine, wenn das Training auf der Uhr begann. Sie gehen nie über die Verbindung zwischen den Geräten.
    mutating func takeNotes(from routine: Routine?) {
        guard let routine else { return }
        for b in blocks.indices where blocks[b].note.isEmpty && routine.blocks.indices.contains(b) && routine.blocks[b].exerciseID == blocks[b].exerciseID {
            blocks[b].note = routine.blocks[b].note
        }
    }
}

public extension Exercise {
    /// Übliche Sprünge beim Gewicht je Gerät, am iPhone mit Plus und Minus, an der Uhr je Raste der Krone.
    var trainingWeightStep: Double {
        switch equipment { case .barbell, .machine, .cable: 2.5; case .dumbbell, .kettlebell: 2; case .bodyweight, .band, .other: 1 }
    }
}

public extension StrengthSet {
    /// Eine Raste an der Krone: das Gewicht auf den nächsten Schritt, Wiederholungen um eine, Sekunden um fünf. `turns`: Rasten nach oben.
    mutating func turn(weight turns: Int, step: Double) {
        guard turns != 0, step > 0 else { return }
        // Von einem krummen Gewicht führt die erste Raste auf den nächsten glatten Wert in ihrer Richtung.
        let place = weightKg / step, base = turns > 0 ? (place + 1e-6).rounded(.down) : (place - 1e-6).rounded(.up)
        weightKg = min(max((base + Double(turns)) * step, 0), 999)
    }
    mutating func turn(amount turns: Int) {
        if let old = seconds { seconds = min(max(old + turns * 5, 0), 3600) } else { reps = min(max(reps + turns, 0), 999) }
    }
}

// MARK: Apple Health

public extension StrengthSession {
    /// Wer am Ende einträgt. Misst die Uhr, trägt sie ein und bestätigt es, das iPhone wartet darauf.
    mutating func assignEntry(measuredByWatch: Bool) { watchEntry = measuredByWatch ? false : nil }
    /// Die Uhr hat eingetragen. `true`: Das iPhone hatte es inzwischen selbst getan und nimmt seinen Eintrag zurück.
    mutating func watchDidRecord() -> Bool {
        let wroteItself = watchEntry == nil
        watchEntry = true
        return wroteItself
    }
    /// Die Uhr kann nicht eintragen oder meldet sich nicht mehr. `true`: Jetzt trägt das iPhone ein.
    mutating func watchDidNotRecord() -> Bool {
        guard watchEntry == false else { return false }
        watchEntry = nil
        return true
    }
    /// So lange wartet das iPhone auf die Uhr, falls sie außer Reichweite ist oder leer.
    static var longestWaitForWatch: TimeInterval { 2 * 3600 }
    func waitsTooLongForWatch(at now: Date) -> Bool { watchEntry == false && end.map { now.timeIntervalSince($0) > Self.longestWaitForWatch } ?? false }
}
