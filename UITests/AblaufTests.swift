import XCTest

/// Bedient die wichtigsten Wege wie ein Nutzer.
@MainActor
final class AblaufTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testErsterStartOhneDaten() {
        let user = Bediener()
        user.tap("Los geht")
        user.photograph("ablauf-start-profil", in: self)
        user.tap("Weiter")
        user.photograph("ablauf-start-health", in: self)
        user.tap("Später")
        user.expect("Deine Ziele"); user.expect("115 g")
        user.photograph("ablauf-start-ziele", in: self)
        let weight = user.app.textFields["Gewicht in kg"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 10), "Ohne Apple Health fehlt das Feld für das Gewicht")
        user.type("80", into: weight); user.expect("128 g"); user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
        user.photograph("ablauf-start-ziele-gewicht", in: self)
        user.tap("Weiter")
        user.photograph("ablauf-start-ende", in: self)
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("leer-\(tab)", pages: 4, in: self)
        }
        let food = Bediener("ernaehrung", options: ["-eigene", "-zugriffgefragt"])
        food.expectBelow("128"); food.photograph("ablauf-start-ziele-danach", in: self)
    }

    /// Geht durch den echten Rechte-Dialog von iOS und lädt danach aus Apple Health.
    func testAppleHealthVerbinden() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Zugriff erlauben")
        // Der Dialog gehört iOS und folgt der Sprache des Geräts, nicht der App.
        user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-dialog", self))
        user.tapFirst(["Allow", "Erlauben"])
        Thread.sleep(forTimeInterval: 3)
        user.expect("Deine Ziele", timeout: 20)
        user.photograph("health-danach", in: self)
        user.tap("Weiter")
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("health-\(tab)", in: self)
        }
    }

    func testErsterStartMitBeispieldaten() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter")
        user.tap("Mit Beispieldaten ansehen")
        user.expect("Erholung", timeout: 20)
    }

    /// Der Mitteilungsdienst von iOS antwortet nie. Start und Bedienung warten nicht darauf.
    func testStartOhneMitteilungsdienst() {
        let user = Bediener("heute", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.expect("Erholung", timeout: 20)
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("250 ml Wasser eingetragen")
    }

    /// Dasselbe beim Training: Pause beginnen, überspringen und beenden.
    func testTrainingspauseOhneMitteilungsdienst() {
        let user = Bediener("training", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.tap("Ganzkörper A starten")
        user.tap("Satz 1 erledigt")
        user.tap("Pause überspringen")
        XCTAssertTrue(user.element("Pause überspringen").waitForNonExistence(timeout: 8), "Die Pause läuft weiter")
        user.tap("Beenden")
        user.photograph("ablauf-kraft-ohne-mitteilungen", in: self)
    }

    func testWasserEintragenUndZuruecknehmen() {
        let user = Bediener("heute", options: ["-meldung-steht"])
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("250 ml Wasser eingetragen")
        user.photograph("ablauf-wasser", in: self)
        Bediener.release(.meldung)
        XCTAssertTrue(user.element("250 ml Wasser eingetragen").waitForNonExistence(timeout: 10), "Der Hinweis bleibt stehen")
        user.tap("Letzten Eintrag löschen")
        user.expect("250 ml Wasser gelöscht")
    }

    /// Eigene Einträge dürfen durch den Demo-Modus weder verschwinden noch mit den Beispieldaten vermischt werden.
    func testEigenerEintragUeberlebtDemoModus() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("Heute 250 ml")
        user.tap("Fertig")
        switchDemo(user)
        user.expect("Du siehst Beispieldaten", timeout: 20)
        user.photograph("ablauf-demo-an", in: self)
        switchDemo(user)
        user.open(tab: "Eintragen")
        user.expect("Heute 250 ml", timeout: 20)
        user.photograph("ablauf-demo-aus", in: self)
    }

    private func switchDemo(_ user: Bediener) {
        user.tap("Einstellungen")
        user.toggle("Demo-Modus")
        XCTAssertTrue(user.app.navigationBars["Einstellungen"].waitForNonExistence(timeout: 10), "Der Demo-Modus schaltet nicht um")
        user.settle()
    }

    func testMahlzeitEintragen() {
        let user = Bediener("essen", options: ["-meldung-steht"])
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText("Banane")
        user.tap("Banane")
        user.photograph("ablauf-essen-menge", in: self)
        user.tap(user.app.navigationBars.buttons["Eintragen"])      // genau dieser Knopf, „Essen eintragen“ führt zurück
        user.expect("Banane eingetragen")
        user.photograph("ablauf-essen-fertig", in: self)
    }

    /// Ohne eigene Routine steht unter Fitness keine fremde, sondern ein Platz zum Anlegen. Danach steht dort nur die eigene.
    func testEigeneRoutineAnlegen() {
        let user = Bediener("training", options: ["-eigene", "-frisch"]), new = user.app.buttons["Neue Routine anlegen"]
        XCTAssertTrue(user.scroll(to: new), "Der Platz für eine neue Routine fehlt")
        XCTAssertFalse(user.element("Ganzkörper").exists, "Eine Routine, die niemand angelegt hat")
        user.settle(); user.photograph("routinen-leer", in: self)
        user.tap(new)
        user.type("Mein Rumpf", into: user.app.textFields["Name der Routine"])
        user.tap("Fertig"); user.tap("Übungen hinzufügen")
        let field = user.app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        user.tap(field); field.typeText("trap bar")
        user.tap("Kreuzheben mit der Trap Bar"); user.tap("1 hinzufügen"); user.tap("Sichern")
        user.expect("Mein Rumpf starten"); user.settle()
        XCTAssertFalse(new.exists, "Der leere Platz bleibt neben der eigenen Routine stehen")
        user.photograph("routinen-eigene", in: self)
    }

    /// Ein Plan Woche für Woche: Er öffnet in der laufenden, eine andere ist einen Tipp entfernt. Im Editor dasselbe, mit einer neuen Einheit.
    func testPlanWocheFuerWoche() {
        let user = Bediener("plan")
        user.expect("Woche 3 von 8")
        func week(_ number: Int) -> XCUIElement { user.app.buttons["Woche \(number)"].firstMatch }
        XCTAssertTrue(user.scroll(to: week(3))); XCTAssertTrue(week(3).isSelected, "Der Plan öffnet nicht in der laufenden Woche")
        user.settle(); user.photograph("plan-woche-3", pages: 2, in: self)
        user.app.swipeDown(velocity: .fast)
        XCTAssertTrue(user.scroll(to: week(4))); user.tap(week(4)); user.settle()
        XCTAssertTrue(week(4).isSelected && !week(3).isSelected, "Die Woche wechselt nicht")
        user.photograph("plan-woche-4", in: self)
        user.tap("Optionen für den Plan"); user.expect("Pausieren"); user.tap("Bearbeiten")
        user.tap("Optionen für Woche 3"); user.tap("Woche duplizieren")
        user.expect("Optionen für Woche 4"); user.settle(); user.photograph("plan-editor", in: self)
        user.tap("Einheit am Sonntag hinzufügen"); user.expect("Neue Einheit"); user.tap(user.app.buttons["Samstag"].firstMatch)
        user.type("Probeeinheit", into: user.app.textFields["Titel"]); user.settle(); user.photograph("plan-einheit", in: self)
        user.tap("Fertig"); user.expect("Probeeinheit"); user.tap("Sichern")
        user.expect("Woche 3 von 9")
    }

    /// Der Score gilt je Tag: erst der Fortschritt mit Punkten am Eintrag, dann der Wert, und jeder weitere Eintrag verändert ihn sichtbar.
    func testEssenScore() {
        var user = Bediener("ernaehrung", options: ["-frisch", "-eigene", "-zugriffgefragt", "-meldung-steht"])
        user.expect("kcal bis zum Score"); user.settle()
        user.photograph("ablauf-essen-score-schloss", in: self)
        eat("Banane", "1", user)
        user.expect("6 Punkte für den Essen-Score"); user.photograph("ablauf-essen-score-davor", in: self)
        user.tap("Fertig")
        user.expect("kcal bis zum Score")
        user.expectBelow("6 Punkte für den Essen-Score")
        user.app.swipeDown(velocity: .fast)
        eat("Haferflocken", "6", user)
        user.expect("Haferflocken eingetragen"); user.photograph("ablauf-essen-score-erster", in: self)
        user.tap("Fertig")
        user.expectBelow("12 Punkte für den Essen-Score")
        XCTAssertFalse(user.element("kcal bis zum Score").exists, "Genug eingetragen, aber noch kein Score")
        user.app.swipeDown(velocity: .fast)
        eat("Cola", "2", user)
        user.expect("Essen-Score um"); user.photograph("ablauf-essen-score-weniger", in: self)
        XCTAssertTrue(user.element("gesunken").exists, "Cola hebt den Score")
        user.tap("Fertig")
        user.expect("gesunken"); user.photograph("ablauf-essen-score-skala", pages: 2, in: self)
        // Der Eintrag nennt seine Bestandteile.
        user.tap("Cola")
        user.expectBelow("Gesüßte Getränke: −6,6 Punkte"); user.settle()
        user.photograph("ablauf-essen-score-eintrag", in: self)
        // Wofür er zählt, lässt sich von Hand wählen. Das steht danach am Eintrag.
        // „Obst“ steht oben im Menü, „Nichts davon“ läge auf kleinen Bildschirmen unter dem Rand.
        user.tap("Zählt als")
        let fruit = user.app.buttons["Obst"].firstMatch
        XCTAssertTrue(fruit.waitForExistence(timeout: 8)); user.settle()
        user.tap(fruit); user.settle()
        user.photograph("ablauf-essen-score-gruppe", in: self)
        user.tap("Sichern"); user.expect("Cola geändert"); user.settle()
        user.tap("Cola")
        user.expectBelow("hast du selbst gewählt"); user.settle()
        user.photograph("ablauf-essen-score-von-hand", in: self)
        user.tap("Abbrechen")
        user.tap("Alle Bestandteile")
        user.expectBelow("Alkohol: 0 Punkte, kann Punkte kosten"); user.settle()
        user.photograph("ablauf-essen-score-bestandteile", in: self)
        user.tap("Alkohol:")
        user.expect("reinem Alkohol"); user.settle()
        user.photograph("ablauf-essen-score-bestandteil", in: self)
        user.tap("Schließen"); user.settle()
        // Hinter dem „i“ steht, worauf die Menge beruht. Danach startet die App neu.
        user.tap("Alkohol:"); user.expect("reinem Alkohol"); user.settle()
        user.tap("Erklärung zu Alkohol"); user.expect("Zhao 2023"); user.settle()
        user.photograph("ablauf-essen-score-quelle", in: self)
        user = Bediener("ernaehrung")
        user.expect("Beschreiben"); user.settle()
        user.photograph("ablauf-essen-score", pages: 4, in: self)
        user.expectBelow("Punkte für den Essen-Score")
    }

    /// Bilder zum Ansehen: In größter Schrift steht die Veränderung unter dem Namen des Scores, und im Eintrag stehen Balken und Punkte unter dem Bestandteil.
    func testEssenScoreGross() {
        let options = ["-meldung-steht", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var user = Bediener("essen", options: options)
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText("Banane")
        XCTAssertTrue(user.creep(to: user.element("Banane", in: .button)), "„Banane“ ist nicht zu erreichen")
        user.tap("Banane")
        user.tap(user.app.navigationBars.buttons["Eintragen"])
        user.expect("Banane eingetragen"); user.settle(); user.photograph("riesig-essen-score", in: self)
        user = Bediener("mahlzeit", options: options)
        user.expect("Menge"); user.settle(); user.photograph("riesig-essen-eintrag", pages: 4, in: self)
    }

    private func eat(_ name: String, _ portions: String, _ user: Bediener) {
        user.tap("Suchen")
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText(name)
        user.tap(name)
        let amount = user.app.textFields.matching(NSPredicate(format: "label BEGINSWITH %@", "Menge in")).firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 8))
        // Rechts neben die letzte Ziffer, damit das Löschen die vorgeschlagene Menge trifft.
        user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + portions, into: amount, at: amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        user.tap(user.app.navigationBars.buttons["Eintragen"])
    }

    func testKrafttrainingVonAnfangBisEnde() {
        let user = Bediener("training", options: ["-meldung-steht"])
        user.tap("Ganzkörper A starten")
        user.expect("Beenden")
        user.photograph("ablauf-kraft-start", pages: 2, in: self)
        user.app.swipeDown(velocity: .fast)
        user.tap("Satz 1 erledigt")
        user.photograph("ablauf-kraft-pause", in: self)
        user.tap("Pause überspringen")
        user.tap("Beenden")
        user.photograph("ablauf-kraft-ende", pages: 2, in: self)
    }

    func testAssistentAntwortet() {
        let user = Bediener("assistent")
        // Eine Karte der leeren Startseite. Die Leiste „vorschlaege“ gibt es erst im Gespräch.
        user.tap("Wie hart darf ich heute trainieren?")
        user.expect("Du: Wie hart darf ich heute trainieren?")
        Thread.sleep(forTimeInterval: 2)
        user.photograph("ablauf-assistent", pages: 2, in: self)
    }

    /// Eigene Fragen gehen auch ohne Sprachmodell.
    func testEigeneFrageOhneSprachmodell() {
        let user = Bediener("assistent")
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Frag Lichtstand etwas")).firstMatch
        XCTAssertTrue(field.isThere(within: 15))
        user.type("Wie war mein Schlaf?", into: field)
        user.tap("Senden")
        user.expect("Schlafwert")
        XCTAssertFalse(user.element("TelefonSeelsorge").exists, "Unter einer harmlosen Frage steht kein Hinweis")
        user.photograph("ablauf-frage", in: self)
    }

    /// Die Hilfe ist ohne Rollen zu sehen: im Fenster und über der Eingabe, nicht nur irgendwo im Elementbaum.
    func testHinweisSichtbar() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let cases = [("lang", "Mein Schlaf war komisch"), ("kurz", "Mein Wasser war komisch"), ("klar", "Ich will nicht mehr leben")]
        for (suffix, options) in [("", []), ("-gross", large)] {
            for (name, question) in cases {
                let user = Bediener("assistent", options: options)
                let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue IN %@", ["Frag Lichtstand etwas", "Frag etwas"])).firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 15))
                XCTAssertTrue(user.element("Ausführlicher mit Sprachmodell").exists, "Zeile zum Sprachmodell auf der Startseite\(suffix)")
                user.type(question, into: field)
                user.tap("Senden")
                user.expect("Notruf 112 anrufen")
                user.settle()
                // Erst das Bild, dann die Prüfung: Gerade beim Fehler wird es gebraucht.
                user.photograph("ablauf-notruf-\(name)\(suffix)", in: self)
                XCTAssertFalse(user.element("Ausführlicher mit Sprachmodell").exists, "Zeile zum Sprachmodell im Gespräch, \(name)\(suffix)")
                if name == "klar" {
                    XCTAssertFalse(user.app.descendants(matching: .any)["vorschlaege"].exists, "Vorschläge in der Krise\(suffix)")
                    XCTAssertFalse(user.element("trainieren").exists, "Trainingsfrage in der Krise\(suffix)")
                }
                var help = ["Notruf 112 anrufen", "TelefonSeelsorge anrufen, 0800 111 0 111"].map { user.element($0) }
                if name != "klar" { help.append(user.element("Geht es dir nicht gut", in: .staticText)) }
                let top = user.app.navigationBars.firstMatch.frame.maxY
                let bottom = user.app.descendants(matching: .any)["eingabe"].firstMatch.frame.minY
                // In sehr großer Schrift passt auf kleinen iPhones nicht immer beides; dann geht die Hilfe vor.
                for element in suffix.isEmpty ? help + [user.element("Du: \(question)")] : help {
                    XCTAssertTrue(element.exists, "\(name)\(suffix): \(element)")
                    XCTAssertTrue(element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1,
                                  "\(name)\(suffix): \(element.label) bei \(element.frame), sichtbar von \(top) bis \(bottom)")
                }
            }
        }
    }

    /// Vom Hinweis der Übersicht ins Gespräch.
    func testHinweisNachfragen() {
        let user = Bediener("heute")
        let hint = user.app.buttons["hinweis"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 15))
        user.tap(hint); user.settle()
        user.photograph("hinweis", in: self)
        user.tap("Dazu nachfragen")
        user.expect("Was bedeutet der Hinweis")
        user.settle(); user.photograph("hinweis-gespraech", in: self)
        XCTAssertFalse(user.element("TelefonSeelsorge").exists, "Unter der Rückfrage zu einem Hinweis steht keine Notrufnummer")
    }

    func testEinstellungenUnterseiten() {
        let user = Bediener("einstellungen")
        for (row, name) in [("Profil", "profil"), ("Apple Health", "health"), ("Assistent", "assistent"), ("Wie wird gerechnet", "rechnung"), ("Datenquellen", "quellen")] {
            user.tap(row)
            Thread.sleep(forTimeInterval: 0.8)
            user.photograph("einstellungen-\(name)", pages: name == "rechnung" ? 6 : 2, in: self)
            user.tap(user.app.navigationBars.buttons.firstMatch)
        }
        user.tap("Wie wird gerechnet"); user.tap("Erholung")
        user.settle(); user.photograph("einstellungen-rechnung-thema", pages: 2, in: self)
    }

    /// Der gemerkte Maximalpuls steht mit Datum im Profil. Verworfen gilt der nächste, dann die Schätzung, und alles lässt sich zurückholen.
    func testMaximalpuls() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-hoechstpuls"])
        user.tap("Profil"); user.expect("204 S/min"); user.expect("Erreicht am"); user.settle(); user.photograph("maximalpuls", in: self)
        user.tap("Messwert verwerfen"); user.expect("199 S/min")
        user.tap("Messwert verwerfen"); user.expect("Geschätzt"); user.settle(); user.photograph("maximalpuls-verworfen", in: self)
        user.tap("Verworfene wieder zulassen"); user.expect("204 S/min")
    }

    /// Ohne HRV gibt es keine Erholung, aber auch keine leere Seite: Der Ring nennt VoiceOver den Grund, auf der Seite steht er ausgeschrieben.
    func testErholungOhneHRV() {
        let start = Bediener("heute", options: ["-ohne-hrv"]); start.expect("Erholung", timeout: 20); XCTAssertTrue(start.app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", "Erholung", "HRV fehlt")).firstMatch.waitForExistence(timeout: 10), "Der Ring nennt VoiceOver nicht, was fehlt"); start.settle(); start.photograph("heute-ohne-hrv", in: self)
        let page = Bediener("erholung", options: ["-ohne-hrv"]); page.expect("Keine Erholung berechnet", timeout: 20); page.expect("eine gute Messung der HRV"); page.settle()
        page.photograph("erholung-ohne-hrv", pages: 3, in: self)
    }

    /// Die drei Werte kommen als Blatt von unten. Dahinter geht alles wie auf einer Seite, und nach dem Schließen steht wieder die Übersicht da.
    func testDetailsVonHeute() {
        let user = Bediener("heute")
        for name in ["Schlaf", "Erholung", "Belastung"] {
            openRing(name, user); user.settle()
            user.photograph("blatt-\(name.lowercased())", in: self)
            closeSheet(name, user)
        }
        XCTAssertFalse(user.app.staticTexts["Heute Nacht"].exists, "„Heute Nacht“ steht noch auf der Übersicht")
    }

    /// Weiter in ein Blatt hinein und zurück, dann herunterwischen statt „Schließen“.
    func testWertBlattWeiterUndWischen() {
        let user = Bediener("heute")
        openRing("Erholung", user); user.settle()
        // Auch die Übersicht darunter nennt den Ruhepuls und hat eine Kopfleiste.
        let page = user.app.navigationBars["Ruhepuls"]
        guard let tile = user.front(user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ruhepuls"))) else { return XCTFail("Die Kachel „Ruhepuls“ liegt nicht frei") }
        user.tap(tile) { page.waitForExistence(timeout: 10) }
        user.settle(); user.photograph("blatt-erholung-dahinter", in: self)
        guard let back = page.buttons.allElementsBoundByIndex.min(by: { $0.frame.minX < $1.frame.minX }) else { return XCTFail("„Zurück“ fehlt") }
        user.tap(back) { page.waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.app.navigationBars["Erholung"].waitForExistence(timeout: 10), "Zurück führt nicht zur Erholung"); user.settle()
        let bar = user.app.navigationBars["Erholung"], from = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        from.press(forDuration: 0.1, thenDragTo: user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "Herunterwischen schließt das Blatt nicht")
        user.expect("Du siehst Beispieldaten")
    }

    /// „Dazu nachfragen“ aus dem Blatt eines Werts: Es schließt, das Gespräch geht auf, danach ist der Wert wieder da und dann die Übersicht.
    func testWertBlattNachfragen() {
        let user = Bediener("heute")
        guard let name = ["Erholung", "Schlaf"].first(where: { name in
            openRing(name, user); user.settle()
            // Die Hinweise der Übersicht darunter zählen nicht.
            if let hint = user.front(user.app.buttons.matching(identifier: "hinweis")) { user.tap(hint); return true }
            closeSheet(name, user); return false
        }) else { return XCTFail("Weder Erholung noch Schlaf haben in den Beispieldaten einen Hinweis") }
        user.settle(); user.tap("Dazu nachfragen"); user.expect("Was bedeutet der Hinweis", timeout: 20); user.settle()
        XCTAssertFalse(user.app.navigationBars[name].exists, "Das Gespräch liegt über dem Blatt des Werts")
        user.photograph("blatt-nachgefragt", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch)
        XCTAssertTrue(user.app.navigationBars[name].waitForExistence(timeout: 15), "Nach dem Gespräch kommt \(name) nicht wieder"); user.settle()
        closeSheet(name, user)
    }

    private func openRing(_ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        // Genau der Ring: Auch andere Karten nennen „Schlafdauer“ oder „Erholung“.
        let rings = user.app.buttons.matching(NSPredicate(format: "label == %@", name))
        _ = rings.firstMatch.waitForExistence(timeout: 15)
        // Der Testbaum führt auch die Ringe der Nachbartage, die neben dem Bildschirm liegen und für VoiceOver verborgen sind.
        guard let ring = rings.allElementsBoundByIndex.first(where: { user.app.frame.contains($0.frame) }) else { return XCTFail("Ring „\(name)“ ist nicht zu sehen", file: file, line: line) }
        user.tap(ring, file: file, line: line) { user.app.navigationBars[name].waitForExistence(timeout: 10) }
    }

    private func closeSheet(_ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.navigationBars[name].buttons["Schließen"], file: file, line: line) { user.app.navigationBars[name].waitForNonExistence(timeout: 10) }
        user.settle()
    }

    // MARK: Name

    /// In der Einrichtung ist der Name das erste Feld. Leerraum am Rand zählt nicht.
    func testNameInDerEinrichtung() {
        let user = Bediener()
        user.tap("Los geht")
        // Getippt wird auf den Rand der Karte, nicht auf das Feld.
        let name = user.app.textFields["Name"], height = user.app.textFields["Größe in cm"]
        user.type(" Kim ", into: name, at: cardEdge(beside: name, user))
        user.photograph("name-einrichtung-tastatur", in: self)
        user.app.typeText("\n")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "Die Tastatur bleibt offen")
        user.settle(); user.photograph("name-einrichtung", in: self)
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        user.tap("Erklärung zu Größe"); user.expect("Für dein Kalorienziel"); user.settle(); user.photograph("angaben-erklaerung", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        user.type("180", into: height, at: cardEdge(beside: height, user))
        user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
        user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
        user.expect("Guten Tag, Kim!", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Wie heißt du?").exists, "Die App fragt, obwohl der Name da ist")
        user.photograph("name-begruessung", in: self)
    }

    /// Das Polster links in der Karte: Sie beginnt 16 Punkt vom Rand, ihr Inhalt weitere 16 daneben.
    private func cardEdge(beside field: XCUIElement, _ user: Bediener) -> XCUICoordinate {
        _ = field.waitForExistence(timeout: 8); user.settle()
        return user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 23, dy: field.frame.midY))
    }

    /// Ohne Namen fragt die Übersicht. Leerraum lässt sich nicht speichern.
    func testNameNachtragen() {
        let user = Bediener("heute", options: ["-frisch", "-eigene"])
        user.expect("Guten Tag!", timeout: 20); user.settle(); user.photograph("name-fehlt", in: self)
        user.tap("Wie heißt du?")
        let field = user.app.textFields["Name"], save = user.app.buttons["Speichern"].firstMatch
        user.type(" ", into: field)
        XCTAssertFalse(save.isEnabled, "Leerraum gilt als Name")
        user.settle(); user.photograph("name-blatt", in: self)
        field.typeText("Kim")
        user.tap(save) { save.waitForNonExistence(timeout: 10) }
        user.expect("Guten Tag, Kim!"); user.settle()
        XCTAssertFalse(user.element("Wie heißt du?").exists, "Die Frage bleibt stehen")
    }

    /// „Nicht jetzt“ gilt auch nach dem nächsten Start, und mit Beispieldaten fragt die App nie.
    func testNameNichtJetzt() {
        let user = Bediener("heute", options: ["-frisch", "-eigene"])
        user.tap("Wie heißt du?")
        let later = user.app.buttons["Nicht jetzt"].firstMatch
        user.tap(later) { later.waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.element("Wie heißt du?").waitForNonExistence(timeout: 5), "Die Frage bleibt stehen")
        user.settle()
        let again = Bediener("heute", options: ["-eigene"])
        again.expect("Guten Tag!", timeout: 20); again.settle()
        XCTAssertFalse(again.element("Wie heißt du?").exists, "Nach dem nächsten Start fragt die App wieder")
        let demo = Bediener("heute", options: ["-frisch"])
        demo.expect("Du siehst Beispieldaten", timeout: 20)
        XCTAssertFalse(demo.element("Wie heißt du?").exists, "Mit Beispieldaten fragt die App nach dem Namen")
    }

    /// Unter der Begrüßung hat jede Zeile ihre ganze Tippfläche, keine ragt in die nächste.
    func testKopfOhneUeberlappung() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let cases = [(["-wetterfall", "aus"], "Wetter einschalten", "Du siehst Beispieldaten"), (["-wetter"], "Bedeckt, 4 Grad in Hamburg", "Du siehst Beispieldaten"),
                     (["-frisch", "-eigene", "-wetterfall", "aus"], "Wie heißt du?", "Wetter einschalten")]
        for (options, first, second) in cases {
            for size in [[], large] {
                let user = Bediener("heute", options: options + size)
                user.expect(first, timeout: 20); user.settle()
                let upper = user.element(first, in: .button).frame, lower = user.element(second, in: .button).frame, shared = upper.intersection(lower)
                XCTAssertTrue(min(upper.height, lower.height) >= 43.5, "Zu niedrig: „\(first)“ \(upper), „\(second)“ \(lower)")
                XCTAssertTrue(shared.isNull || shared.height < 0.5 || shared.width < 0.5, "„\(first)“ \(upper) und „\(second)“ \(lower) überlappen")
            }
        }
    }

    // MARK: Wetter

    /// Vor dem Einschalten steht da, was das iPhone verlässt. Danach führt die Temperatur zur Quelle.
    func testWetterEinschalten() {
        let user = Bediener("heute", options: ["-wetterfall", "aus"])
        user.tap("Wetter einschalten"); user.expect("auf etwa einen Kilometer gerundeten Standort"); user.settle()
        user.photograph("wetter-aus", in: self)
        let on = user.app.buttons["Einschalten"].firstMatch
        user.tap(on) { on.waitForNonExistence(timeout: 10) }
        user.expect("Bedeckt, 4 Grad in Hamburg"); user.settle()
        XCTAssertFalse(user.element("Wetterdaten von Open-Meteo.com").exists, "Die Quelle steht noch auf der Übersicht")
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Wetterdaten von Open-Meteo.com"); user.expect("Lizenz CC BY 4.0"); user.settle()
        user.photograph("wetter-blatt", in: self)
    }

    /// Ohne Standort nennt das Blatt den Grund und den Weg, nach einem Ladefehler gibt es einen neuen Versuch.
    func testWetterFehlt() {
        let denied = Bediener("heute", options: ["-wetterfall", "gesperrt"])
        denied.settle(); denied.photograph("wetter-gesperrt", in: self)
        denied.tap("Standort gesperrt"); denied.expect("fehlt der Standort"); denied.expect("iPhone-Einstellungen öffnen"); denied.settle()
        denied.photograph("wetter-gesperrt-blatt", in: self)
        let user = Bediener("heute", options: ["-wetterfall", "fehler"])
        user.tap("Wetter nicht geladen"); user.expect("Erneut versuchen"); user.settle(); user.photograph("wetter-fehler-blatt", in: self)
        user.tap("Erneut versuchen"); user.expect("Bedeckt in Hamburg"); user.expect("Lizenz CC BY 4.0")
    }

    /// Auf Fitness führt die Temperatur auch zur Quelle.
    func testWetterAufFitness() {
        let user = Bediener("training", options: ["-wetter"])
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Wetterdaten von Open-Meteo.com")
    }
}
