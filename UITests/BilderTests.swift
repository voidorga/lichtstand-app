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

    /// Gemeinsame Bausteine: Streichen zeigt den Wert, ein kurzer Tipp öffnet trotzdem die Karte darunter, und die Blätter kommen und gehen.
    /// Nur Probe: zählt, wie oft das Blatt zu hoch stehen bleibt, alte und neue Fassung im selben Lauf.
    func testBlatthoehe() {
        var lines: [String] = []
        for (name, options) in [("alt", ["-altes-blatt"]), ("neu", []), ("alt spaet", ["-altes-blatt", "-spaete-hoehe"]), ("neu spaet", ["-spaete-hoehe"])] {
            let user = Bediener("bausteine", options: options); user.settle()
            let open = user.app.buttons["Kleines Blatt"].firstMatch, enter = user.app.buttons["Eintragen"].firstMatch
            XCTAssertTrue(user.reach(open))
            var gaps: [Int] = []
            for turn in 0..<20 {
                user.tap(open); XCTAssertTrue(enter.waitForExistence(timeout: 8)); Thread.sleep(forTimeInterval: 1.8)
                let gap = Int(user.app.frame.maxY - enter.frame.maxY); gaps.append(gap)
                if turn == 0 || gap > 120 { user.photograph("blatt-\(name)-\(turn)", in: self) }
                user.tap(enter); _ = enter.waitForNonExistence(timeout: 8)
            }
            lines.append("BLATTPROBE \(name): \(gaps)")
            print(lines.last!)
        }
        let note = XCTAttachment(string: lines.joined(separator: "\n")); note.lifetime = .keepAlways; add(note)
    }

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
