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

    /// Der Start mit eigenen Daten, an beiden Stellen angehalten: erst das Logo, dann die App mit Platzhaltern, dann die Seiten. Mit Beispieldaten bleibt das Logo bis zum Ende.
    func testLaden() {
        let user = Bediener("heute", options: ["-eigene", "-laden-haelt"]), logo = user.app.otherElements["Lichtstand lädt"], grey = user.app.otherElements["Wird geladen"].firstMatch
        XCTAssertTrue(logo.waitForExistence(timeout: 30), "Der Ladebildschirm fehlt"); user.photograph("laden-logo", in: self)
        Bediener.release(.laden)
        XCTAssertTrue(grey.waitForExistence(timeout: 30), "Die Platzhalter fehlen, während Apple Health liest")
        XCTAssertTrue(logo.waitForNonExistence(timeout: 10), "Der Ladebildschirm bleibt über der App stehen")
        user.photograph("laden-heute", in: self)
        // Der Titel oben, nicht der gleichnamige Knopf unten.
        func top(_ title: String) -> CGFloat { user.app.staticTexts.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex.map(\.frame.midY).min() ?? 0 }
        var tops: [String: CGFloat] = [:]
        for (tab, name) in [("Journal", "tagebuch"), ("Fitness", "training"), ("Biologie", "koerper")] {
            user.tap(user.app.tabBars.buttons[tab]); XCTAssertTrue(user.app.tabBars.buttons[tab].isSelected, "\(tab) öffnet sich beim Laden nicht")
            XCTAssertTrue(grey.waitForExistence(timeout: 10), "\(tab) zeigt keinen Platzhalter"); user.photograph("laden-\(name)", in: self)
            if tab != "Biologie" { tops[tab] = top(tab); XCTAssertGreaterThan(top(tab), 0, "\(tab): Der Titel fehlt beim Laden") }
        }
        user.tap(user.app.tabBars.buttons["Eintragen"]); user.expect("Fertig")
        XCTAssertFalse(user.element("0 ml").exists, "Vor den ersten Werten steht dort eine falsche Summe"); user.photograph("laden-eintrag", in: self)
        Bediener.release(.laden)
        XCTAssertTrue(grey.waitForNonExistence(timeout: 30), "Die Platzhalter bleiben stehen")
        user.settle(); user.photograph("laden-eintrag-fertig", in: self)
        user.tap("Fertig"); user.settle(); user.photograph("laden-koerper-fertig", in: self)
        for (tab, name) in [("Journal", "tagebuch"), ("Fitness", "training")] {
            user.tap(user.app.tabBars.buttons[tab]); user.settle(); user.photograph("laden-\(name)-fertig", in: self)
            XCTAssertEqual(top(tab), tops[tab] ?? 0, accuracy: 2, "\(tab): Der Inhalt springt, wenn die Werte da sind")
        }

        let sample = Bediener("heute", options: ["-laden-haelt"])
        XCTAssertTrue(sample.app.otherElements["Lichtstand lädt"].waitForExistence(timeout: 30)); XCTAssertFalse(grey.exists, "Beispieldaten zeigen keine Platzhalter")
        Bediener.release(.laden); sample.settle(); sample.photograph("laden-vergleich-heute", in: self)

        let pages = Bediener("platzhalter")
        XCTAssertTrue(grey.waitForExistence(timeout: 30)); pages.photograph("laden-unterseiten", in: self)
        for options in [["-eigene", "-startzeiten"], ["-startzeiten"]] {
            let timed = Bediener("heute", options: options), times = timed.element("Beim Start:")
            XCTAssertTrue(times.waitForExistence(timeout: 30)); XCTContext.runActivity(named: "ZEITEN \(options.count == 2 ? "eigene Daten" : "Beispieldaten"): \(times.label)") { _ in }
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
        user.tap("Ganze Seite"); user.settle(); user.photograph("bausteine-seite", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        XCTAssertTrue(user.element("Ganze Seite", in: .button).exists, "Die Seite fährt nicht wieder herunter")

        // In großer Schrift braucht der Wert über dem Diagramm mehr Platz, und in den Kacheln darf nichts mit „…“ enden.
        for (size, name) in [("UICTContentSizeCategoryXXXL", "gross"), ("UICTContentSizeCategoryAccessibilityXXXL", "groesste")] {
            let large = Bediener("bausteine", options: ["-UIPreferredContentSizeCategoryName", size])
            large.settle()
            for part in 1...3 { large.photograph("bausteine-\(name)-\(part)", in: self); large.app.swipeUp(); large.settle() }
        }
    }
}
