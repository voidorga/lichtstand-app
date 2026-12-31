import LichtstandKit
import LichtstandUI
import SwiftUI

/// Ablauf der Seite „Berechnen“: halten, füllen, Rechenweg zeigen, an die Ziele übergeben. Die Zeiten stehen in `GoalShow`, die Zahlen in `GoalSteps`.
@MainActor @Observable final class Berechnung {
    enum Phase { case idle, holding, filling, showing, done }
    /// Ein Wert ist in der Kugel angekommen.
    struct Strike: Identifiable { let id: Int, date: Date }

    private(set) var phase = Phase.idle
    /// Womit gerade gerechnet wird, fest vom Beginn bis zur Karte „Ziele“. Liest Apple Health so lange, wechselten sonst Angaben und Zahlen mittendrin.
    private(set) var suggestion: GoalSuggestion?
    /// So viele Werte sind schon in der Kugel.
    private(set) var taken = 0
    private(set) var strikes: [Strike] = []
    /// Wohin der Finger die Kugel geholt hat. `nil`: Sie steht auf ihrem Platz.
    private(set) var place: CGPoint?
    /// Ohne Halten gestartet, Loslassen bricht dann nichts ab.
    private(set) var isFree = false
    private(set) var showingSince = Date.distantPast
    private(set) var ticks = 0
    private(set) var hasResult = false
    private(set) var isSplit = false
    /// Die Ziele stehen und nehmen Tipps an.
    private(set) var isOpen = false
    /// Mitte der großen Zahl, in den Maßen des Bildschirms. Von dort wandert sie in die Karte „Ziele“.
    var numberPlace: CGPoint?
    /// Die Karte „Ziele“ zeigt die Zahl jetzt selbst.
    var isHandedOver = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var returned = Date.distantPast

    /// Die Seite ist noch zu sehen, auch wenn schon die Ziele darüberstehen.
    var isVisible: Bool { phase != .done || !isOpen }
    /// Der Kopf der Einrichtung weicht der goldenen Seite.
    var coversHeader: Bool { phase == .filling || phase == .showing }

    func reset() {
        task?.cancel(); task = nil
        phase = .idle; suggestion = nil; taken = 0; strikes = []; place = nil; isFree = false; ticks = 0; hasResult = false; isSplit = false; isOpen = false; numberPlace = nil; isHandedOver = false
    }

    /// `done`: Die goldene Seite gibt an die Ziele ab.
    func begin(_ suggestion: GoalSuggestion, at place: CGPoint? = nil, isFree: Bool = false, done: @escaping () -> Void) {
        guard phase == .idle, !self.isFree, let count = GoalSteps(suggestion.plan)?.values.count else { return }
        task?.cancel(); self.isFree = isFree; self.suggestion = suggestion
        task = Task {
            do {
                // Fliegen die Werte nach dem Loslassen noch zurück, erst ankommen lassen.
                try await sleep(until: GoalShow.back, since: returned)
                self.place = place; phase = .holding
                var start = Date()
                for index in 0..<count {
                    try await sleep(until: GoalShow.arrival(index), since: start)
                    taken = index + 1; strikes.append(Strike(id: index, date: Date())); Haptic.strike.play()
                    #if DEBUG
                    if index == 0, Pruefansicht.holdsValues { let from = Date(); await Halt.werte.wait(); start += Date().timeIntervalSince(from) }
                    #endif
                }
                try await Task.sleep(for: .seconds(GoalShow.rest))
                phase = .filling; Haptic.burst.play()
                try await Task.sleep(for: .seconds(GoalShow.filling))
                start = Date(); showingSince = start; phase = .showing
                for tick in GoalShow.ticks {
                    try await sleep(until: tick, since: start); ticks += 1; Haptic.tap.play()
                    #if DEBUG
                    if ticks == 1 || ticks.isMultiple(of: 2) { start += await held() }
                    #endif
                }
                try await sleep(until: GoalShow.result, since: start); hasResult = true
                try await sleep(until: GoalShow.split, since: start); isSplit = true
                #if DEBUG
                start += await held()
                #endif
                try await sleep(until: GoalShow.end, since: start); phase = .done; done()
                try await Task.sleep(for: .seconds(GoalShow.settling)); isOpen = true
            } catch {}
        }
    }

    /// Finger weg, bevor alles in der Kugel ist: Die Werte fliegen zurück.
    func release() {
        guard !isFree, phase == .idle || phase == .holding else { return }
        task?.cancel()
        suggestion = nil
        guard phase == .holding else { return }
        returned = Date(); phase = .idle; taken = 0; strikes = []; place = nil
    }

    #if DEBUG
    /// Mit `-rechenweg-haelt` bleibt die Seite nach einem, zwei und vier Schritten und nach der Aufteilung stehen, bis der Test ruft. Danach geht es ohne Sprung weiter.
    private func held() async -> TimeInterval {
        guard Pruefansicht.holdsSteps else { return 0 }
        let start = Date(); await Halt.rechenweg.wait()
        let gone = Date().timeIntervalSince(start); showingSince += gone
        return gone
    }
    #endif

    private func sleep(until time: Double, since start: Date) async throws {
        let rest = time - Date().timeIntervalSince(start)
        if rest > 0 { try await Task.sleep(for: .seconds(rest)) } else { try Task.checkCancellation() }
    }
}
