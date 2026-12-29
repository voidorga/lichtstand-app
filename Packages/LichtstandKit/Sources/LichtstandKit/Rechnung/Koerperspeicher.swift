import Foundation

// Wie selbst eingetragene Körperwerte nach Apple Health kommen, ohne HealthKit. Tests setzen einen Ersatz ein.

/// Apple Health, soweit die Körperwerte es brauchen.
public protocol BodyStore: Sendable {
    /// Ob iOS für diese Werte noch nie gefragt hat.
    func needsBodyAccess(_ groups: Set<BodyKind.HealthGroup>) async -> Bool
    func requestBodyAccess(_ groups: Set<BodyKind.HealthGroup>) async throws
    /// Alles, was Lichtstand selbst eingetragen hat.
    func ownBody() async throws -> [BodyResult]
    /// Werte dieser Art am selben Tag, auch aus anderen Apps.
    func body(like result: BodyResult) async throws -> [BodyResult]
    /// Ersetzt eine ältere Fassung mit derselben Kennung.
    func saveBody(_ result: BodyResult) async throws
    /// Entfernt nur eigene. Fehlt der Eintrag schon, ist das kein Fehler.
    func deleteBody(_ result: BodyResult) async throws
}

/// Die App, soweit sie hier gebraucht wird.
@MainActor public protocol BodyHost: AnyObject {
    /// Mit Beispieldaten geht nichts nach Apple Health.
    var isBodyDemo: Bool { get }
    /// Wechselt mit dem Beispiel und beim Löschen aller Daten. Was davor begann, fasst die neuen Daten nicht an.
    var bodyGeneration: Int { get }
    /// Was nur in Lichtstand liegt.
    var phoneBody: [BodyResult] { get }
    /// Ändert und sichert. Kehrt erst zurück, wenn es auf der Platte steht.
    func changePhoneBody(_ change: (inout [BodyResult]) -> Void) async throws
    func beginBodyWrite() -> RecordCache.Ticket
    /// `result`: steht jetzt in Apple Health. `changed`: Dort ist etwas anders, die Messwerte müssen neu geladen werden.
    func endBodyWrite(_ ticket: RecordCache.Ticket, _ result: BodyResult?, changed: Bool)
}

/// Einträge zuerst sicher in Lichtstand, dann in Apple Health. Dort liegt danach der einzige Stand, sonst zählte ein Wert doppelt.
/// Alles läuft nacheinander: Sonst reichte das Laden im Hintergrund einen Wert nach, den jemand gerade löscht.
@MainActor public final class BodyBook {
    public struct Outcome: Sendable {
        /// Schon vorhanden und deshalb nicht noch einmal eingetragen.
        public var known: [BodyResult] = []
        /// Warum etwas nur in Lichtstand liegt. `nil` auch, wenn nie gefragt wurde.
        public var problem: (any Error)?
        public init() {}
    }

    private let store: any BodyStore
    private weak var host: (any BodyHost)?
    private var last: Task<Void, Never>?
    /// Gerade eingetragen, aber noch nicht mit Apple Health verglichen. Das Nachreichen lässt sie liegen.
    private var unchecked: Set<UUID> = []

    public init(store: any BodyStore, host: any BodyHost) { self.store = store; self.host = host }

    private func inTurn<Value: Sendable>(_ work: @escaping @MainActor () async throws -> Value) async throws -> Value {
        let before = last
        let task = Task { @MainActor in
            await before?.value
            return try await work()
        }
        last = Task { _ = try? await task.value }
        return try await task.value
    }

    /// Beim ersten Eintrag einer Art fragt iOS nach dem Recht. Vor `add` aufrufen, solange die Eintragsseite offen ist: Über einem Blatt, das gerade
    /// schließt, ginge der Dialog verloren. Liefert, warum das Fragen scheiterte.
    public func ask(for results: [BodyResult]) async -> (any Error)? {
        guard let host, !host.isBodyDemo else { return nil }
        let groups = Set(results.compactMap(\.kind.healthGroup))
        guard !groups.isEmpty, await store.needsBodyAccess(groups) else { return nil }
        do { try await store.requestBodyAccess(groups); return nil } catch { return error }
    }

