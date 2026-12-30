import XCTest

/// Dokumente ablegen und auslesen, eigene Körperwerte. Eigener Teil, weil „Labor“ sonst länger als 90 Minuten liefe.
@MainActor
final class DokumenteTests: BiologieTestfall {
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
        XCTAssertTrue(title.isThere(within: 8))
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
        openSettings(user); user.tap("Daten sichern")
        user.toggle("Mit deinen Dokumenten", turnsOn: true)
        user.tap("Daten als JSON sichern")
        user.tapFirst(["Sichern", "Speichern", "Save"], picture: (name: "dokumente-sichern", test: self))
        user.expect("Deine Daten sind gesichert.", timeout: 20)
        user.tap(user.app.navigationBars["Daten sichern"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }

        user.tap("Alle eigenen Daten löschen"); user.tap(user.app.alerts.buttons["Löschen"].firstMatch)
        user.expect("Los geht", timeout: 20)
        // Eine übrig gebliebene Datei käme beim nächsten Start als „Wiedergefundenes Dokument“ zurück.
        user = restart()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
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
        XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "Derselbe Befund lässt sich zweimal eintragen")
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
            for id in (kind == "schief" ? ["egfr"] : []) + ["leukocytes", "hemoglobin", "ferritin", "crp", "ldl", "tsh"] { XCTAssertTrue(isFound("lab.\(id)", user), "\(kind): \(id) fehlt") }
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

    /// Ein selbst gewähltes Datum steht erst auf heute. Unverändert fragt die Seite vor dem Sichern nach.
    func testDatumHeute() {
        let user = openReport("eingang")
        user.expect("Datum wählen", timeout: 60); user.settle()
        user.tap(user.app.buttons["Datum wählen"].firstMatch); user.tap("Sichern (6)")
        user.expect("War die Messung heute?"); user.photograph("auslesen-heute", in: self)
        user.tap("Ja, heute sichern")
        XCTAssertTrue(user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15), "Die Prüfseite schließt nicht")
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

    /// Kacheln mit Veränderungen, Körperteilen und „0,6 kg“ beim Gewicht: Nur die sechs Werte des ganzen Körpers stehen da.
    func testKacheln() {
        let user = openReport("kacheln")
        user.expect("So steht es im Dokument", timeout: 60); user.settle()
        user.photograph("auslesen-kacheln", in: self)
        XCTAssertFalse(user.element("0,6").exists, "Eine Veränderung steht als Wert da")
        var chosen = 0
        func check(_ key: String, _ value: String) {
            XCTAssertTrue(isFound("body.\(key)", user), "\(key) fehlt")
            XCTAssertTrue(user.element(value).exists, "\(key) ist nicht \(value)")
            // Auf manchem Mac meldet iOS dasselbe Foto als unsicher gelesen. Dann fehlt das Häkchen, aber nie ohne Grund. Die genaue Zahl prüft `kachelnWieErkannt`.
            if user.app.buttons["befund-body.\(key)"].firstMatch.isSelected { chosen += 1; return }
            XCTAssertTrue(user.element("Schlecht zu lesen").exists || user.element("Name und Zahl stehen getrennt").exists, "\(key) ist ohne Grund nicht angekreuzt")
        }
        for (key, value) in [("weight", "76,2"), ("bodyFat", "18,4"), ("muscleMass", "38,1"), ("boneMass", "3,4"), ("bodyWater", "59,7")] { check(key, value) }
        // Die einzelne „6“ übersieht die Texterkennung manchmal. Dann steht der Name mit einem Grund unten. Die Zeile läge direkt über Körperwasser.
        let hasFigure = user.app.buttons["befund-body.visceralFat"].firstMatch.exists
        if hasFigure { check("visceralFat", "Viszeralfett 6") }
        XCTAssertTrue(user.element(chosen == 0 ? "Sichern" : "Sichern (\(chosen))", in: .button).exists, "Der Knopf nennt nicht \(chosen) Werte")
        user.expectBelow(hasFigure ? "Nicht übernommen (3)" : "Nicht übernommen (4)")
        user.tap("Nicht übernommen (", in: .any); user.settle()
        if !hasFigure { user.expectBelow("Viszeralfett") }
        user.photograph("auslesen-kacheln-gruende", pages: 2, in: self)
    }

