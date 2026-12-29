import Foundation

/// Weg zu einem Dienst von iOS, der vielleicht lange nicht antwortet. Jeder Aufruf läuft neben dem Hauptthread, einer nach dem anderen und
/// in der Reihenfolge, in der er kam. Wer ihn abschickt, wartet nie darauf.
@MainActor
public final class ServiceLine {
    private let queue: DispatchQueue
    private var last: Task<Void, Never>?

    public init(_ name: String) { queue = DispatchQueue(label: "lichtstand.\(name)", qos: .userInitiated) }

    /// Ein Aufruf ohne Antwort. Kehrt sofort zurück.
    public func send(_ call: @escaping @Sendable () -> Void) { queue.async(execute: call) }

    /// Ein Aufruf mit Antwort. Sie darf auf jedem Thread kommen.
    public func ask<Answer: Sendable>(_ call: @escaping @Sendable (_ done: @escaping @Sendable (Answer) -> Void) -> Void) async -> Answer {
        await withCheckedContinuation { waiting in queue.async { call { waiting.resume(returning: $0) } } }
    }

    /// Mehrere Aufrufe, die zusammengehören. Der nächste Auftrag beginnt erst, wenn dieser fertig ist, sonst stellte ein älterer wieder her,
    /// was ein neuerer eben entfernt hat. Kehrt sofort zurück. Der `Task` endet, wenn auch der letzte Aufruf durch ist.
    @discardableResult
    public func run(_ steps: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let before = last
        let next = Task {
            await before?.value
            await steps()
            let _: Bool = await ask { done in done(true) }
        }
        last = next
        return next
    }
}
