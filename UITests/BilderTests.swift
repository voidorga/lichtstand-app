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
    /// Blätter, Formulare und Einstellungen in einem Stil, in normaler und größter Schrift. Der Hauptknopf steht unten und beim Tippen oben, nie doppelt.
    func testBlattstil() {
        for (options, name) in [([], "blattstil"), (["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], "blattstil-gross")] as [([String], String)] {
            showScreens(["einstellungen", "verwalten", "coach", "aenderungen", "checkIns", "gedaechtnis", "zyklusEinstellungen"], pages: 2, prefix: "\(name)-", options: options)

            var user = Bediener("verwalten", options: options)
            user.expectBelow("Eigenen Eintrag anlegen"); user.tap("Eigenen Eintrag anlegen"); user.expect("Neuer Eintrag"); user.settle(); user.photograph("\(name)-eintrag-neu", pages: 2, in: self)
            user = Bediener("verwalten", options: options)
            user.expectBelow("Eigenen Eintrag anlegen"); user.tap("Eigenen Eintrag anlegen"); user.expect("Neuer Eintrag"); user.settle()
            let create = user.app.buttons.matching(NSPredicate(format: "label == 'Anlegen'"))
            XCTAssertEqual(create.count, 1); XCTAssertFalse(create.firstMatch.isEnabled, "Ohne Namen lässt sich etwas anlegen")
            XCTAssertGreaterThan(create.firstMatch.frame.midY, user.app.frame.midY, "Der Hauptknopf steht nicht unten")
            user.type("Sauna", into: user.app.textFields.firstMatch); user.settle(); user.photograph("\(name)-eintrag-tippen", in: self)
            XCTAssertEqual(create.count, 1, "Der Hauptknopf steht doppelt da")
            XCTAssertTrue(create.firstMatch.isEnabled && user.isReachable(create.firstMatch), "Beim Tippen ist „Anlegen“ nicht zu erreichen")
            user.tap(create.firstMatch); XCTAssertTrue(user.element("Neuer Eintrag").waitForNonExistence(timeout: 8), "Das Blatt ist noch offen")

            user = Bediener("einstellungen", options: options)
            user.tap("Profil"); user.expect("Im Demo-Modus gehört dieses Profil"); user.settle(); user.photograph("\(name)-profil", pages: 2, in: self)
            // Mit Beispieldaten sind die Felder gesperrt, die Erklärung lässt sich trotzdem lesen.
            user = Bediener("einstellungen", options: options)
            user.tap("Profil"); user.tap("Erklärung zu Über dich"); user.expect("Die Größe hilft beim Kalorienziel"); user.settle(); user.photograph("\(name)-erklaerung", in: self)

            user = Bediener("heute", options: options)
            user.tap(Bediener.written(.dateTime.month(.wide))); user.expect("Tag wählen"); user.settle(); user.photograph("\(name)-kalender", in: self)

            user = Bediener("schlaf", options: options)
            user.tap("Schlafbedarf letzte Nacht"); user.expect("Zu deinem Grundbedarf kommen"); user.settle(); user.photograph("\(name)-schlafbedarf", in: self)
            user = Bediener("verlauf", options: options)
            user.tap("Erklärung"); user.expect("Die farbige Fläche zeigt"); user.settle(); user.photograph("\(name)-verlauf", in: self)
            user = Bediener("koerper", options: options)
            user.tap("Vertrauen"); user.expect("Die Zahl sagt, wie vollständig"); user.settle(); user.photograph("\(name)-vertrauen", pages: 2, in: self)
        }
    }
}
