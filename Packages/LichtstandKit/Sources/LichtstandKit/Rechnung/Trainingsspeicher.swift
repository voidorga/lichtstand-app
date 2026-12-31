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
@MainActor public final class StrengthBook {
    private let store: any StrengthStore
    private var saving: [UUID: Task<Void, any Error>] = [:]

    public init(store: any StrengthStore) { self.store = store }

    /// Ohne `async`: Ein `delete` direkt danach weiß schon davon.
    public func save(_ session: StrengthSession, bodyWeightKg: Double?) -> Task<Void, any Error> {
        let store = self.store
        let task = Task<Void, any Error> { try await store.saveStrengthSession(session, bodyWeightKg: bodyWeightKg) }
        saving[session.id] = task
        return task
    }

    /// Ein beendetes Training wurde geändert. Apple Health kennt kein Ändern, deshalb weicht der alte Eintrag dem neuen.
    public func replace(_ session: StrengthSession, bodyWeightKg: Double?) -> Task<Void, any Error> {
        let store = self.store, before = saving[session.id]
        let task = Task<Void, any Error> {
            _ = await before?.result
            if try await store.hasStrengthSession(session.id) { try await store.deleteStrengthSession(session.id) }
            try await store.saveStrengthSession(session, bodyWeightKg: bodyWeightKg)
        }
        saving[session.id] = task
        return task
    }

    /// Liefert, ob dort etwas stand. Ohne Eintrag gibt es auch keinen Fehler, etwa wenn das Schreiben nie erlaubt war.
    public func delete(_ id: UUID) async throws -> Bool {
        if let task = saving.removeValue(forKey: id) { _ = await task.result }
        guard try await store.hasStrengthSession(id) else { return false }
        try await store.deleteStrengthSession(id)
        return true
    }
}
