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
    /// Beim Lesen verworfen, weil bis 1.1 auch erfundene Werte auf die Uhr kamen. Wird nicht gesichert.
    public private(set) var droppedInvented = false
    public init(snapshot: Snapshot, routines: [Routine], exercises: [Exercise], maxHeartRate: Double, sent: Date = Date(), wake: PhoneWake? = nil) {
        self.snapshot = snapshot; self.routines = routines; self.exercises = exercises; self.maxHeartRate = maxHeartRate; self.sent = sent; self.wake = wake
    }

    private enum CodingKeys: String, CodingKey { case snapshot, routines, exercises, maxHeartRate, sent, wake }
    /// Der Wecker war auch damals der eigene und bleibt.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        snapshot = try c.decode(Snapshot.self, forKey: .snapshot); sent = try c.decode(Date.self, forKey: .sent)
        wake = try c.decodeIfPresent(PhoneWake.self, forKey: .wake)
        droppedInvented = Snapshot.wasInvented(try c.superDecoder(forKey: .snapshot))
        routines = droppedInvented ? [] : try c.decode([Routine].self, forKey: .routines)
        exercises = droppedInvented ? [] : try c.decode([Exercise].self, forKey: .exercises)
        maxHeartRate = droppedInvented ? 0 : try c.decode(Double.self, forKey: .maxHeartRate)
    }
}

/// Watch → iPhone (als `transferUserInfo`, geht auch ohne Verbindung nicht verloren).
public enum WatchEvent: Codable, Sendable {
    /// Auf der Uhr beendetes Krafttraining. Das HealthKit-Training hat die Uhr schon gesichert.
    case finishedStrength(StrengthSession)
    case effort(workoutID: UUID, value: Double)
    /// Anstrengung, die erst nach dem Senden der Krafteinheit angegeben wurde. Nur der Wert, damit Änderungen am iPhone erhalten bleiben.
    case strengthEffort(sessionID: UUID, value: Double)
    case wakeReadiness(WatchReadiness)
    case wakeConfirmed(WakeConfirmation)
}

public enum WireFormat {
    public static let key = "payload"
    public static func encode<T: Encodable>(_ value: T) throws -> [String: Any] { [key: try JSONEncoder().encode(value)] }
    public static func decode<T: Decodable>(_ type: T.Type, from message: [String: Any]) throws -> T? {
        guard let data = message[key] as? Data else { return nil }
        return try JSONDecoder().decode(type, from: data)
    }
}
