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
    /// Löschen ist ein eigenes Recht, siehe `removal`.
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
            // Den Eintrag der eigenen Uhr nimmt sie selbst zurück, und bis dahin blendet `HiddenEntries` ihn aus.
            if session.watchEntry != nil, workout.strengthSessionID == session.id { return .training }
            return session.blocks.isEmpty ? nil : .sets
        }
    }
}

public enum TrainingRemoval: Sendable, Equatable {
    /// Alles verschwindet.
    case training
    /// Nur die Sätze in Lichtstand. Der Eintrag in Apple Health bleibt, und mit ihm das Training samt seinen Fotos.
    case sets

    /// Was die Rückfrage davor sagt: genau das, was danach fehlt, und wer den Eintrag in Apple Health löscht. `photos` und `shared`: wie viele Fotos und geteilte Bilder am Training hängen.
    public func question(for session: StrengthSession?, photos: Int, shared: Int) -> String {
        let end = "Das lässt sich nicht zurücknehmen.", pictures = Self.pictures(photos: photos, shared: shared)
        func list(_ parts: [String]) -> String { parts.count == 1 ? parts[0] : "\(parts.dropLast().joined(separator: ", ")) und \(parts[parts.count - 1])" }
        guard self == .training else { return "\(list(["Der Eintrag in Apple Health"] + pictures)) \(pictures.isEmpty ? "bleibt" : "bleiben"). \(end)" }
        let values: [String] = session?.blocks.isEmpty == false ? ["Sätze", "Werte"] : ["Die Werte"]
        // Auf der Uhr liegen nur die letzten Tage. Ältere Einträge findet sie nicht mehr.
        let watch = session?.watchEntry == nil ? "" : " Den Eintrag in Apple Health löscht deine Apple Watch, falls sie ihn noch hat."
        return "\(list(values + pictures)) verschwinden.\(watch) \(end)"
    }

    /// „die drei Fotos“, „das geteilte Bild“. Was es nicht gibt, fehlt.
    private static func pictures(photos: Int, shared: Int) -> [String] {
        let words = ["zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn"]
        func named(_ count: Int, _ one: String, _ many: String) -> String? {
            count <= 0 ? nil : count == 1 ? one : "die \(words.indices.contains(count - 2) ? words[count - 2] : "\(count)") \(many)"
        }
        return [named(photos, "das Foto", "Fotos"), named(shared, "das geteilte Bild", "geteilten Bilder")].compactMap { $0 }
    }
}

public extension [StrengthSession] {
    /// „Sätze löschen“. `keepsPhotos`: Dann bleibt das Training ohne Inhalt stehen, denn an ihm hängen die Fotos.
    mutating func removeSets(of id: UUID, keepsPhotos: Bool) {
        guard keepsPhotos else { removeAll { $0.id == id }; return }
        guard let i = firstIndex(where: { $0.id == id }) else { return }
        let old = self[i]
        var left = StrengthSession(id: old.id, title: old.title, start: old.start, end: old.end, effort: old.effort)
        left.planTick = old.planTick; left.watchEntry = old.watchEntry; left.textsFromAI = old.textsFromAI
        left.markEdited(old.edited ?? .content)
        self[i] = left
    }
}

/// Der alte Eintrag steht noch in Apple Health. Dann bleibt das Training auch hier, wo es war, sonst stünde es dort an zwei Tagen.
public struct NotReplaced: LocalizedError {
    public let reason: any Error
    public var errorDescription: String? { reason.localizedDescription }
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

/// Löschungen, die ausdrücklich gewollt sind und noch nicht überall fertig. Bleibt über einen Neustart: Endet die App mittendrin oder lehnt Apple Health ab,
/// macht das nächste Laden hier weiter. Gelöscht wird dabei nur, was hier steht, nie etwas, dem bloß sein Training fehlt.
public struct OpenDeletions: Codable, Sendable, Equatable {
    public enum Scope: String, Codable, Sendable {
        /// Die Person hat das ganze Training gelöscht: Es verschwindet mit seinen Fotos, dem Eintrag des iPhones und dem der Uhr.
        case training
        /// Nur der Eintrag des iPhones, weil die Uhr das Training auch eingetragen hat. Das Training und seine Fotos bleiben.
        case entry
    }
    /// Warum der Eintrag noch in Apple Health steht.
    public enum Obstacle: String, Codable, Sendable, CaseIterable {
        /// Die Person muss dafür etwas tun.
        case noPermission
        /// Es klappt später vielleicht von selbst.
        case failed
    }
    public struct Order: Codable, Sendable, Equatable {
        public let id: UUID, scope: Scope
        /// Dann muss auch die Uhr davon erfahren.
        public let hasWatchEntry: Bool
        /// Davor war schon der Eintrag des iPhones zu viel. Kommt das Training zurück, gilt das wieder.
        fileprivate var replacesEntry: Bool?
        /// Wovon die Person schon weiß.
        fileprivate var told: [Obstacle]?

        /// Ob der Vermerk noch stimmt. Der Eintrag des iPhones ist nur zu viel, solange es das Training gibt und der Eintrag der Uhr dafür gilt.
        public func applies(to sessions: [StrengthSession]) -> Bool { scope == .training || sessions.contains { $0.id == id && $0.watchEntry == true } }
    }
    public private(set) var orders: [Order] = []

    public init() {}

    public func order(for id: UUID) -> Order? { orders.first { $0.id == id } }
    /// Wer das ganze Training löscht, löscht auch den Eintrag. Umgekehrt nicht.
    public mutating func add(_ id: UUID, _ scope: Scope, hasWatchEntry: Bool) {
        if scope == .entry, order(for: id) != nil { return }
        let before = order(for: id), replaces = scope == .training && (before?.scope == .entry || before?.replacesEntry == true)
        orders.removeAll { $0.id == id }
        orders.append(Order(id: id, scope: scope, hasWatchEntry: hasWatchEntry, replacesEntry: replaces ? true : nil))
    }
    /// Das Training ließ sich nicht löschen und steht wieder da. War vorher schon der Eintrag des iPhones zu viel, bleibt der vermerkt, sonst zählte es doppelt.
    /// Gemeldet ist das schon: Den Grund nennt die Meldung zum Training.
    public mutating func restore(_ id: UUID) {
        guard let order = self.order(for: id), order.scope == .training else { return }
        orders.removeAll { $0.id == id }
        if order.replacesEntry == true { orders.append(Order(id: id, scope: .entry, hasWatchEntry: order.hasWatchEntry, told: Obstacle.allCases)) }
    }
    /// Liefert, ob die Person davon noch nichts weiß. Gemerkt über den Neustart hinaus, sonst käme dieselbe Meldung bei jedem Öffnen.
    public mutating func tell(_ id: UUID, _ obstacle: Obstacle) -> Bool {
        guard let i = orders.firstIndex(where: { $0.id == id }), orders[i].told?.contains(obstacle) != true else { return false }
        orders[i].told = (orders[i].told ?? []) + [obstacle]
        return true
    }
    /// Erledigt oder hinfällig. `scope`: Wurde aus dem Eintrag inzwischen das ganze Training, bleibt das offen.
    public mutating func finish(_ id: UUID, _ scope: Scope) { orders.removeAll { $0.id == id && $0.scope == scope } }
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
        // Gemerkt bleibt es, bis es fertig ist: Ein zweites Löschen daneben wartet genauso.
        if let task = saving[id] { _ = await task.result; if saving[id] == task { saving[id] = nil } }
        guard try await store.hasStrengthSession(id) else { return false }
        try await store.deleteStrengthSession(id)
        return true
    }
}
