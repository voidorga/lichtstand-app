import XCTest

/// Laborwerte: Bilder aller Seiten und die Wege zum Eintragen.
@MainActor
final class LaborTests: XCTestCase {
    private let pages = ["labor", "laborwert", "laborwechsel", "blutalter", "laborEintrag", "laborlang", "laborpunkt", "laborgeburt"]

    override func setUp() { continueAfterFailure = false }

    func testSeiten() {
        showScreens(pages, pages: 4)
        showScreens(["koerper"], pages: 4, prefix: "labor-")
    }

    func testGrosseSchrift() {
        showScreens(pages + ["koerper"], pages: 3, prefix: "labor-gross-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
    }

    /// Nur Uhrdaten: Die Seite sagt „ungenau“, nennt die Wege und öffnet von dort das Eintragen.
    func testVertrauen() {
        let user = Bediener("koerper", options: ["-nur-uhr"])
        user.settle()
        user.expect("Vertrauen, ungenau")
        user.photograph("labor-vertrauen-karte", in: self)
        user.tap("Vertrauen, ungenau")
        user.expect("Die Schätzung ist ungenau")
        user.photograph("labor-vertrauen-blatt", in: self)
        user.tap("Neun Werte aus einer Blutabnahme")
        user.expect("Fehlende")
        user.photograph("labor-vertrauen-eintragen", in: self)
    }

    /// Erstes Öffnen der Seite Biologie: zwei Fragen, dann die Enthüllung. Danach kommt sie nicht wieder und lässt sich ändern.
    func testEinrichtung() {
        let user = Bediener("koerper", options: ["-nur-uhr", "-ohne-antworten"])
        user.expect("Danach siehst du dein Ergebnis", timeout: 20); user.settle()
        user.photograph("alter-1-willkommen", in: self)
        user.tap("Weiter")
        user.expect("Rauchst du oder hast du geraucht?"); user.settle()
        user.photograph("alter-2-rauchen", in: self)
        user.tap("Früher"); user.settle()
        user.photograph("alter-2b-gewaehlt", in: self)
        user.tap("Weiter")
        user.expect("Wann hast du aufgehört?"); user.settle()
        swipeOneCircle("Aufgehört im Jahr", user)
        user.photograph("alter-3-jahr", in: self)
        user.tap("Weiter")
        user.expect("Wie viel hast du damals geraucht?"); user.settle()
        XCTAssertEqual(user.element("Zigaretten am Tag damals").value as? String, "10")
        swipeOneCircle("Zigaretten am Tag damals", user)
        user.photograph("alter-3b-menge", in: self)
        user.tap("Weiter")
        user.expect("Trinkst du Alkohol oder hast du welchen getrunken?"); user.settle()
        user.tap("Zurück")
        user.expect("Zigaretten am Tag damals"); user.settle()
        XCTAssertEqual(user.element("Zigaretten am Tag damals").value as? String, "11", "Nach „Zurück“ gilt die Menge nicht mehr")
        swipeOneCircle("Zigaretten am Tag damals", user)
        user.tap("Weiter")
        user.expect("Trinkst du Alkohol oder hast du welchen getrunken?")
        user.tap("Ja", in: .button); user.settle()
        user.photograph("alter-4-trinken", in: self)
        user.tap("Weiter")
        user.expect("Gläser je Woche"); user.settle()
        user.photograph("alter-4b-glaeser", in: self)
        user.tap("Weiter")
        user.expect("Alter zeigen", timeout: 20); user.settle()
        user.photograph("alter-5-bereit", in: self)
        user.tap("Alter zeigen")
        user.expect("Fertig"); user.settle()
        user.photograph("alter-6-enthuellt", in: self)
        user.tap("Fertig")
        user.expect("Alters-Biomarker"); user.settle()
        user.photograph("alter-7-seite", in: self)
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Rauchen und Alkohol")
        user.expect("Rauchst du oder hast du geraucht?"); user.settle()
        XCTAssertTrue(user.element("Früher", in: .button).isSelected, "Die Antwort steht nicht mehr da")
    }

    /// Ein Kreis weiter ist genau eins mehr. Stand vorher eine andere Zahl in der Mitte als die gewählte, kommt etwas anderes heraus.
    private func swipeOneCircle(_ title: String, _ user: Bediener) {
        let circles = user.element(title)
        guard let before = Int(circles.value as? String ?? "") else { return XCTFail("„\(title)“ nennt keine Zahl") }
        let middle = circles.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -172, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        user.settle()
        XCTAssertEqual(circles.value as? String, String(before + 1), "„\(title)“: Der Kreis in der Mitte zeigt eine andere Zahl als die gewählte")
    }

    /// Dieselben Seiten in großer Schrift, zum Ansehen.
    func testEinrichtungGross() {
        let user = Bediener("koerper", options: ["-nur-uhr", "-ohne-antworten", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        user.expect("Danach siehst du dein Ergebnis", timeout: 20); user.settle()
        user.photograph("alter-gross-1-willkommen", in: self)
        user.tap("Weiter")
        user.expect("Rauchst du oder hast du geraucht?")
        user.tap("Früher"); user.settle()
        user.photograph("alter-gross-2-frueher", in: self)
        user.tap("Weiter")
        user.expect("Wann hast du aufgehört?"); user.settle()
        user.tap("Weiter")
        user.expect("Wie viel hast du damals geraucht?"); user.settle()
        XCTAssertTrue(user.scroll(to: user.element("Zigaretten am Tag damals")), "Die Menge ist nicht zu erreichen"); user.settle()
        user.photograph("alter-gross-3-menge", in: self)
        user.tap("Keine Angabe")
        user.expect("Trinkst du Alkohol oder hast du welchen getrunken?")
        user.tap("Keine Angabe")
        user.expect("Alter zeigen", timeout: 20)
        user.tap("Alter zeigen")
        user.expect("Fertig"); user.settle()
        user.photograph("alter-gross-4-enthuellt", in: self)
    }

    /// Eine neue Woche liegt verdeckt bereit, auch nach „Schließen“. Aufgedeckt wird sie genau einmal.
    func testNeueWoche() {
        let user = Bediener("koerper", options: ["-neue-woche"])
        user.expect("Deine neue Woche ist da", timeout: 20); user.settle()
        user.photograph("woche-1-verdeckt", in: self)
        user.tap("Schließen")
        user.expect("Dein neues biologisches Alter ist da"); user.settle()
        user.photograph("woche-2-seite-verdeckt", in: self)
        XCTAssertFalse(user.element("Nächstes Update").exists, "Die Zahl steht schon vor dem Aufdecken da")
        for word in ["jünger", "älter"] { XCTAssertFalse(user.element(word).exists, "„\(word)“ verrät das Ergebnis vor dem Aufdecken") }
        user.tap("Ansehen")
        user.expect("Deine neue Woche ist da"); user.settle()
        let page = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        page.press(forDuration: 0.05, thenDragTo: page.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: .slow, thenHoldForDuration: 0.1)
        user.expect("Fertig"); user.settle()
        user.photograph("woche-3-aufgedeckt", in: self)
        XCTAssertTrue(user.element("letzte").exists, "Die Änderung zur Vorwoche fehlt")
        user.tap("Fertig")
        user.expect("Nächstes Update"); user.settle()
        user.photograph("woche-4-seite-offen", in: self)
        XCTAssertFalse(user.element("Dein neues biologisches Alter ist da").exists, "Die Woche ist nach dem Aufdecken wieder verdeckt")
    }

    /// Nach einem guten Ergebnis fliegt Konfetti. Hier steht es still, damit es auf dem Bild ist.
    func testKonfetti() {
        let user = Bediener("koerper", options: ["-neue-woche", "-konfetti-steht"])
        user.expect("Deine neue Woche ist da", timeout: 20); user.settle()
        user.tap("Alter zeigen")
        user.expect("Fertig"); user.settle()
        user.expect("Konfetti fliegt")
        user.photograph("woche-5-konfetti", in: self)
        user.tap("Fertig")
        user.expect("Nächstes Update")
    }

    /// Erst nach dem Aufdecken lässt sich die Enthüllung noch einmal ansehen. Auch wer sie dabei abbricht, findet das Alter weiter offen vor.
    func testNochEinmalAnsehen() {
        let user = Bediener("koerper", options: ["-neue-woche", "-konfetti-steht"])
        func openMenu() { user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.expect("Wie wird gerechnet?") }
        user.expect("Deine neue Woche ist da", timeout: 20); user.settle()
        user.tap("Schließen")
        user.expect("Dein neues biologisches Alter ist da"); user.settle()
        openMenu()
        XCTAssertFalse(user.element("Enthüllung noch einmal ansehen").exists, "Vor dem Aufdecken gibt es nichts noch einmal anzusehen")
        user.tap("Rauchen und Alkohol"); user.expect("Rauchst du oder hast du geraucht?"); user.settle()
        user.tap("Schließen"); user.expect("Dein neues biologisches Alter ist da"); user.settle()
        user.tap("Ansehen"); user.expect("Deine neue Woche ist da"); user.settle()
        user.tap("Alter zeigen"); user.expect("Fertig"); user.settle()
        user.tap("Fertig"); user.expect("Nächstes Update"); user.settle()

        openMenu(); user.photograph("woche-6-menue", in: self)
        user.tap("Enthüllung noch einmal ansehen")
        user.expect("Dein Ergebnis ist da"); user.settle()
        user.photograph("woche-7-noch-einmal", in: self)
        user.tap("Schließen"); user.expect("Nächstes Update"); user.settle()
        XCTAssertFalse(user.element("Dein neues biologisches Alter ist da").exists, "Das Abbrechen hat die Woche wieder verdeckt")

        openMenu(); user.tap("Enthüllung noch einmal ansehen")
        user.expect("Dein Ergebnis ist da"); user.settle()
        user.tap("Alter zeigen"); user.expect("Fertig"); user.settle()
        user.expect("Konfetti fliegt")
        user.tap("Fertig"); user.expect("Nächstes Update")
    }

    /// Schließen heißt überspringen: Das Alter steht trotzdem da, und eine nicht bestätigte Antwort zählt nicht.
    func testEinrichtungUeberspringen() {
        let user = Bediener("koerper", options: ["-nur-uhr", "-ohne-antworten"])
        user.expect("Danach siehst du dein Ergebnis", timeout: 20)
        user.tap("Weiter")
        user.expect("Rauchst du oder hast du geraucht?")
        user.tap("Früher")
        user.tap("Weiter")
        user.expect("Wann hast du aufgehört?")
        // Bestätigt ist eine Antwort erst mit „Weiter“ auf der letzten Seite ihrer Frage.
        user.tap("Überspringen")
        user.expect("Vertrauen, ungenau")
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Rauchen und Alkohol")
        user.expect("Rauchst du oder hast du geraucht?"); user.settle()
        XCTAssertFalse(user.element("Früher", in: .button).isSelected, "Eine unbestätigte Antwort wurde gesichert")
    }

    func testAusserhalb() {
        let user = Bediener("labor")
        user.settle()
        user.tap("Außerhalb")
        user.expect("Vitamin D")
        user.photograph("labor-ausserhalb", in: self)
    }

    /// Auffällige Laborwerte ändern nichts am Text für ein Sprachmodell.
    func testKanarie() {
        Bediener("kanarie").expectCleanCanary()
    }

    func testLeer() {
        let user = start()
        user.tap("Blutwerte aus deinem Befund")
        user.expect("Noch keine Laborwerte")
        user.photograph("labor-leer", in: self)
    }

    /// Eintragen mit Bereich und vertauschter Einheit, sichern, neu starten: Der Wert ist noch da. Dann Bereich übernehmen und ändern.
    func testBefundEintragen() {
        var user = start()
        openSheet(user)
        enter("ldl", "128", search: "LDL", user)
        user.photograph("labor-tastatur", in: self)
        // „Nächstes Feld“ geht Wert, „von“, „bis“.
        user.tap("Nächstes Feld"); user.tap("Nächstes Feld")
        user.app.typeText("116")
        XCTAssertEqual(user.app.textFields["labor-ldl-bis"].value as? String, "116")
        user.tap("Fertig")
        user.expect("Über dem Bereich")
        clearSearch(user)
        enter("cholesterol", "5,1", search: "Gesamtchol", user)
        user.tap("Fertig")
        user.expect("Ist das in mmol/l?")
        user.photograph("labor-einheit", in: self)
        user.tap("mmol/l nehmen")
        user.tap("Sichern")
        user.tap("Ja, heute sichern")
        user.expect("Laborwerte")
        user = restart()
        user.open(tab: "Biologie")
        user.tap("Zuletzt am")
        user.expect("Über dem Bereich")
        user.expect("5,1 mmol/l")
        user.photograph("labor-gesichert", in: self)

        // Der Bereich kommt erst auf Wunsch.
        user.tap("Befund eintragen")
        user.tap("Bereiche vom")
        type("130", into: "labor-ldl", user)
        user.tap("Fertig")
        user.expect("Passt er noch?")
        XCTAssertEqual(user.app.textFields["labor-ldl-bis"].value as? String, "116")
        user.photograph("labor-uebernommen", in: self)
        user.tap("Abbrechen")
        user.tap("Verwerfen")

        // Eintrag ändern.
        user.tap("LDL-Cholesterin")
        user.tap("128 mg/dl")
        let field = user.app.textFields["labor-ldl"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        user.tap(field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        field.typeText(XCUIKeyboardKey.delete.rawValue + "5")
        user.photograph("labor-aendern", in: self)
        user.tap("Sichern")
        user.expect("125 mg/dl")
    }

    /// Drei von neun Werten: Die Karte nennt, was fehlt, und öffnet genau diese Felder.
    func testFehlende() {
        let user = start()
        openSheet(user)
        enter("albumin", "45", search: "Albumin", user)
        user.tap("Fertig")
        clearSearch(user)
        enter("mcv", "90", search: "MCV", user)
        user.tap("Fertig")
        user.tap("Sichern")
        user.tap("Ja, heute sichern")
        user.tap("Zuletzt am")
        user.expect("2 von 9")
        user.tap("Außerhalb")
        user.expect("Noch nichts zu vergleichen")
        user.photograph("labor-ausserhalb-ohne", in: self)
        user.tap("Alle")
        user.tap("Fehlende eintragen")
        user.expect("Fehlende")
        user.photograph("labor-fehlende", in: self)
        type("0,9", into: "labor-creatinine", user)
        user.tap("Sichern")
        user.expect("3 von 9")
    }

    func testUnmoeglicherWert() {
        let user = start()
        openSheet(user)
        enter("hemoglobin", "900", search: "Hämoglobin", user)
        user.tap("Fertig")
        user.expect("Das kann nicht stimmen")
        XCTAssertFalse(user.app.navigationBars.buttons["Sichern (1)"].isEnabled, "Sichern ist trotz unmöglichem Wert frei")
        user.photograph("labor-unmoeglich", in: self)
        // Liegt die Zeile außerhalb des Filters, führt ein Knopf zu ihr.
        clearSearch(user)
        user.tap("Weiße Blutkörperchen")
        user.expect("prüfen")
        user.photograph("labor-pruefen", in: self)
    }

    /// „<10“ bei einem Bereich bis 5 lässt sich nicht einordnen.
    func testNichtEindeutig() {
        let user = start()
        openSheet(user)
        enter("crp", "10", search: "CRP", user)
        user.tap("kleiner als")
        type("5", into: "labor-crp-bis", user)
        user.tap("Fertig")
        user.expect("Nicht eindeutig")
        user.photograph("labor-nicht-eindeutig", in: self)
    }

    func testEigenerWert() {
        let user = start()
        openSheet(user)
        search("Kupfer", user)
        user.tap("als eigenen Wert anlegen")
        type("µg/dl", into: "labor-neu-einheit", user)
        user.photograph("labor-neuer-wert", in: self)
        // Zwei Knöpfe in einer Zeile: Jeder trägt nur seine eigene Einheit ein.
        user.tap("Einheit µg/l")
        XCTAssertEqual(user.app.textFields["labor-neu-einheit"].value as? String, "µg/l")
        user.tap("Einheit µg/dl")
        XCTAssertEqual(user.app.textFields["labor-neu-einheit"].value as? String, "µg/dl")
        user.tap("Anlegen")
        let field = user.app.textFields.matching(NSPredicate(format: "label == %@", "Kupfer")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Der neue Wert fehlt in der Liste")
        user.tap(field); field.typeText("98")
        user.tap("Sichern")
        user.tap("Ja, heute sichern")
        user.tap("Zuletzt am")
        user.tap("Kupfer")
        user.expect("98 µg/dl")
        user.photograph("labor-eigener", in: self)
        user.tap(user.app.navigationBars.buttons["Mehr"])
        user.tap("Umbenennen")
        let name = user.app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 8))
        user.tap(name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        name.typeText(" im Serum")
        user.tap("Sichern")
        XCTAssertTrue(user.app.navigationBars["Kupfer im Serum"].waitForExistence(timeout: 8), "Umbenennen hat nicht gewirkt")
        user.tap(user.app.navigationBars.buttons["Mehr"])
        user.tap("Wert löschen")
        user.tap("Löschen")
        user.expect("Noch keine Laborwerte")
    }

    // MARK: Dokumente

    /// Beispiel: Liste über „…“, Filter, ein Dokument mit seinen Seiten.
    func testDokumente() {
        let user = Bediener("koerper")
        user.expect("Biologisches Alter", timeout: 20)
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Dokumente")
        user.expect("Großes Blutbild"); user.settle()
        user.photograph("dokumente-liste", in: self)
        // „Arztbrief“ steht auch in der Zeile des Dokuments, gemeint ist genau der Filter.
        user.tap(user.app.buttons["Arztbrief"].firstMatch)
        XCTAssertTrue(user.element("Großes Blutbild").waitForNonExistence(timeout: 8), "Der Filter wirkt nicht")
        user.expect("Bericht vom Hausarzt")
        user.tap(user.app.buttons["Alle"].firstMatch); user.tap("Großes Blutbild")
        user.expect("Seiten ansehen"); user.settle()
        user.photograph("dokument", pages: 2, in: self)
        user.tap("Seiten ansehen"); user.settle()
        user.photograph("dokument-seiten", in: self)
    }

    func testDokumenteGross() {
        showScreens(["dokumente", "dokument"], pages: 3, prefix: "gross-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    /// Ablegen, benennen, neu starten, doppelt ablegen, sichern, löschen.
    func testDokumentAblegen() {
        var user = start(options: ["-probedokument"])
        openDocuments(user)
        user.expect("Noch keine Dokumente"); user.photograph("dokumente-leer", in: self)
        user.tap(user.app.buttons["Dokument hinzufügen"].firstMatch)
        user.expect("Datei auswählen"); user.photograph("dokumente-quellen", in: self)
        user.tap(user.app.buttons["Probedokument"].firstMatch)
        closeEmptyReview(user)
        // Unbekannt bleibt leer.
        user.expect("Datum eintragen")
        let title = user.app.textFields.firstMatch
        XCTAssertEqual(title.value as? String, "Probedokument")
        // Länger als eine Zeile: Das Feld darf dabei den Fokus nicht verlieren.
        user.type(" vom Arzt mit allen Werten aus dem Frühjahr\n", into: title, at: title.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        user.tap("Datum eintragen")
        user.expect("Datum entfernen")
        user.photograph("dokument-neu", in: self)

        user = restart(options: ["-probedokument"])
        user.open(tab: "Biologie"); openDocuments(user)
        user.expect("Probedokument vom Arzt mit allen Werten aus dem Frühjahr")
        user.photograph("dokumente-langer-titel", in: self)
        user.tap(user.app.navigationBars.buttons["Dokument hinzufügen"].firstMatch); user.tap(user.app.buttons["Probedokument"].firstMatch)
        user.expect("liegt schon da"); user.confirmNotice("Nicht abgelegt")

        user.tap("Probedokument vom Arzt"); user.expect("Seiten ansehen")
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Löschen")
        user.expect("Dokument löschen?")
        user.tap(user.app.alerts.buttons["Löschen"].firstMatch)
        user.expect("Noch keine Dokumente")
        user = restart()
        user.open(tab: "Biologie"); openDocuments(user)
        user.expect("Noch keine Dokumente")
    }

    /// Nach einem Abbruch liegt eine Datei ohne Eintrag da. Die App startet, zeigt sie wieder und merkt sie sich.
    func testDokumentKommtZurueck() {
        var user = start(options: ["-dokument-ohne-eintrag"])
        openDocuments(user)
        user.expect("Wiedergefundenes Dokument")
        // Mit neuem Namen: Sonst fände der nächste Start dieselbe Datei einfach noch einmal.
        user.tap("Wiedergefundenes Dokument")
        let title = user.app.textFields.firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        user.type(" Zwei\n", into: title, at: title.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        user.settle()
        user = restart()
        user.open(tab: "Biologie"); openDocuments(user)
        user.expect("Wiedergefundenes Dokument Zwei")
        XCTAssertEqual(user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wiedergefundenes")).count, 1)
    }

    /// Mit Dokumenten wird der Export ein Ordner. Danach löscht „Alle eigenen Daten löschen“ auch die Dateien.
    func testDokumentSichern() {
        var user = start(options: ["-probedokument"])
        openDocuments(user)
        user.tap(user.app.buttons["Dokument hinzufügen"].firstMatch); user.tap(user.app.buttons["Probedokument"].firstMatch)
        closeEmptyReview(user)
        openSettings(user)
        user.toggle("Mit deinen Dokumenten", turnsOn: true)
        user.tap("Daten als JSON sichern")
        user.tapFirst(["Sichern", "Speichern", "Save"], picture: (name: "dokumente-sichern", test: self))
        user.expect("Deine Daten sind gesichert.", timeout: 20)

        user.tap("Alle eigenen Daten löschen"); user.tap(user.app.alerts.buttons["Löschen"].firstMatch)
        user.expect("Los geht", timeout: 20)
        // Eine übrig gebliebene Datei käme beim nächsten Start als „Wiedergefundenes Dokument“ zurück.
        user = restart()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
        user.open(tab: "Biologie"); openDocuments(user)
        user.expect("Noch keine Dokumente")
    }

    // MARK: Auslesen

    /// PDF mit zwei Seiten und Tabellenlinien, eigene Daten: auslesen, prüfen, sichern, noch einmal auslesen.
    func testBefundAuslesen() {
        let user = start(options: ["-probebefund", "linien", "-ohne-modell"])
        openDocuments(user)
        file(user)
        // Das Auslesen beginnt nach dem Ablegen von selbst.
        // Entnahme vor Eingang und Ausdruck, und die erfundene Zeile steht nur bei „Nicht übernommen“.
        user.expect("So steht es im Dokument", timeout: 60); user.settle()
        user.photograph("auslesen-pruefseite", pages: 3, in: self)
        user.expectBelow("Nicht übernommen (1)")
        user.tap("Nicht übernommen (1)", in: .any); user.settle(); user.photograph("auslesen-nicht-uebernommen", in: self)
        user.tap("Sichern (7)")
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15), "Die Prüfseite schließt nicht")

        user.tap("Werte auslesen")
        user.expect("Schon eingetragen", timeout: 60); user.settle()
        user.photograph("auslesen-schon-da", in: self)
        XCTAssertFalse(user.app.navigationBars.buttons["Sichern"].isEnabled, "Derselbe Befund lässt sich zweimal eintragen")
        user.tap("Abbrechen")
        for _ in 0..<2 { user.tap(user.app.navigationBars.buttons.firstMatch) }
        user.tap("Zuletzt am"); user.expect("Leukozyten"); user.photograph("auslesen-laborwerte", in: self)
    }

    /// Foto ohne Linien und schief, danach ein Ausdruck mit Schatten, Falten, Unschärfe und Rauschen.
    func testBefundAufPapier() {
        for kind in ["schief", "papier"] {
            let user = openReport(kind)
            user.expect("So steht es im Dokument", timeout: 60); user.settle()
            user.photograph("auslesen-\(kind)", in: self)
            for id in ["leukocytes", "hemoglobin", "ferritin", "crp", "ldl", "tsh"] { XCTAssertTrue(isFound("lab.\(id)", user), "\(kind): \(id) fehlt") }
        }
    }

    /// Ohne Entnahme bleibt das Datum leer. Eingang und Ausdruck sind nur Vorschläge, gesichert wird erst mit Datum.
    func testDatumVorschlag() {
        let user = openReport("eingang")
        user.expect("Datum wählen", timeout: 60); user.settle()
        user.photograph("auslesen-ohne-datum", in: self)
        let save = user.element("Sichern (6)", in: .button)
        XCTAssertTrue(save.waitForExistence(timeout: 8)); XCTAssertFalse(save.isEnabled, "Ohne Datum lässt sich sichern")
        let received = user.element("nehmen (Eingang)", in: .button), printed = user.element("nehmen (Druckdatum)", in: .button)
        XCTAssertTrue(received.exists && printed.exists, "Ein Vorschlag fehlt")
        XCTAssertLessThan(received.frame.minY, printed.frame.minY, "Der Eingang steht nicht zuerst")
        user.tap("nehmen (Eingang)")
        user.expect("Das ist der Eingang im Labor")
        XCTAssertTrue(save.isEnabled, "Mit Datum lässt sich nicht sichern")
        user.photograph("auslesen-eingang", in: self)
    }

    /// Körperscan im Beispiel: Beim Körperfett fehlt das Komma, es ist nicht angekreuzt. Blutdruck bekommt eine Uhrzeit.
    func testScanAuslesen() {
        let user = openReport("scan")
        user.expect("Stimmt das Komma?", timeout: 60); user.expect("18,5 nehmen"); user.expect("Uhrzeit"); user.settle()
        XCTAssertFalse(user.app.buttons["befund-body.bodyFat"].isSelected, "185 % ist angekreuzt")
        user.photograph("auslesen-komma", in: self)
        user.tap("18,5 nehmen")
        XCTAssertTrue(user.app.buttons["befund-body.bodyFat"].isSelected, "18,5 ist nicht angekreuzt")
        user.tap("Muskelmasse ändern")
        XCTAssertTrue(user.app.textFields["koerper-muscleMass"].waitForExistence(timeout: 8))
        user.photograph("auslesen-aendern", in: self)
        user.tap("Muskelmasse ändern")
        user.tap(user.app.buttons["befund-body.weight"].firstMatch)
        user.tap("Sichern (3)")
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15), "Die Prüfseite schließt nicht")
        user.tap("Werte auslesen")
        user.expect("Schon eingetragen", timeout: 60)
        XCTAssertFalse(user.app.buttons["befund-body.bodyFat"].isEnabled, "Körperfett lässt sich zweimal eintragen")
        XCTAssertTrue(user.app.buttons["befund-body.weight"].isEnabled, "Das abgewählte Gewicht gilt als eingetragen")
    }

    /// Anschrift, Telefon und Aktenzeichen sind keine Werte. Dann geht es von Hand weiter.
    func testNichtsGefunden() {
        let user = openReport("leer")
        user.expect("Keine Werte gefunden", timeout: 60); user.settle()
        user.photograph("auslesen-nichts", in: self)
        user.tap("Laborwerte von Hand eintragen")
        XCTAssertTrue(user.app.navigationBars["Befund"].waitForExistence(timeout: 15))
    }

    /// Von „Körperwerte eintragen“ und „Befund eintragen“ aus: neues, schon abgelegtes und leeres Dokument.
    func testAusDokument() {
        var user = Bediener("koerper", options: ["-probebefund", "scan", "-ohne-modell"])
        user.expect("Biologisches Alter", timeout: 20)
        openMenu("Körperwerte eintragen", user)
        user.expect("Aus Dokument"); user.settle(); user.photograph("aus-dokument-koerper", in: self)
        user.tap(user.app.buttons["Aus Dokument"].firstMatch)
        user.expect("Abgelegtes Dokument"); user.photograph("aus-dokument-quellen", in: self)
        user.tap(user.app.buttons["Probedokument"].firstMatch)
        user.expect("Stimmt das Komma?", timeout: 60)
        user.tap("Sichern (3)")
        // Von Hand war nichts eingetippt: Beide Blätter schließen.
        XCTAssertTrue(user.app.navigationBars["Werte"].waitForNonExistence(timeout: 15) && user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15), "Ein Blatt bleibt offen")

        openMenu("Befund eintragen", user)
        user.expect("Aus Dokument"); user.settle(); user.photograph("aus-dokument-befund", in: self)
        // Dasselbe Dokument noch einmal: kein Hinweis, sondern gleich die Prüfseite.
        fromDocument("Probedokument", user)
        user.expect("Schon eingetragen", timeout: 60)
        user.tap("Abbrechen")
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15))
        XCTAssertTrue(user.app.navigationBars["Befund"].exists, "Ohne Sichern bleibt das Eintragsblatt offen")
        fromDocument("Abgelegtes Dokument", user)
        user.expect("Probebefund"); user.settle(); user.photograph("aus-dokument-auswahl", in: self)
        user.tap("Probebefund")
        user.expect("Schon eingetragen", timeout: 60)

        user = Bediener("koerper", options: ["-probebefund", "leer", "-ohne-modell"])
        user.expect("Biologisches Alter", timeout: 20)
        openMenu("Befund eintragen", user)
        fromDocument("Probedokument", user)
        user.expect("Keine Werte gefunden", timeout: 60); user.settle(); user.photograph("aus-dokument-nichts", in: self)
        user.tap("Von Hand eintragen")
        XCTAssertTrue(user.app.navigationBars["Befund"].waitForExistence(timeout: 15), "„Von Hand“ führt nicht zurück")
    }

    func testAuslesenGross() {
        for kind in ["scan", "eingang", "leer"] {
            let user = openReport(kind, options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            // „Datum“ stünde auch schon auf der Seite darunter.
            user.expect(["leer": "Keine Werte gefunden", "eingang": "Datum wählen"][kind] ?? "Messung", timeout: 60); user.settle()
            let small = user.smallTargets()
            XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
            user.photograph("gross-auslesen-\(kind)", pages: 6, in: self)
        }
    }

    private func openReport(_ kind: String, options: [String] = []) -> Bediener {
        let user = Bediener("koerper", options: ["-probebefund", kind, "-ohne-modell"] + options)
        user.expect("Biologisches Alter", timeout: 20)
        openDocuments(user); file(user)
        return user
    }

    /// Legt den erfundenen Befund ab. Das Menü liegt immer hinter dem Plus der Kopfleiste.
    private func file(_ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Dokument hinzufügen"].firstMatch)
        user.tap(user.app.buttons["Probedokument"].firstMatch)
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForExistence(timeout: 20), "Das Auslesen beginnt nicht von selbst")
    }

    /// Der Musterbrief hat keine Werte. Danach liegt seine Seite offen da.
    private func closeEmptyReview(_ user: Bediener) {
        user.expect("Keine Werte gefunden", timeout: 60); user.tap("Schließen")
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15), "Die Prüfseite schließt nicht")
        user.expect("Seiten ansehen")
    }

    private func fromDocument(_ choice: String, _ user: Bediener) {
        user.tap(user.app.buttons["Aus Dokument"].firstMatch); user.tap(user.app.buttons[choice].firstMatch)
    }

    private func isFound(_ key: String, _ user: Bediener) -> Bool {
        let row = user.app.buttons["befund-\(key)"].firstMatch
        return row.exists || user.scroll(to: row)
    }

    // MARK: Hilfen

    /// Eigene Körperwerte im Beispiel: Liste, vergessenes Komma, Eintragen, Ändern, Löschen, Blutdruck.
    func testKoerperwerte() {
        let user = Bediener("koerper")
        user.expect("Biologisches Alter", timeout: 20)
        openMenu("Eigene Körperwerte", user)
        user.expect("Muskelmasse"); user.settle()
        user.photograph("koerperwerte-liste", pages: 2, in: self)

        // Das Bild endet unten auf der Seite, der neue Tag steht ganz oben.
        user.app.swipeDown(velocity: .fast); user.app.swipeDown(velocity: .fast); user.settle()
        user.tap(user.app.navigationBars.buttons["Eintragen"].firstMatch)
        user.expect("Wann gemessen wurde"); user.photograph("koerperwerte-eintragen", pages: 2, in: self)
        fill("185", "koerper-bodyFat", user)
        user.expect("Fehlt ein Komma?")
        XCTAssertFalse(user.app.navigationBars.buttons["Sichern"].isEnabled, "185 % Körperfett lässt sich sichern")
        user.photograph("koerperwerte-komma", in: self)
        user.tap("18,5 nehmen"); fill("38,9", "koerper-muscleMass", user)
        user.photograph("koerperwerte-zwei", in: self)
        user.tap("Sichern (2)")
        user.expect("18,5"); user.settle()
        user.photograph("koerperwerte-neu", in: self)

        user.tap("18,5"); user.expect("Eintrag löschen"); user.photograph("koerperwert-aendern", in: self)
        user.tap("Eintrag löschen"); user.expect("Eintrag löschen?")
        user.tap(user.app.buttons["Löschen"].firstMatch)
        XCTAssertTrue(user.element("18,5").waitForNonExistence(timeout: 15), "Der gelöschte Wert steht noch da")
        user.expect("38,9")
    }

    func testKoerperwerteGross() {
        showScreens(["koerperwerte", "koerperwertEintrag"], pages: 3, prefix: "gross-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    /// Mit dem echten Apple Health des Simulators: Gefragt wird erst beim Sichern. Abgelehnt bleibt der Wert in Lichtstand, erlaubt liegt er nur dort,
    /// übersteht einen Neustart, und Ändern und Löschen ziehen nach.
    func testKoerperwertInHealth() {
        var user = start()
        openMenu("Eigene Körperwerte", user)
        user.expect("Noch nichts eingetragen"); user.photograph("koerperwerte-leer", in: self)
        user.tap(user.app.navigationBars.buttons["Eintragen"].firstMatch)
        fill("104", "koerper-bloodGlucose", user); user.tap("Sichern")
        answerHealth(user, allows: false)
        user.expect("nur in Lichtstand", timeout: 20); user.photograph("koerperwerte-abgelehnt", in: self)
        user.confirmNotice("Hinweis")
        user.expect("104")

        user.tap(user.app.navigationBars.buttons["Eintragen"].firstMatch)
        fill("80,4", "koerper-weight", user); fill("120", "koerper-bloodPressure", user); fill("80", "koerper-bloodPressure-unten", user)
        user.tap("Sichern (2)")
        answerHealth(user, allows: true)
        user.expect("120/80", timeout: 20); user.expect("80,4"); user.settle()
        // Erst stehen sie in Lichtstand, dann in Apple Health. Übrig bleibt nur der abgelehnte Blutzucker.
        let left = user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "nur in Lichtstand"))
        let isMoved = expectation(for: NSPredicate { _, _ in left.count == 1 }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isMoved], timeout: 30), .completed, "Erlaubte Werte liegen noch in Lichtstand")
        user.photograph("koerperwerte-health", in: self)

