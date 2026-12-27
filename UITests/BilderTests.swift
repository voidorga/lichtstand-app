import XCTest

/// Fotografiert jede Ansicht mit Beispieldaten von oben bis unten und prüft, dass keine abstürzt.
@MainActor
final class BilderTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { showScreens(["heute", "tagebuch", "training", "koerper"], pages: 7) }
    func testTagesdetails() { showScreens(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "puls"], pages: 5) }
    func testWeitereSeiten() { showScreens(["ernaehrung", "einblicke", "verlauf", "trainingsdetail", "einstellungen"], pages: 4) }
    func testWetter() { showScreens(["heute", "training"], pages: 2, prefix: "wetter-", options: ["-wetter"]) }
    func testBlaetter() { showScreens(["start", "eintrag", "assistent", "essen", "nachtragen"], pages: 2) }

    /// Karten der Übersicht mit fehlenden, auffälligen und äußersten Werten, normal und in größter Schrift. Läuft auch auf dem kleinen iPhone.
    func testUebersichtskarten() {
        showScreens(["uebersichtKarten"], pages: 4)
        showScreens(["uebersichtKarten"], pages: 3, prefix: "xxxl-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        showScreens(["uebersichtKarten"], pages: 12, prefix: "riesig-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let user = Bediener("uebersichtKarten"); user.settle()
        user.expect("Ruhepuls, 72 S/min, darüber"); user.expect("Atemfrequenz, keine Daten"); user.expect("Sauerstoffsättigung, 90 %, niedrig")
        // Eine Kachel ohne Wert ist so hoch wie ihre Nachbarin.
        for (left, right) in [("Ruhepuls, 72", "Herzfrequenzvariabilität, 60"), ("Atemfrequenz, keine", "Sauerstoffsättigung, 90"), ("Handgelenktemperatur, 35,5", "Schlafdauer, 10")] {
            let one = user.element(left, in: .button).frame, other = user.element(right, in: .button).frame
            XCTAssertEqual(one.height, other.height, accuracy: 1, "\(left) und \(right) sind verschieden hoch")
            XCTAssertEqual(one.minY, other.minY, accuracy: 1, "\(left) und \(right) stehen nicht nebeneinander")
        }
        user.expectBelow("Heutiger Stress 0, niedrig. Höchster Wert 100, tiefster Wert 0, Durchschnitt 12")
        user.expectBelow("Stress im Schnitt 45, mittel"); user.expectBelow("Heutiger Stress, keine Daten"); user.expectBelow("Energie, keine Daten")
    }

    /// Die Überschrift führt zu allen Vitalwerten, eine Kachel gleich zu ihrem Wert.
    func testVitalkachelnFuehrenWeiter() {
        let user = Bediener("heute")
        user.tap("Alle Vitalwerte öffnen")
        XCTAssertTrue(user.app.navigationBars["Vitalwerte"].waitForExistence(timeout: 8), "Die Seite Vitalwerte öffnet sich nicht")
        user.settle(); user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        user.tap("Atemfrequenz, ")
        XCTAssertTrue(user.app.navigationBars["Atemfrequenz"].waitForExistence(timeout: 8), "Die Seite Atemfrequenz öffnet sich nicht")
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
        user.tap("Ganze Seite"); user.settle(); user.photograph("bausteine-seite", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        XCTAssertTrue(user.element("Ganze Seite", in: .button).exists, "Die Seite fährt nicht wieder herunter")
    }
}
