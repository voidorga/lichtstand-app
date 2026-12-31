import Foundation
import LichtstandKit

/// Nimmt Tipps aus der Live-Aktivität an, auch wenn iOS die App dafür erst im Hintergrund startet. Danach läuft alles über `KraftSteuerung`,
/// dieselbe wie auf der Trainingsseite.
@MainActor
enum KraftFern {
    static func connect(_ model: AppModel) {
        KraftIntent.handler = { button, id in await press(button, in: id, model) }
    }

    private static func press(_ button: KraftKnopf, in id: UUID, _ model: AppModel) async {
        await ownData(model)
        // Ungelesene Daten sagen nicht, ob es das Training noch gibt. Dann bleibt alles, wie es ist.
        guard model.isFullyLoaded else { return }
        TrainingAblauf.shared.follow(model)
        guard let control = TrainingAblauf.shared.control, control.id == id, !control.isClosed else { return KraftAnzeige.end(except: model.openSession?.id) }
        control.press(button)
        // Nach acht Stunden hat iOS die Anzeige beendet, ihr letztes Bild steht aber noch da. Wer darauf tippt, bekommt eine neue.
        if !KraftAnzeige.isShown(id) { control.showActivity() }
        // Sobald diese Funktion endet, darf iOS die App wieder anhalten. Bis dahin müssen Datei und Anzeige stimmen.
        try? await model.saveNow()
        await control.displayed()
    }

    /// Im Hintergrund gestartet gibt es noch keine Seite, die das Laden anstößt. Gewartet wird nur auf die eigenen Daten, nicht auf Apple Health.
    private static func ownData(_ model: AppModel) async {
        func isThere() -> Bool { model.phase != .loading || model.awaitsFirstValues }
        guard !isThere() else { return }
        Task { await model.start() }
        for _ in 0..<200 where !isThere() { try? await Task.sleep(for: .milliseconds(50)) }
    }
}
