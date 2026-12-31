import Foundation

/// Gemeinsamer Speicherort von App und Widgets.
public enum SharedContainer {
    /// Kommt aus der Info.plist (`LSAppGroup`), damit ein eigener Bundle-Prefix an einer Stelle reicht.
    public static var groupID: String { Bundle.main.object(forInfoDictionaryKey: "LSAppGroup") as? String ?? "group.de.voidlesh.lichtstand" }

    #if canImport(Darwin)
    public static var directory: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) ?? URL.applicationSupportDirectory
    }
    #else
    public static var directory: URL { FileManager.default.temporaryDirectory }
    #endif

    private static var snapshotURL: URL { directory.appendingPathComponent("snapshot.json") }

    public static func saveSnapshot(_ snapshot: Snapshot) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
    }
    public static func loadSnapshot() -> Snapshot? {
        (try? Data(contentsOf: snapshotURL)).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
    }
}

/// iPhone → Watch (als `applicationContext`, nur der neueste Stand zählt).
public struct PhoneState: Codable, Sendable {
    public var snapshot: Snapshot, routines: [Routine], exercises: [Exercise], maxHeartRate: Double, sent: Date
    public var wake: PhoneWake?
    /// Was heute an Krafttraining im Plan steht, damit es auf der Uhr oben steht.
    public var plannedToday: PlannedStrength?
    /// Geänderte Werte gelten auch für die folgenden gleichen Sätze, wie auf dem iPhone eingestellt.
    public var fillsSets: Bool?
    /// Sätze, die unten als Aufwärmen stehen und Abkühlen sind. Eine ältere Uhr übergeht das, siehe `readableByOlderWatch`.
    private var coolingSets: [UUID]?
    /// Beim Lesen verworfen, weil bis 1.1 auch erfundene Werte auf die Uhr kamen. Wird nicht gesichert.
    public private(set) var droppedInvented = false
    public init(snapshot: Snapshot, routines: [Routine], exercises: [Exercise], maxHeartRate: Double, sent: Date = Date(), wake: PhoneWake? = nil,
                plannedToday: PlannedStrength? = nil, fillsSets: Bool? = nil) {
        self.snapshot = snapshot; self.routines = routines.map(\.readableByOlderWatch); self.exercises = exercises; self.maxHeartRate = maxHeartRate; self.sent = sent; self.wake = wake
        self.plannedToday = plannedToday; self.fillsSets = fillsSets
        let cooling: [UUID] = routines.flatMap(\.blocks).flatMap(\.sets).filter { $0.kind == .cooldown }.map(\.id)
        coolingSets = cooling.isEmpty ? nil : cooling
    }

    private enum CodingKeys: String, CodingKey { case snapshot, routines, exercises, maxHeartRate, sent, wake, plannedToday, fillsSets, coolingSets }
    /// Der Wecker war auch damals der eigene und bleibt.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try c.decode(Snapshot.self, forKey: .snapshot); sent = try c.decode(Date.self, forKey: .sent)
        wake = try c.decodeIfPresent(PhoneWake.self, forKey: .wake)
        droppedInvented = Snapshot.wasInvented(try c.superDecoder(forKey: .snapshot))
        routines = droppedInvented ? [] : try c.decode([Routine].self, forKey: .routines)
        exercises = droppedInvented ? [] : try c.decode([Exercise].self, forKey: .exercises)
        maxHeartRate = droppedInvented ? 0 : try c.decode(Double.self, forKey: .maxHeartRate)
        plannedToday = droppedInvented ? nil : try c.decodeIfPresent(PlannedStrength.self, forKey: .plannedToday)
        fillsSets = try c.decodeIfPresent(Bool.self, forKey: .fillsSets)
        coolingSets = droppedInvented ? nil : try c.decodeIfPresent([UUID].self, forKey: .coolingSets)
        let cooling = Set(coolingSets ?? [])
        routines = routines.map { $0.cooling(cooling) }
    }
}

