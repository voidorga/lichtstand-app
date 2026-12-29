import XCTest

/// Fotografiert jede Ansicht mit Beispieldaten von oben bis unten und prüft, dass keine abstürzt.
@MainActor
final class BilderTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { showScreens(["heute", "tagebuch", "training", "koerper"], pages: 7) }
    func testTagesdetails() { showScreens(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "puls"], pages: 5) }
    func testWeitereSeiten() { showScreens(["ernaehrung", "einblicke", "verlauf", "trainingsdetail", "einstellungen"], pages: 4) }
    func testWetter() {
        showScreens(["heute", "training"], pages: 2, prefix: "wetter-", options: ["-wetter"])
        // Die Sonne geht am Ort gleich unter: Der Himmel ist abendlich, die Begrüßung bleibt „Guten Tag“.
        showScreens(["heute"], pages: 1, prefix: "wetter-abend-", options: ["-wetterfall", "abend"])
    }
    func testBlaetter() { showScreens(["start", "assistent", "essen", "nachtragen"], pages: 2) }

    /// Karten der Übersicht mit fehlenden, auffälligen und äußersten Werten, normal und in größter Schrift. Läuft auch auf dem kleinen iPhone.
    func testUebersichtskarten() {
        showScreens(["uebersichtKarten"], pages: 6)
        showScreens(["uebersichtKarten"], pages: 8, prefix: "xxxl-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        showScreens(["uebersichtKarten"], pages: 18, prefix: "riesig-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let user = Bediener("uebersichtKarten"); user.settle()
        user.expect("Atemfrequenz, keine Daten"); user.expect("Herzfrequenzvariabilität, 60 ms, üblich")
        // Auffällig und harmlos abweichend unterscheiden sich im Wort, nicht nur in der Farbe.
        user.expect("Ruhepuls, 72 S/min, darüber, auffällig"); user.expect("Sauerstoffsättigung, 90 %, niedrig, auffällig")
        user.expect("Schlafdauer, 10 Std., höher"); XCTAssertFalse(user.element("Schlafdauer, 10 Std.", in: .button).label.contains("auffällig"), "Mehr Schlaf als sonst gilt als auffällig")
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

    /// Die gemessene Höhe kommt an: Beide Blätter sind beim ersten Öffnen nach dem Start so hoch wie ihr Inhalt.
    /// Den früheren Fehler zeigt das nicht, an diesen beiden passte es auch mit dem alten Code. Er trat am Blatt „Alkohol“ im Journal auf.
    func testBlatthoehe() {
        for turn in 1...2 {
            let user = Bediener("heute"), card = user.app.descendants(matching: .any)["hinweis"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 40), "Kein Hinweis auf der Übersicht"); user.settle()
            let text = user.app.descendants(matching: .any)["blatttext"].firstMatch, ask = user.element("Dazu nachfragen", in: .button)
            user.tap(card) { text.waitForExistence(timeout: 10) && ask.waitForExistence(timeout: 10) }
            user.settle(); user.photograph("blatthoehe-hinweis-\(turn)", in: self)
            let space = ask.frame.minY - text.frame.maxY
            XCTAssertTrue((0..<45).contains(space), "Hinweis: \(Int(space)) Punkt zwischen Text und Knopf, das Blatt passt nicht zum Inhalt")

            let journal = Bediener("tagebuch", options: ["-zyklus"]); journal.settle()
            journal.tap("Periode"); journal.expect("Blutung eintragen"); journal.settle(); journal.photograph("blatthoehe-periode-\(turn)", in: self)
            let rest = journal.app.frame.maxY - journal.element("Zum Kalender", in: .button).frame.maxY
            XCTAssertTrue((0..<120).contains(rest), "Periode: \(Int(rest)) Punkt unter der letzten Zeile, das Blatt passt nicht zum Inhalt")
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
