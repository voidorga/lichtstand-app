import Foundation

/// Der zweite Tipp eines Doppeltipps zählt nicht, wo ein Knopf nach dem ersten schon den nächsten Schritt anbietet. Ein anderer Knopf wirkt sofort.
@MainActor
public final class TapGuard<Button: Hashable & Sendable> {
    /// Der gesperrte Knopf.
    public private(set) var last: Button?
    private var pause: Task<Void, Never>?
    public init() {}

    /// Ob dieser Tipp zählt. Danach ist derselbe Knopf kurz gesperrt.
    public func accepts(_ button: Button) -> Bool {
        guard button != last else { return false }
        last = button
        pause?.cancel()
        // In Stücken statt auf einmal: Stockt die App nach dem ersten Tipp, kommt der zweite später an, und jedes Stück wartet, bis sie wieder reagiert.
        pause = Task { [weak self] in
            for _ in 0..<4 { try? await Task.sleep(for: .milliseconds(100)) }
            if !Task.isCancelled { self?.last = nil }
        }
        return true
    }

    /// Kehrt zurück, sobald der Knopf wieder zählt.
    public func settled() async { await pause?.value }
}
