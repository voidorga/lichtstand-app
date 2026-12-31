import Foundation

// Wie ein Krafttraining nach Apple Health kommt und dort wieder verschwindet, ohne HealthKit. Tests setzen einen Ersatz ein.

/// Apple Health, soweit das Krafttraining es braucht.
public protocol StrengthStore: Sendable {
    func saveStrengthSession(_ session: StrengthSession, bodyWeightKg: Double?) async throws
    /// Ob Lichtstand dort zu diesem Training etwas eingetragen hat.
    func hasStrengthSession(_ id: UUID) async throws -> Bool
    func deleteStrengthSession(_ id: UUID) async throws
}

/// Einträge, die die Uhr aus Apple Health zurücknehmen soll. Bleibt über einen Neustart.
public struct EntryRemovals: Codable, Sendable, Equatable {
    private struct Order: Codable, Sendable, Equatable { let id: UUID, since: Date }
    private var orders: [Order] = []
    /// Bei gesperrter Uhr beendet: Apple Health legt den Eintrag erst nach dem Entsperren ab. Bis dahin ist dort nichts zu finden, obwohl er noch kommt.
    private var expected: [UUID] = []
    /// So lange wird auf einen solchen Eintrag gewartet.
    public static let patience: TimeInterval = 7 * 86_400

    public init() {}

    public var open: [UUID] { orders.map(\.id) }
    public func contains(_ id: UUID) -> Bool { orders.contains { $0.id == id } }
    public mutating func expect(_ id: UUID) { expected = Array((expected.filter { $0 != id } + [id]).suffix(20)) }
    public mutating func order(_ id: UUID, at now: Date) { if !contains(id) { orders.append(Order(id: id, since: now)) } }
    /// Nach einem Versuch. Erledigt ist es, wenn etwas gelöscht wurde, wenn keiner mehr kommt oder wenn es zu lange dauert.
    public mutating func tried(_ id: UUID, isFound: Bool, at now: Date) {
        guard let order = orders.first(where: { $0.id == id }) else { return }
        if !isFound, expected.contains(id), now.timeIntervalSince(order.since) < Self.patience { return }
        orders.removeAll { $0.id == id }; expected.removeAll { $0 == id }
    }
}

/// Merkt sich, was gerade eingetragen wird: Wer sofort danach löscht, löschte sonst ins Leere, und das Training käme aus Apple Health zurück.
/// iPhone und Uhr benutzen dasselbe, jedes Gerät für seine eigenen Einträge.
@MainActor public final class StrengthBook {
    private let store: any StrengthStore
    private var saving: [UUID: Task<Void, any Error>] = [:]

    public init(store: any StrengthStore) { self.store = store }

    /// Ohne `async`: Ein `delete` direkt danach weiß schon davon.
    public func save(_ session: StrengthSession, bodyWeightKg: Double?) -> Task<Void, any Error> {
        let store = self.store
        return save(session.id) { try await store.saveStrengthSession(session, bodyWeightKg: bodyWeightKg) }
    }
    /// Für die Uhr: Dort trägt die Trainingssitzung ein, das dauert einige Sekunden und beginnt vielleicht erst, wenn „gelöscht“ schon da ist.
    public func save(_ id: UUID, _ write: @escaping @MainActor () async throws -> Void) -> Task<Void, any Error> {
        let task = Task<Void, any Error> { try await write() }
        saving[id] = task
        return task
    }

    /// Liefert, ob dort etwas stand. Ohne Eintrag gibt es auch keinen Fehler, etwa wenn das Schreiben nie erlaubt war.
    public func delete(_ id: UUID) async throws -> Bool {
        // Gemerkt bleibt es, bis es fertig ist: Ein zweites Löschen daneben wartet genauso.
        if let task = saving[id] { _ = await task.result; if saving[id] == task { saving[id] = nil } }
        guard try await store.hasStrengthSession(id) else { return false }
        try await store.deleteStrengthSession(id)
        return true
    }
}
