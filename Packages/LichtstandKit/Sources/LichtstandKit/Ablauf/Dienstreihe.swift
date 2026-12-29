import Foundation

/// Gilt, bis zum selben Thema ein neuerer Auftrag beginnt. Vor jedem Schreiben nachsehen.
@MainActor
public final class Turn { public fileprivate(set) var isCurrent = true }

/// Je Thema zählt nur der letzte Auftrag, auch wenn ein älterer noch auf eine Antwort wartet.
@MainActor
public final class Turns<Topic: Hashable> {
    private var latest: [Topic: Turn] = [:]
    public init() {}
    public func begin(_ topic: Topic) -> Turn {
        let turn = Turn()
        latest[topic]?.isCurrent = false; latest[topic] = turn
        return turn
    }
}

/// Weg zu einem Dienst von iOS, der vielleicht lange oder nie antwortet. Jeder Aufruf läuft neben dem Hauptthread und in der Reihenfolge,
/// in der er kam. Kein Auftrag wartet auf einen anderen: Ein neuerer zum selben Thema gilt sofort, der ältere schreibt dann nichts mehr.
@MainActor
public final class ServiceLine<Topic: Hashable> {
    private let queue: DispatchQueue, turns = Turns<Topic>()
    private let began: @MainActor () -> Void, drained: @MainActor () -> Void
    private var open = 0

    /// `began` kommt sofort bei jedem Aufruf, `drained`, sobald keiner mehr offen ist.
    public init(_ name: String, began: @escaping @MainActor () -> Void = {}, drained: @escaping @MainActor () -> Void = {}) {
        queue = DispatchQueue(label: "lichtstand.\(name)", qos: .userInitiated); self.began = began; self.drained = drained
    }

    public func begin(_ topic: Topic) -> Turn { turns.begin(topic) }

    /// Schreibt ohne Antwort und kehrt sofort zurück. Ein überholter Auftrag schreibt nichts.
    public func send(_ turn: Turn, _ call: @escaping @Sendable () -> Void) {
        guard turn.isCurrent else { return }
        hold()
        queue.async { call(); Task { @MainActor in self.release() } }
    }

    /// Schreibt mit Antwort, `nil` für einen überholten Auftrag.
    public func ask<Answer: Sendable>(_ turn: Turn, _ call: @escaping @Sendable (_ done: @escaping @Sendable (Answer) -> Void) -> Void) async -> Answer? {
        guard turn.isCurrent else { return nil }
        return await ask(call)
    }

    /// Liest. Die Antwort darf auf jedem Thread kommen.
    public func ask<Answer: Sendable>(_ call: @escaping @Sendable (_ done: @escaping @Sendable (Answer) -> Void) -> Void) async -> Answer {
        hold(); defer { release() }
        return await withCheckedContinuation { waiting in queue.async { call { waiting.resume(returning: $0) } } }
    }

    /// Mehrere Aufrufe, die zusammengehören. Kehrt sofort zurück, der `Task` endet, wenn auch der letzte Aufruf durch ist.
    @discardableResult
    public func run<Value: Sendable>(_ topic: Topic, _ steps: @escaping @MainActor (Turn) async -> Value) -> Task<Value, Never> {
        let turn = begin(topic)
        hold()
        return Task {
            defer { release() }
            let value = await steps(turn)
            let _: Bool = await ask { done in done(true) }
            return value
        }
    }

    private func hold() { open += 1; began() }
    private func release() { open -= 1; if open == 0 { drained() } }
}
