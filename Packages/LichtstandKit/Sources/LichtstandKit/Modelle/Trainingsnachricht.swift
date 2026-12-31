import Foundation

/// Was iPhone und Uhr während eines Krafttrainings austauschen, in beide Richtungen. Alles darf doppelt oder verspätet ankommen, ohne dass sich etwas
/// zweimal ändert. Ein Gerät mit einer älteren Fassung kennt den Schlüssel nicht und übergeht es.
public enum TrainingMessage: Codable, Sendable, Equatable {
    /// Der ganze Stand des laufenden Trainings, dazu die eigenen Übungen darin, die das andere Gerät sonst nicht benennen könnte.
    case state(StrengthSession, exercises: [Exercise])
    case pulse(sessionID: UUID, bpm: Int, measuredAt: Date)
    /// Beendet und gesichert. `last`: der letzte Stand davor. Nur dort steht, was wieder geöffnet oder gelöscht wurde, das andere Gerät hielte es sonst für erledigt.
    case finished(StrengthSession, last: StrengthSession?)
    /// Die Uhr war lange aus und weiß nicht, ob das Training am iPhone weiterläuft. Nur wenn nicht, ist es damit beendet.
    case interrupted(StrengthSession, last: StrengthSession)
    case discarded(sessionID: UUID)
    /// Das iPhone fand im beendeten Training einen Rekord.
    case record(sessionID: UUID)
    /// Die Uhr hat das Training in Apple Health eingetragen oder sagt, dass sie es nicht kann.
    case recorded(sessionID: UUID)
    case notRecorded(sessionID: UUID)
    /// Das gesicherte Training wurde gelöscht. Die Uhr nimmt ihren Eintrag in Apple Health zurück, das darf nur sie.
    case deleted(sessionID: UUID)
    /// Die Uhr hat das Ende dieser Pause gemeldet. Das iPhone zieht dann seine eigene Mitteilung zurück.
    case restEnded(sessionID: UUID, end: Date)
    /// Auf der Uhr läuft gerade ein anderes Training, dieses kann sie nicht mitmachen.
    case busy(sessionID: UUID)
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
        case .finished, .interrupted, .discarded, .recorded, .notRecorded, .deleted: true
        case .state, .pulse, .record, .restEnded, .busy, .ask: false
        }
    }

    /// Der Stand zum Verschicken: ohne Notizen, mit den eigenen Übungen, die darin vorkommen.
    public static func state(of session: StrengthSession, own: [Exercise]) -> TrainingMessage {
        let used = Set(session.blocks.map(\.exerciseID))
        return .state(session.wire, exercises: own.filter { used.contains($0.id) })
    }
}

/// Trainings, die es auf dem iPhone nicht mehr gibt, von denen die Uhr aber noch etwas schicken könnte. Ein später Stand legt keines wieder an,
/// und was die Uhr inzwischen in Apple Health eingetragen hat, nimmt sie wieder heraus.
public struct ClosedTrainings: Codable, Sendable, Equatable {
    public enum Fate: String, Codable, Sendable {
        /// Verworfen oder gelöscht.
        case removed
        /// Auf der Uhr ohne einen erledigten Satz beendet. Zeit und Puls stehen zu Recht in Apple Health.
        case empty
    }
    public enum Answer: Equatable, Sendable {
        /// Damit hat diese Liste nichts zu tun.
        case handle
        case ignore
        case reply(TrainingMessage)
    }
    private struct Entry: Codable, Sendable, Equatable { var id: UUID, fate: Fate }
    private var entries: [Entry] = []
    /// Der Eintrag der Uhr bleibt so lange ausgeblendet, wie die Kennung hier steht. Deshalb viele.
    private static let limit = 500

    public init() {}

    /// Was einmal gelöscht ist, bleibt es, egal was danach noch gemeldet wird.
    public mutating func remember(_ id: UUID, as fate: Fate) {
        let known = entries.first { $0.id == id }?.fate
        entries.removeAll { $0.id == id }
        entries.append(Entry(id: id, fate: known == .removed ? .removed : fate))
        entries = Array(entries.suffix(Self.limit))
    }
    /// Ein Löschen ist gescheitert, und das Training ist wieder da. Die Uhr darf es dann auch wieder ergänzen.
    public mutating func forget(_ id: UUID) { entries.removeAll { $0.id == id } }
    public var removed: Set<UUID> { Set(entries.filter { $0.fate == .removed }.map(\.id)) }
    public func fate(of id: UUID) -> Fate? { entries.first { $0.id == id }?.fate }

    /// Was mit einer Nachricht der Uhr geschieht, bevor sie irgendetwas ändert.
    public func answer(to message: TrainingMessage) -> Answer {
        guard let id = message.sessionID, let fate = self.fate(of: id) else { return .handle }
        guard fate == .removed else { return .ignore }
        switch message {
        case .state: return .reply(.discarded(sessionID: id))
        // Die Uhr hat eingetragen, bevor sie vom Löschen wusste, etwa ohne Verbindung.
        case .recorded: return .reply(.deleted(sessionID: id))
        case .finished, .interrupted, .discarded, .pulse, .record, .notRecorded, .deleted, .restEnded, .busy, .ask: return .ignore
        }
    }
}