    /// Bildschirmfoto einer Waagen-App mit der echten Texterkennung: dunkel, hell, versetzt und ohne Dreiecke. Neben dem Namen steht nur die Veränderung.
    func testWaagenApp() {
        for kind in ["studio", "studioHell", "studioVersetzt", "studioOhne"] {
            let user = openReport(kind)
            user.expect("So steht es im Dokument", timeout: 60); user.settle()
            user.photograph("auslesen-\(kind)", in: self)
            XCTAssertTrue(user.element("Sichern (9)", in: .button).exists, "\(kind): Nicht alle neun Werte sind angekreuzt")
            // In der Reihenfolge der Seite: Gesucht wird nur nach unten.
            for (key, value) in [("bodyFat", "15,2"), ("weight", "78,6"), ("muscleMass", "37,9"), ("bmi", "24,3"), ("ffmi", "20,6"), ("leanMass", "66,7"), ("muscleProtein", "12,1"), ("bodyWater", "61,3"), ("basalRate", "1840")] {
                XCTAssertTrue(isFound("body.\(key)", user), "\(kind): \(key) fehlt")
                XCTAssertTrue(user.app.buttons["befund-body.\(key)"].firstMatch.isSelected, "\(kind): \(key) ist nicht angekreuzt")
                XCTAssertTrue(user.element(value).exists, "\(kind): \(key) ist nicht \(value)")
            }
            user.expectBelow("Nicht übernommen (")
            user.tap("Nicht übernommen (", in: .any); user.settle()
            user.expectBelow("Biologisches Alter")
            user.photograph("auslesen-\(kind)-ende", pages: 2, in: self)
        }
    }

    /// Körperfett, Fettmasse und Gewicht widersprechen sich: Keiner davon ist angekreuzt, der unbeteiligte Wert schon.
    func testWiderspruch() {
        let user = openReport("widerspruch")
        user.expect("passen nicht zusammen", timeout: 60); user.settle()
        user.photograph("auslesen-widerspruch", pages: 2, in: self)
        XCTAssertTrue(user.element("Sichern (1)", in: .button).exists, "Ein widersprüchlicher Wert ist angekreuzt")
    }

    /// Namen und Zahlen ohne Zusammenhang: keine Zahl, sondern der Weg von Hand.
    func testNichtVerstanden() {
        let user = openReport("wirr")
        user.expect("Nicht sicher verstanden", timeout: 60); user.settle()
        user.photograph("auslesen-nicht-verstanden", in: self)
        user.tap("Körperwerte von Hand eintragen")
        XCTAssertTrue(user.app.navigationBars["Werte"].waitForExistence(timeout: 15))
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
        // Das Eintragsblatt darunter hat auch ein „Abbrechen“.
        user.tap(user.app.navigationBars["Werte prüfen"].buttons["Abbrechen"].firstMatch)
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
        user.tap(user.app.buttons["Von Hand eintragen"].firstMatch) { user.app.navigationBars["Werte prüfen"].waitForNonExistence(timeout: 15) }
        XCTAssertTrue(user.app.navigationBars["Befund"].exists, "„Von Hand“ führt nicht zurück")
    }

    func testAuslesenGross() {
        for kind in ["scan", "eingang", "leer", "widerspruch", "wirr"] {
            let user = openReport(kind, options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            // „Datum“ stünde auch schon auf der Seite darunter.
            user.expect(["leer": "Keine Werte gefunden", "wirr": "Nicht sicher verstanden", "eingang": "Datum wählen"][kind] ?? "Messung", timeout: 60); user.settle()
            let small = user.smallTargets()
            XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
            user.photograph("gross-auslesen-\(kind)", pages: 6, in: self)
        }
    }

    /// Kurz nach dem Start kommt oben „Teilen“ dazu. Das Menü daneben bleibt dabei offen, sonst geht ein Tipp ins Leere.
    func testMenueBleibtOffen() {
        let user = Bediener("koerper", options: ["-bild-haelt"])
        user.expect("Biologisches Alter", timeout: 20); user.settle()
        XCTAssertFalse(user.app.navigationBars.buttons["Teilen"].exists, "„Teilen“ ist schon vorher da")
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.expect("Eigene Körperwerte")
        Bediener.release(.bild)
        XCTAssertFalse(user.element("Eigene Körperwerte", in: .button).waitForNonExistence(timeout: 5), "Das Menü schließt sich, wenn „Teilen“ dazukommt")
        user.tap("Eigene Körperwerte")
        XCTAssertTrue(user.app.navigationBars["Körperwerte"].waitForExistence(timeout: 8)); user.settle()
        user.tap(user.app.navigationBars.buttons.firstMatch)
        XCTAssertTrue(user.app.navigationBars.buttons["Teilen"].waitForExistence(timeout: 15), "„Teilen“ fehlt")
        user.photograph("biologie-kopfleiste", in: self)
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

    // MARK: Körperwerte

    /// Eigene Körperwerte im Beispiel: Liste, vergessenes Komma, Eintragen, Ändern, Löschen, Blutdruck.
    func testKoerperwerte() {
        let user = Bediener("koerper")
        user.expect("Biologisches Alter", timeout: 20)
        openMenu("Eigene Körperwerte", user)
        user.expect("Muskelmasse"); user.settle()
        user.photograph("koerperwerte-liste", pages: 3, in: self)
        // Wert vom Gerät und eigene Rechnung stehen beide da und heißen verschieden.
        for text in ["FFMI, berechnet", "Grundumsatz, berechnet", "laut Gerät"] { user.expectBelow(text) }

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
}