    /// Sichert sofort dort, wo die Person gerade ist, eigene Daten oder Beispiel. Erst danach wird mit Apple Health verglichen und dorthin geschrieben.
    /// Beginnt währenddessen das Beispiel, bleibt der Wert bei den eigenen und wird später nachgereicht. Wirft nur, wenn das Sichern scheitert.
    public func add(_ new: [BodyResult]) async throws -> Outcome {
        guard let host else { return Outcome() }
        let generation = host.bodyGeneration
        var known: [BodyResult] = [], fresh: [BodyResult] = []
        for result in new {
            // Gleiche Kennung: aus demselben Dokument schon einmal eingelesen, vielleicht mit anderer Uhrzeit.
            if (host.phoneBody + fresh).contains(where: { $0.id == result.id || result.isSameMeasurement(as: $0) }) { known.append(result) } else { fresh.append(result) }
        }
        var early = Outcome()
        early.known = known
        guard !fresh.isEmpty else { return early }
        let added = fresh, ids = Set(added.map(\.id)), start = early
        unchecked.formUnion(ids)
        defer { unchecked.subtract(ids) }
        try await host.changePhoneBody { $0 += added }
        guard !host.isBodyDemo else { return start }
        return try await inTurn { [self] () async throws -> Outcome in
            var outcome = start
            guard let host = self.host else { return outcome }
            for result in added where result.kind.healthGroup != nil {
                // Lässt sich Apple Health nicht lesen, zählt nur, was hier bekannt ist.
                let others = (try? await store.body(like: result.standard)) ?? []
                guard host.bodyGeneration == generation else { return outcome }
                guard others.contains(where: { $0.id == result.id || result.isSameMeasurement(as: $0) }) else { continue }
                outcome.known.append(result)
                try await host.changePhoneBody { list in list.removeAll { $0.id == result.id } }
            }
            guard host.bodyGeneration == generation else { return outcome }
            unchecked.subtract(ids)
            outcome.problem = await handOverAll(of: ids)
            return outcome
        }
    }

    /// Reicht nach, was bisher nur in Lichtstand liegt. Fragt nie und meldet nichts.
    public func handOver() async { try? await inTurn { [self] () async throws -> Void in _ = await handOverAll(of: nil) } }

    /// Der erste Fehler unter `ids`, außer wenn nie nach dem Recht gefragt wurde.
    private func handOverAll(of ids: Set<UUID>?) async -> (any Error)? {
        guard let host, !host.isBodyDemo else { return nil }
        var first: (any Error)?
        for result in host.phoneBody where result.kind.healthGroup != nil && !unchecked.contains(result.id) {
            // Inzwischen alles gelöscht oder Beispieldaten an.
            guard !host.isBodyDemo, host.phoneBody.contains(result) else { continue }
            // Nachgereicht wird oft viel später. Hat eine andere App denselben Wert inzwischen gebracht, stünde er sonst zweimal da.
            if ids == nil, let others = try? await store.body(like: result.standard), others.contains(where: { $0.id != result.id && result.isSameMeasurement(as: $0) }) {
                guard !host.isBodyDemo else { return first }
                try? await host.changePhoneBody { $0.removeAll { $0 == result } }
                continue
            }
            guard !host.isBodyDemo, host.phoneBody.contains(result) else { continue }
            let ticket = host.beginBodyWrite()
            do { try await store.saveBody(result.standard) }
            catch {
                host.endBodyWrite(ticket, nil, changed: false)
                if first == nil, ids?.contains(result.id) == true, !store.isNeverAsked(error) { first = error }
                continue
            }
            host.endBodyWrite(ticket, result.standard, changed: true)
            // Scheitert das Sichern, steht derselbe Eintrag beim nächsten Start noch hier und wird mit gleicher Kennung ersetzt statt verdoppelt.
            do { try await host.changePhoneBody { $0.removeAll { $0 == result } } } catch { if first == nil { first = error } }
        }
        return first
    }

