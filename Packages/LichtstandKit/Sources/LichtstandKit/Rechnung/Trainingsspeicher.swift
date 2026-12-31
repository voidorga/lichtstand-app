import Foundation

// Wie ein Krafttraining nach Apple Health kommt und dort wieder verschwindet, ohne HealthKit. Tests setzen einen Ersatz ein.

/// Apple Health, soweit das Krafttraining es braucht.
public protocol StrengthStore: Sendable {
    func saveStrengthSession(_ session: StrengthSession, bodyWeightKg: Double?) async throws
    /// Ob Lichtstand dort zu diesem Training etwas eingetragen hat.
    func hasStrengthSession(_ id: UUID) async throws -> Bool
    func deleteStrengthSession(_ id: UUID) async throws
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
