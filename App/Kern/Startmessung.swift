import Foundation
import OSLog
import SwiftUI

/// Misst, wann beim Start was zu sehen ist. Im Protokoll (Kategorie „Start“) stehen nur Zeiten, nie Werte.
@MainActor
enum Startmessung {
    enum Step: String { case ownData = "Eigene Daten gelesen", appShown = "App zu sehen", healthRead = "Apple Health gelesen", valuesShown = "Werte zu sehen" }

    private static let log = Logger(subsystem: "Lichtstand", category: "Start")
    private static let signposter = OSSignposter(subsystem: "Lichtstand", category: "Start")
    private static var start: ContinuousClock.Instant?
    /// Gemessen werden der Start und das erste Laden nach der Einrichtung, nicht jedes spätere.
    private(set) static var times: [(step: Step, milliseconds: Int)] = []

    static func begin() { start = .now; times = [] }

    static func mark(_ step: Step) {
        guard let start, !times.contains(where: { $0.step == step || $0.step == .valuesShown }) else { return }
        let time = Int((ContinuousClock.now - start) / .milliseconds(1))
        times.append((step, time))
        signposter.emitEvent("Start", "\(step.rawValue, privacy: .public)")
        log.notice("\(step.rawValue, privacy: .public) nach \(time) ms")
    }
}

#if DEBUG
/// Unsichtbare Zeile für den Bedientest, mit `-startzeiten`. Erscheint, sobald alles geladen ist.
struct Startzeiten: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if Pruefansicht.arguments.contains("-startzeiten"), model.phase != .loading {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().allowsHitTesting(false)
                .accessibilityLabel("Beim Start: " + Startmessung.times.map { "\($0.step.rawValue) \($0.milliseconds) ms" }.joined(separator: ", "))
        }
    }
}
#endif