public extension TrainingMessage {
    /// Zu welchem Training sie gehört.
    var sessionID: UUID? {
        switch self {
        case .state(let session, _), .finished(let session, _), .interrupted(let session, _): session.id
        case .pulse(let id, _, _), .restEnded(let id, _): id
        case .discarded(let id), .record(let id), .recorded(let id), .notRecorded(let id), .deleted(let id), .busy(let id): id
        case .ask: nil
        }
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
    /// Ein erledigter Satz behält mindestens eine Wiederholung oder fünf Sekunden, sonst hätte er nie stattgefunden.
    mutating func turn(amount turns: Int) {
        if let old = seconds { seconds = min(max(old + turns * 5, done ? min(old, 5) : 0), 3600) } else { reps = min(max(reps + turns, done ? min(reps, 1) : 0), 999) }
    }
}

// MARK: Pausenende

public extension StrengthSession {
    /// So lange wartet das iPhone nach dem Ende der Pause, ob die Uhr es meldet.
    static var watchHeadStart: TimeInterval { 5 }
    /// Wann das iPhone das Pausenende meldet. Misst die Uhr mit, tippt sie ans Handgelenk, und das iPhone springt nur ein, wenn sie ausfällt.
    func restAlert(at now: Date) -> Date? { restToAwait(at: now).map { recorder == .watch ? $0.end.addingTimeInterval(Self.watchHeadStart) : $0.end } }
    /// Ob die Uhr mit diesem Ende die Pause gemeldet hat, auf die hier gewartet wird. Wurde sie inzwischen länger, gilt die Meldung nicht für sie.
    /// Misst die Uhr nicht, meldet das iPhone selbst, und das bleibt so.
    func isRestReported(end: Date, at now: Date) -> Bool { recorder == .watch && restToAwait(at: now).map { $0.end <= end.addingTimeInterval(1) } ?? true }
    /// Ob die Uhr das Ende dieser Pause meldet. Ohne Messung hält watchOS die App an und sie merkt es vielleicht erst beim nächsten Blick, das wäre zu spät.
    /// `phoneListens`: Das iPhone ist in Reichweite und kennt das Training. Misst die Uhr nicht, meldet es dann genau zum Ende, und beide zusammen wären doppelt.
    func watchTapsRest(end: Date, at now: Date, phoneListens: Bool) -> Bool { now.timeIntervalSince(end) < 2 && (recorder == .watch || !phoneListens) }
}

// MARK: Apple Health

public extension StrengthSession {
    /// Wer am Ende einträgt. Misst die Uhr, trägt sie ein und bestätigt es, das iPhone wartet darauf.
    mutating func assignEntry(measuredByWatch: Bool) { watchEntry = measuredByWatch ? false : nil }
    /// Eine ältere Uhr hat immer selbst eingetragen, sagt es aber nicht.
    mutating func endedOnOlderWatch() { if watchEntry == nil { watchEntry = true } }
    /// Die Person ändert das beendete Training. Ein neuer Name oder eine neue Zeit zählt mehr als neue Sätze.
    mutating func markEdited(_ edit: TrainingEdit) { if edited != .moved { edited = edit } }
    /// Das iPhone hat selbst eingetragen, und danach hat die Person Name oder Zeit geändert. Meldet die Uhr doch noch einen Eintrag, steht er an der alten Stelle
    /// und muss weg, sonst stünde das Training zweimal da oder wieder dort, wo es vorher war.
    var keepsOwnEntry: Bool { watchEntry == nil && edited == .moved }
    /// Die Uhr hat eingetragen. `true`: Das iPhone hatte es inzwischen selbst getan und nimmt seinen Eintrag zurück. Gilt `keepsOwnEntry`, bleibt alles, wie es ist.
    mutating func watchDidRecord() -> Bool {
        guard !keepsOwnEntry else { return false }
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

public extension [DayKey: DayRecord] {
    /// Nimmt Einträge der Uhr heraus, die für die Person nicht mehr gelten: Das Training ist gelöscht, oder es steht nach dem Verschieben woanders.
    /// Löschen kann sie nur die Uhr selbst. Bis sie es tut, oder wenn sie es nicht mehr kann, zählt der Eintrag hier trotzdem nicht.
    mutating func hideWatchEntries(closed: ClosedTrainings, sessions: [StrengthSession]) {
        let gone = closed.removed.union(sessions.filter(\.keepsOwnEntry).map(\.id))
        guard !gone.isEmpty else { return }
        func isGone(_ workout: Workout) -> Bool { workout.isFromThisPhone == false && workout.strengthSessionID.map(gone.contains) ?? false }
        for (day, record) in self where record.workouts.contains(where: isGone) { self[day]?.workouts.removeAll(where: isGone) }
    }
}