        user = restart()
        user.open(tab: "Biologie"); openMenu("Eigene Körperwerte", user)
        user.expect("120/80", timeout: 20)
        user.tap("120/80")
        let upper = user.app.textFields["koerper-bloodPressure"]
        XCTAssertTrue(upper.waitForExistence(timeout: 8))
        XCTAssertEqual(upper.value as? String, "120")
        user.type(XCUIKeyboardKey.delete.rawValue + "8", into: upper, at: upper.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        user.tap("Sichern")
        user.expect("128/80", timeout: 20)
        XCTAssertFalse(user.element("120/80").exists, "Nach dem Ändern steht der alte Wert noch da")
        // Im Verlauf zählt nur der neue: Blieben die alten Einzelwerte liegen, stünde dort 124.
        user.tap(user.app.navigationBars.buttons.firstMatch)
        user.tap("Blutdruck"); user.expect("128/80"); user.photograph("koerperwerte-verlauf", in: self)
        user.tap(user.app.navigationBars.buttons.firstMatch); openMenu("Eigene Körperwerte", user)

        for value in ["128/80", "80,4", "104"] {
            user.expect(value, timeout: 20); user.tap(value)
            user.tap("Eintrag löschen"); user.tap(user.app.buttons["Löschen"].firstMatch)
            XCTAssertTrue(user.element(value).waitForNonExistence(timeout: 20), "\(value) steht nach dem Löschen noch da")
        }
        user.expect("Noch nichts eingetragen", timeout: 20)
    }

