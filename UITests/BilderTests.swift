import XCTest

/// Fotografiert jede Ansicht mit Beispieldaten von oben bis unten und prüft, dass keine abstürzt.
@MainActor
final class BilderTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { showScreens(["heute", "tagebuch", "training", "koerper"], pages: 7) }
    func testTagesdetails() { showScreens(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "puls"], pages: 5) }
    /// Strich, Punkt und Wert beim Streichen, fest eingeblendet.
    func testStreichen() { showScreens(["erholung", "stress", "belastung", "energie", "puls"], pages: 4, prefix: "streichen-", options: ["-streichen"]) }
    func testWeitereSeiten() { showScreens(["ernaehrung", "einblicke", "verlauf", "trainingsdetail", "einstellungen"], pages: 4) }
    func testWetter() { showScreens(["heute", "training"], pages: 2, prefix: "wetter-", options: ["-wetter"]) }
    func testBlaetter() { showScreens(["start", "eintrag", "assistent", "essen", "nachtragen"], pages: 2) }

    /// Schlafseite: Wachzeit steht immer da, Streichen zeigt Strich und Punkt und öffnet nichts, ein Tipp auf die Karte öffnet den längeren Verlauf.
    func testSchlafseite() {
        var user = Bediener("schlaf", options: ["-streichen"]); user.expect("Schlafphasen", timeout: 20); user.settle()
        user.photograph("schlaf-streichen", pages: 4, in: self)
        user = Bediener("schlaf"); user.expect("Schlafphasen", timeout: 20); user.settle()
        XCTAssertTrue(user.element("der Nacht").exists && user.element("Wach, ").exists, "Die Wachzeit fehlt")
        for (title, page) in [("Schlafkonto der letzten", "Schlafkonto"), ("Schlafwert, 14 Tage", "Schlaf")] {
            let card = user.element(title, in: .button)
            XCTAssertTrue(user.scroll(to: card), "\(title): Die Karte fehlt oder ist kein Knopf"); user.settle()
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.6)), withVelocity: .slow, thenHoldForDuration: 0.3)
            user.settle(); XCTAssertFalse(user.element("3 Monate").exists, "\(title): Streichen öffnet den Verlauf")
            user.tap(card); user.expect("3 Monate"); user.settle(); user.photograph("verlauf-\(page)", in: self)
            user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        }
    }

    /// Gemeinsame Bausteine: Streichen zeigt den Wert, ein kurzer Tipp öffnet trotzdem die Karte darunter, und die Blätter kommen und gehen.
    func testBausteine() {
        let user = Bediener("bausteine"); user.settle(); user.photograph("bausteine-oben", in: self)
        user.tap("Erklärung zu Vitalwerte"); user.expect("Der farbige Teil"); user.settle(); user.photograph("bausteine-erklaerung", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        let card = user.app.descendants(matching: .any)["tippkarte"].firstMatch
        XCTAssertTrue(user.reach(card), "Die Karte ist nicht zu sehen")
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)).press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)), withVelocity: .slow, thenHoldForDuration: 0.1)
        user.expect("Züge 1, geöffnet 0")
        user.tap(card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        user.expect("Züge 1, geöffnet 1")
        // Halten ohne Bewegung zeigt den Wert und öffnet die Karte beim Loslassen nicht.
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7)).press(forDuration: 0.8)
        user.expect("Züge 2, geöffnet 1")
        user.settle(); user.photograph("bausteine-mitte", in: self)
        user.tap("Kleines Blatt"); user.expect("300 ml"); user.settle(); user.photograph("bausteine-blatt", in: self)
        user.tap("Eintragen"); user.settle()
        user.photograph("bausteine-unten", in: self)
        user.tap("Festes Blatt"); user.expect("Letzte Nacht"); user.settle(); user.photograph("bausteine-fest", in: self)
        XCTAssertTrue(user.app.buttons["Abbrechen"].firstMatch.exists, "Das X verwirft hier etwas und heißt trotzdem nicht „Abbrechen“")
        user.tap("Überspringen"); user.settle()
        user.tap("Ganze Seite"); user.settle(); user.photograph("bausteine-seite", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        XCTAssertTrue(user.element("Ganze Seite", in: .button).exists, "Die Seite fährt nicht wieder herunter")

        // In großer Schrift braucht der Wert über dem Diagramm mehr Platz, und in den Kacheln darf nichts mit „…“ enden.
        for (size, name) in [("UICTContentSizeCategoryXXXL", "gross"), ("UICTContentSizeCategoryAccessibilityXXXL", "groesste")] {
            let large = Bediener("bausteine", options: ["-UIPreferredContentSizeCategoryName", size])
            large.settle()
            for part in 1...3 { large.photograph("bausteine-\(name)-\(part)", in: self); large.app.swipeUp(); large.settle() }
            // Fest stehende Handlungen sind ohne Rollen zu sehen, auch wenn der Inhalt nicht ganz passt.
            large.tap("Festes Blatt"); large.expect("Letzte Nacht"); large.settle(); large.photograph("bausteine-\(name)-fest", in: self)
            XCTAssertTrue(large.element("Überspringen", in: .button).isHittable, "„Überspringen“ ist in Größe \(name) nicht zu sehen")
        }
    }
}
