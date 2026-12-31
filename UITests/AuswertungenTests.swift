import XCTest

/// Auswertungen im Bereich Fitness: Trainingsbelastung, Muskeln, Ausdauer und Krafttraining, mit und ohne Werte.
@MainActor
final class AuswertungenTests: XCTestCase {
    private static let screens = ["trainingsbelastung", "trainingsbelastungCardio", "muskeln", "muskelnSaetze", "ausdauer", "krafttraining"]
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    override func setUp() { continueAfterFailure = true }

    func testSeiten() { showScreens(Self.screens + ["kraftMaximum"], pages: 3, prefix: "auswertung-", options: ["-umbruch"]) }

    func testGrosseSchrift() { showScreens(Self.screens, pages: 5, prefix: "auswertung-gross-", options: ["-umbruch"] + Self.large) }
    func testGroessteSchrift() { showScreens(["trainingsbelastung", "muskeln", "krafttraining"], pages: 4, prefix: "auswertung-riesig-", options: ["-umbruch"] + Self.largest) }

    /// Ohne eigene Daten steht nirgends ein geratener Wert, und jeder Knopf ist da.
    func testLeer() {
        let texts = ["trainingsbelastung": ["Noch keine Belastung", "Training starten", "Früheres Training nachtragen"], "muskeln": ["Noch keine Muskeln trainiert", "Training starten", "Früheres Training nachtragen"],
                     "ausdauer": ["Noch keine Ausdauer", "Zugriff prüfen", "Ausdauer nachtragen"], "krafttraining": ["Noch kein Krafttraining", "Training starten", "Früheres Training nachtragen"]]
        for screen in ["trainingsbelastung", "muskeln", "ausdauer", "krafttraining"] {
            for (name, size) in [("", []), ("-gross", Self.large)] {
                let user = Bediener(screen, options: ["-frisch", "-eigene", "-zugriffgefragt", "-umbruch"] + size)
                for text in texts[screen] ?? [] { user.expectBelow(text) }
                user.app.swipeDown(velocity: .fast); user.settle()
                XCTAssertTrue(user.smallTargets().isEmpty, "Zu kleine Knöpfe auf \(screen)\(name)")
                user.photograph("auswertung-leer-\(screen)\(name)", pages: name.isEmpty ? 1 : 3, in: self)
            }
        }
    }

    /// Jede Seite ist von der Hauptseite aus zu erreichen, und zurück geht es auch.
    func testWege() {
        let user = Bediener("training")
        // Beide Diagramme stehen für VoiceOver einzeln da und stecken in keinem Knopf.
        for chart in ["Fitness und Ermüdung der letzten 90 Tage", "Kraftvolumen der letzten 12 Wochen"] {
            user.expectBelow(chart)
            XCTAssertFalse(user.element(chart, in: .button).exists, "„\(chart)“ steckt in einem Knopf")
        }
        user.app.swipeDown(velocity: .fast); user.app.swipeDown(velocity: .fast); user.settle()
        for (card, title) in [("Verhältnis", "Trainingsbelastung"), ("Ausdauer nach Intensität", "Ausdauer"), ("Muskeln ansehen", "Muskeln"), ("Verlauf ansehen", "Krafttraining")] {
            user.tap(card)
            let bar = user.app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "„\(card)“ öffnet „\(title)“ nicht")
            user.settle()
            user.tap(bar.buttons.firstMatch) { bar.waitForNonExistence(timeout: 10) }
            user.settle()
        }
    }

    /// Umschalten wechselt Kurve, Körperbild und Balken. Die Namen für VoiceOver sagen, was zu sehen ist.
    func testUmschalten() {
        var user = Bediener("trainingsbelastung")
        user.expect("Belastung muskulär in den letzten 30 Tagen")
        user.tap("Cardio"); user.expect("Belastung Cardio in den letzten 30 Tagen"); user.expect("Zählt Dauer und Puls aller Trainings", timeout: 8)

        user = Bediener("muskeln")
        user.expect("Muskelerholung von vorn"); user.expect("Muskelerholung von hinten")
        user.tap("Sätze"); user.expect("Sätze je Muskel von vorn")

        user = Bediener("krafttraining")
        user.expect("Bewegtes Gewicht je Woche"); user.expect("je Woche, ab Montag")
        for (period, step) in [("7 Tage", "Tag"), ("Jahr", "Monat"), ("3 Monate", "Woche")] {
            user.tap(period); user.expect("Bewegtes Gewicht je \(step)"); user.settle()
            user.photograph("auswertung-kraft-\(step.lowercased())-\(period.prefix(1).lowercased())", in: self)
        }
        user.tap("Dauer"); user.expect("Dauer je Woche")
        user.tap("1RM"); user.expect("Geschätztes Maximum je Woche")

        user = Bediener("ausdauer")
        user.expect("Kilometer je Woche")
        user.tap("Jahr"); user.expect("Kilometer je Monat"); user.settle(); user.photograph("auswertung-ausdauer-jahr", in: self)
    }
}
