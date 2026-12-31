import Foundation
import Testing
@testable import LichtstandKit

@MainActor @Suite struct DoppeltippTests {
    /// Hält den Hauptthread an, wie eine App unter Last.
    private func stall(_ seconds: TimeInterval) { Thread.sleep(forTimeInterval: seconds) }

    @Test func zweiterTippZaehltNicht() async {
        let taps = TapGuard<String>()
        let first = taps.accepts("Leiste"), second = taps.accepts("Leiste"), other = taps.accepts("Satz 1")
        #expect(first && !second && other, "Ein anderer Knopf wirkt sofort")
        await taps.settled()
        let later = taps.accepts("Satz 1")
        #expect(later, "Ein gewollter nächster Tipp zählt wieder")
    }

    /// Eine Frist nur nach der Uhr wäre hier schon um, obwohl die App den zweiten Tipp erst jetzt sieht (PR 103).
    @Test func zaehltAuchNachEinemStockenNicht() async {
        let taps = TapGuard<String>()
        _ = taps.accepts("Leiste")
        await Task.yield()
        stall(0.8)
        await Task.yield()
        let late = taps.accepts("Leiste")
        #expect(!late)
        await taps.settled()
        let later = taps.accepts("Leiste")
        #expect(later)
    }

    /// Das Ende einer alten Sperre löst keine neue.
    @Test func neueSperreGiltGanz() async {
        let taps = TapGuard<String>()
        _ = taps.accepts("Satz 1")
        try? await Task.sleep(for: .milliseconds(150))
        _ = taps.accepts("Satz 2")
        #expect(taps.last == "Satz 2")
        await taps.settled()
        #expect(taps.last == nil)
    }
}
