import Foundation

// Wie ein Krafttraining nach Apple Health kommt und dort wieder verschwindet, ohne HealthKit. Tests setzen einen Ersatz ein.

/// Apple Health, soweit das Krafttraining es braucht.
public protocol StrengthStore: Sendable {
    func saveStrengthSession(_ session: StrengthSession, bodyWeightKg: Double?) async throws
    /// Ob Lichtstand dort zu diesem Training etwas eingetragen hat.
    func hasStrengthSession(_ id: UUID) async throws -> Bool
    func deleteStrengthSession(_ id: UUID) async throws
}

/// Was sich an einem beendeten Training ändern lässt. Die App bietet nur an, was danach überall stimmt.
public enum TrainingRights: Sendable, Equatable {
    /// Alles, auch Name, Tag, Zeit und Löschen.
    case full
    /// Nur Sätze und Anstrengung, die liegen in Lichtstand. Der Eintrag in Apple Health gehört der Uhr, einer anderen App oder ist gesperrt.
    case content
    case none

    /// `session`: das Krafttraining mit den Sätzen dazu. `mayWrite`: Lichtstand darf Trainings in Apple Health gerade ändern.
    public init(_ workout: Workout, session: UUID?, mayWrite: Bool) {
        if workout.isManual { self = .full; return }
        guard let session else { self = .none; return }
        // Nur über die Zeit gefunden: Der Eintrag gehört einer anderen App oder einem anderen Training.
        guard workout.strengthSessionID == session else { self = .content; return }
        // Aus der Krafteinheit selbst gebaut: In Apple Health steht dazu nichts, außer die Uhr hat es dort eingetragen und es ist noch nicht gelesen.
        if workout.id == session { self = workout.isFromThisPhone == false ? .content : .full; return }
        self = workout.isFromThisPhone == true && mayWrite ? .full : .content
    }

    /// Was „löschen“ hier heißt. `nil`: Es gibt nichts, was Lichtstand löschen kann.
    public func removal(of workout: Workout, session: StrengthSession?) -> TrainingRemoval? {
        switch self {
        case .none: return nil
        case .full: return .training
        case .content:
            guard let session else { return nil }
            // Nur aus der Krafteinheit gebaut: In Apple Health hat die App keinen Eintrag dazu gelesen, also bleibt auch keiner.
            if workout.id == session.id { return .training }
            return session.blocks.isEmpty ? nil : .sets
        }
    }
}

public enum TrainingRemoval: Sendable, Equatable {
    /// Alles verschwindet.
    case training
    /// Nur die Sätze in Lichtstand. Der Eintrag in Apple Health bleibt, und mit ihm das Training.
    case sets
}

/// Der alte Eintrag steht noch in Apple Health. Dann bleibt das Training auch hier, wo es war, sonst stünde es dort an zwei Tagen.
public struct NotReplaced: LocalizedError {
    public let reason: any Error
    public var errorDescription: String? { reason.localizedDescription }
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

    /// Ein beendetes Training ändern. Apple Health kennt kein Ändern, deshalb weicht der alte Eintrag dem neuen.
    /// `commit` läuft erst, wenn der alte wirklich weg ist, und liefert den Stand zum Eintragen, `nil`: inzwischen gelöscht. Bleibt der alte, kommt `NotReplaced`.
    public func replace(_ id: UUID, bodyWeightKg: Double?, commit: @escaping @MainActor () -> StrengthSession?) -> Task<Void, any Error> {
        let store = self.store, before = saving[id]
        let task = Task<Void, any Error> {
            _ = await before?.result
            do { if try await store.hasStrengthSession(id) { try await store.deleteStrengthSession(id) } } catch { throw NotReplaced(reason: error) }
            guard let session = commit() else { return }
            try await store.saveStrengthSession(session, bodyWeightKg: bodyWeightKg)
        }
        saving[id] = task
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