    private func openMenu(_ title: String, _ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap(title)
    }

    /// Rollt hin, füllt aus und schließt die Tastatur, sonst läge das nächste Feld darunter.
    private func fill(_ text: String, _ identifier: String, _ user: Bediener) {
        let field = user.app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 8) || user.scroll(to: field), "Feld \(identifier) fehlt")
        XCTAssertTrue(user.reach(field), "Feld \(identifier) ist verdeckt")
        type(text, into: identifier, user); user.tap("Fertig"); user.settle()
    }

    private func answerHealth(_ user: Bediener, allows: Bool) {
        if allows { user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-fragt-koerper", self)) }
        user.tapFirst(allows ? ["Allow", "Erlauben"] : ["Don’t Allow", "Don't Allow", "Nicht erlauben"], timeout: Bediener.healthDialog)
        // Nach dem Ablehnen sagt iOS noch, dass es später in Health geht.
        if !allows { user.tapFirst(["OK"], timeout: Bediener.healthDialog) }
    }

    private func openDocuments(_ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Dokumente")
        XCTAssertTrue(user.app.navigationBars["Dokumente"].waitForExistence(timeout: 8))
    }

    private func openSettings(_ user: Bediener) {
        for _ in 0..<2 { user.tap(user.app.navigationBars.buttons.firstMatch) }
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Einstellungen")
    }

    /// Neu installiert, ohne Beispieldaten, auf der Seite Biologie.
    private func start(options: [String] = []) -> Bediener {
        let user = Bediener(options: options)
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
        user.open(tab: "Biologie")
        return user
    }

    /// Zweiter Start ohne `-frisch`: liest die gesicherten Dateien.
    private func restart(options: [String] = []) -> Bediener {
        let app = XCUIApplication()
        app.terminate()
        let user = Bediener(launching: ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + options)
        user.settle()
        return user
    }

    private func openSheet(_ user: Bediener) {
        user.tap("Befund eintragen")
        XCTAssertTrue(user.app.navigationBars["Befund"].waitForExistence(timeout: 8))
    }

    private func search(_ text: String, _ user: Bediener) {
        let field = user.app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        user.tap(field); field.typeText(text)
    }

    private func clearSearch(_ user: Bediener) {
        let field = user.app.searchFields.firstMatch
        user.tap(field)
        let clear = field.buttons.firstMatch
        if clear.waitForExistence(timeout: 3) { user.tap(clear) }
    }

    private func enter(_ id: String, _ value: String, search text: String, _ user: Bediener) {
        search(text, user)
        type(value, into: "labor-\(id)", user)
    }

    private func type(_ text: String, into identifier: String, _ user: Bediener) {
        let field = user.app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 8) || user.scroll(to: field), "Feld \(identifier) fehlt")
        if !field.isHittable { XCTAssertTrue(user.reach(field), "Feld \(identifier) ist verdeckt") }
        user.tap(field); field.typeText(text)
    }
}
