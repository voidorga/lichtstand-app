import AppIntents
import Foundation
import LichtstandKit

/// Ein Tipp auf einen Knopf der Live-Aktivität. iOS führt ihn im Prozess der App aus und startet sie dafür notfalls im Hintergrund.
/// Die Datei liegt in App und Widgets, sonst fände iOS die Aktion auf einer der beiden Seiten nicht. Was der Tipp bewirkt, weiß nur `KraftFern` in der App.
struct KraftIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Training steuern"
    /// Kein Kurzbefehl: Die Knöpfe gibt es nur neben dem laufenden Training.
    static let isDiscoverable = false

    @Parameter(title: "Schritt") var step: String
    @Parameter(title: "Training") var session: String

    init() {}
    init(_ button: KraftKnopf, session: UUID) { step = button.code; self.session = session.uuidString }

    /// Setzt die App beim Start. In den Widgets bleibt es leer.
    @MainActor static var handler: (@MainActor (KraftKnopf, UUID) async -> Void)?

    @MainActor func perform() async throws -> some IntentResult {
        if let button = KraftKnopf(code: step), let id = UUID(uuidString: session) { await Self.handler?(button, id) }
        return .result()
    }
}
