import ActivityKit
import Foundation
import LichtstandKit

/// Live-Aktivität des laufenden Krafttrainings auf Sperrbildschirm und Dynamic Island.
/// Hat der Nutzer Live-Aktivitäten ausgeschaltet, passiert nichts.
@MainActor
enum KraftAnzeige {
    /// Kommt iOS mit dem Zeichnen nicht nach, fallen überholte Stände weg. Der neueste geht immer hinaus.
    private static var outbox = ActivityOutbox<KraftStand>()
    /// Änderungen laufen nacheinander, damit keine ältere eine neuere überschreibt.
    private static var queue: Task<Void, Never>?
    /// Schon zum Beenden vorgemerkt. Bis dahin führt iOS sie noch als laufend, ein neuer Stand verschwände dort aber mit ihnen.
    private static var ended: Set<String> = []

    private static func isRunning(_ activity: Activity<KraftAktivitaetAttribute>) -> Bool { activity.activityState != .ended && activity.activityState != .dismissed }
    private static func running(_ id: UUID) -> Activity<KraftAktivitaetAttribute>? {
        Activity<KraftAktivitaetAttribute>.activities.first { $0.attributes.sessionID == id && isRunning($0) && !ended.contains($0.id) }
    }

    /// Veraltet ist der Stand, sobald sich ohne die App etwas ändert, etwa am Pausenende. Dann zeichnet iOS von selbst neu, auch wenn die App schläft.
    private static func content(_ stand: KraftStand) -> ActivityContent<KraftStand> {
        ActivityContent(state: stand, staleDate: stand.changes)
    }

    /// Übernimmt eine Aktivität, die einen Neustart der App überlebt hat, oder beginnt eine neue. `false`: iOS lehnt sie gerade ab, später klappt es vielleicht.
    static func start(_ session: StrengthSession, stand: KraftStand) -> Bool {
        end(except: session.id)
        if running(session.id) != nil { outbox.forget(session.id); update(session.id, stand: stand); return true }
        // Nach acht Stunden beendet iOS sie selbst und lässt ihr letztes Bild noch stehen. Neben der neuen stünde dann eine alte.
        finish(Activity<KraftAktivitaetAttribute>.activities.filter { !isRunning($0) })
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return true }
        let attributes = KraftAktivitaetAttribute(session)
        // Lehnt das System ab, etwa weil die App im Hintergrund ist oder zu viele Aktivitäten laufen, geht das Training ohne Anzeige weiter.
        guard (try? Activity.request(attributes: attributes, content: content(stand), pushType: nil)) != nil else { return false }
        outbox.begin(session.id, with: stand)
        return true
    }

    static func isShown(_ id: UUID) -> Bool { running(id) != nil }

    static func update(_ id: UUID, stand: KraftStand) {
        guard running(id) != nil, outbox.put(stand, for: id) else { return }
        // Welcher Stand der neueste ist und welche Aktivität ihn bekommt, zählt erst, wenn dieser Auftrag dran ist.
        enqueue { if let stand = outbox.take(id) { await running(id)?.update(content(stand)) } }
    }

    /// Beendet alle Aktivitäten außer der zur offenen Einheit. `nil` beendet alle.
    static func end(except id: UUID?) {
        outbox.keep(only: id)
        finish(Activity<KraftAktivitaetAttribute>.activities.filter { $0.attributes.sessionID != id })
    }

    /// Kehrt zurück, wenn iOS alles bis hierher angenommen hat.
    static func settled() async { await queue?.value }

    private static func finish(_ old: [Activity<KraftAktivitaetAttribute>]) {
        guard !old.isEmpty else { return }
        ended.formUnion(old.map(\.id))
        enqueue { for activity in old { await activity.end(nil, dismissalPolicy: .immediate) } }
    }

    private static func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task { await previous?.value; await work() }
    }
}