    /// Ändert einen eigenen Eintrag dort, wo er liegt. Bei einem Fehler bleibt der alte stehen.
    public func change(_ id: UUID, to new: BodyResult) async throws {
        let generation = host?.bodyGeneration
        try await inTurn { [self] () async throws -> Void in
            guard let host, host.bodyGeneration == generation else { return }
            if let old = host.phoneBody.first(where: { $0.id == id }) {
                do { try await host.changePhoneBody { list in if let index = list.firstIndex(where: { $0.id == id }) { list[index] = new } } }
                catch {
                    // Im Speicher steht schon der neue. Die Meldung sagt, es gelte der alte, also zurück.
                    try? await host.changePhoneBody { list in if let index = list.firstIndex(where: { $0.id == id }) { list[index] = old } }
                    throw error
                }
                _ = await handOverAll(of: nil)
            } else {
                let ticket = host.beginBodyWrite()
                do { try await store.saveBody(new.standard) } catch { host.endBodyWrite(ticket, nil, changed: false); throw error }
                host.endBodyWrite(ticket, nil, changed: true)
            }
        }
    }

    public func remove(_ result: BodyResult) async throws {
        let generation = host?.bodyGeneration
        try await inTurn { [self] () async throws -> Void in
            guard let host, host.bodyGeneration == generation else { return }
            // Auch wenn er nur hier zu stehen scheint: Brach die App nach dem Schreiben ab, liegt er schon in Apple Health.
            if !host.isBodyDemo, result.kind.healthGroup != nil {
                let isHere = host.phoneBody.contains { $0.id == result.id }, ticket = host.beginBodyWrite()
                do { try await store.deleteBody(result); host.endBodyWrite(ticket, nil, changed: true) }
                catch { host.endBodyWrite(ticket, nil, changed: false); if !isHere { throw error } }
            }
            // Lag er nur in Apple Health, ist er jetzt weg. Ein Fehler beim Sichern hier behauptete sonst das Gegenteil.
            guard let old = host.phoneBody.first(where: { $0.id == result.id }) else { return }
            do { try await host.changePhoneBody { $0.removeAll { $0.id == old.id } } }
            catch { try? await host.changePhoneBody { $0.append(old) }; throw error }
        }
    }

    /// Eigene Einträge, neueste zuerst. Lässt sich Apple Health nicht lesen, fehlen dessen Einträge und `problem` sagt warum.
    public func entries() async -> (entries: [BodyEntry], problem: (any Error)?) {
        let list = try? await inTurn { [self] () async throws -> ([BodyEntry], (any Error)?) in
            guard let host else { return ([], nil) }
            var found: [BodyEntry] = [], problem: (any Error)?
            if !host.isBodyDemo { do { found = try await store.ownBody().map { BodyEntry($0, .health) } } catch { problem = error } }
            // Steht einer noch an beiden Orten, gilt der in Lichtstand: Er ist gleich alt oder neuer.
            let here = host.phoneBody, ids = Set(here.map(\.id))
            let all = here.map { BodyEntry($0, .phone) } + found.filter { !ids.contains($0.id) }
            return (all.sorted { ($0.result.date, $0.id.uuidString) > ($1.result.date, $1.id.uuidString) }, problem)
        }
        return (list?.0 ?? [], list?.1)
    }
}

public extension BodyStore {
    /// Ohne HealthKit gibt es diesen Fall nicht.
    func isNeverAsked(_ error: any Error) -> Bool { (error as? any BodyAccessProblem)?.isNeverAsked == true }
}
/// Damit der Rechenkern „nie gefragt“ von „abgelehnt“ unterscheiden kann.
public protocol BodyAccessProblem: Error { var isNeverAsked: Bool { get } }