extension Routine {
    /// Eine ältere Uhr-App kennt „Abkühlen“ nicht und verlöre daran ihren ganzen Stand. Als Aufwärmsatz zählt es dort genauso wenig als Arbeit.
    /// Kategorie und Anheften gehören nur zur Liste auf dem iPhone, die Uhr bekommt beides nicht.
    var readableByOlderWatch: Routine {
        var copy = self
        copy.routineCategory = nil; copy.isPinned = nil
        for b in copy.blocks.indices { for s in copy.blocks[b].sets.indices where copy.blocks[b].sets[s].kind == .cooldown { copy.blocks[b].sets[s].kind = .warmup } }
        return copy
    }
    /// Auf dieser Uhr heißen sie wieder, was sie sind.
    func cooling(_ ids: Set<UUID>) -> Routine {
        guard !ids.isEmpty else { return self }
        var copy = self
        for b in copy.blocks.indices { for s in copy.blocks[b].sets.indices where ids.contains(copy.blocks[b].sets[s].id) { copy.blocks[b].sets[s].kind = .cooldown } }
        return copy
    }
}

public extension StrengthSession {
    /// Gibt Sätzen, die `readableByOlderWatch` als Aufwärmen verschickt hat, ihre Art zurück. Die Uhr vergibt neue Kennungen, behält aber Übungen
    /// und Sätze in ihrer Reihenfolge und hängt höchstens welche an. Passt die Routine nicht mehr dazu, bleibt es beim Aufwärmen, das genauso wenig zählt.
    func restoringCooldown(from routines: [Routine]) -> StrengthSession {
        guard let routine = routines.first(where: { $0.id == routineID }) else { return self }
        let sent = routine.readableByOlderWatch
        var copy = self
        for b in copy.blocks.indices where routine.blocks.indices.contains(b) && routine.blocks[b].exerciseID == copy.blocks[b].exerciseID {
            let kinds: [SetKind] = sent.blocks[b].sets.map(\.kind), received: [SetKind] = copy.blocks[b].sets.prefix(kinds.count).map(\.kind)
            guard received == kinds else { continue }
            for s in kinds.indices { copy.blocks[b].sets[s].kind = routine.blocks[b].sets[s].kind }
        }
        return copy
    }
}

/// Watch → iPhone (als `transferUserInfo`, geht auch ohne Verbindung nicht verloren).
public enum WatchEvent: Codable, Sendable {
    /// Auf der Uhr beendetes Krafttraining. Das HealthKit-Training hat die Uhr schon gesichert.
    /// `isInterrupted`: Die Uhr war lange aus. Das meldet sie daneben mit `TrainingMessage.interrupted`, eine ältere iPhone-App kennt aber nur dieses Ereignis und liest den Zusatz nicht.
    case finishedStrength(StrengthSession, isInterrupted: Bool? = nil)
    case effort(workoutID: UUID, value: Double)
    /// Anstrengung, die erst nach dem Senden der Krafteinheit angegeben wurde. Nur der Wert, damit Änderungen am iPhone erhalten bleiben.
    case strengthEffort(sessionID: UUID, value: Double)
    case wakeReadiness(WatchReadiness)
    case wakeConfirmed(WakeConfirmation)

    /// Nur für eine ältere iPhone-App. Diese hier entscheidet nach der Nachricht daneben, ob das Training wirklich zu Ende ist.
    public var isForOlderPhone: Bool { if case .finishedStrength(_, isInterrupted: true?) = self { true } else { false } }
}

public enum WireFormat {
    public static let key = "payload"
    public static func encode<T: Encodable>(_ value: T) throws -> [String: Any] { [key: try JSONEncoder().encode(value)] }
    public static func decode<T: Decodable>(_ type: T.Type, from message: [String: Any]) throws -> T? {
        guard let data = message[key] as? Data else { return nil }
        return try JSONDecoder().decode(type, from: data)
    }
}
