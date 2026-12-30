import XCTest

/// Gespräch mit Claude gegen den nachgestellten Server: Einrichtung, Karten, jeder Fehlerfall, Essen schätzen und die App ohne Server.
@MainActor
final class KIServerTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    /// Die größte Stufe der Bedienungshilfen.
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private let question = "Wie war mein Training?"

    override func setUp() { continueAfterFailure = true }

    // MARK: Einrichtung und Einstellungen

    /// „Nicht jetzt“ lässt alles, wie es ist. Danach Zustimmung, falscher Code, richtiger Code, Kontingent.
    func testEinrichtung() {
        var user = open("coach", "text", more: ["-server-neu"])
        user.expect("Lichtstand mit Claude"); user.settle()
        user.photograph("coach-neu", in: self)
        user.tap("Lichtstand mit Claude"); user.expect("Darf Claude mitlesen?"); user.settle()
        user.photograph("einrichtung-zustimmung", pages: 3, in: self)
        // Im Blatt zählt der Bereich um das X: Die Seite darunter hat ihre eigene Kopfleiste.
        let close = user.app.buttons.matching(identifier: "Schließen").allElementsBoundByIndex.first { $0.isHittable }?.frame ?? .zero
        seeCleanHead(user, "Zustimmung, gerollt", bar: CGRect(x: close.minX, y: close.minY, width: close.width, height: close.height + 10))
        user.tap("Nicht jetzt"); user.settle()
        XCTAssertEqual(requests(user), 0, "Vor der Zustimmung ging etwas hinaus")
        user.tap("Lichtstand mit Claude"); user.tap("Zustimmen")
        enterCode(user)
        user.settle(); user.photograph("einrichtung-code", in: self)
        seeConnect(user)
        user.tap("Verbinden"); user.expect("Alles bereit"); user.settle()
        user.photograph("einrichtung-fertig", in: self)
        user.tap("Los geht"); user.expect("dieser Woche genutzt"); user.settle()
        user.photograph("coach-verbunden", pages: 2, in: self)

        user = open("coach", "falscherCode", more: ["-server-neu"])
        user.tap("Lichtstand mit Claude"); user.tap("Zustimmen")
        enterCode(user)
        user.tap("Verbinden"); user.expect("Dieser Code gilt nicht"); user.settle()
        user.photograph("einrichtung-falscher-code", in: self)
        seeConnect(user)
    }

    /// Claude ist gewählt, aber der Zugang fehlt. Nach einem Umzug nennt der Hinweis den Einladungscode, nur mit altem Schlüssel den Schlüssel.
    func testZugangFehlt() {
        for (name, options, word, other) in [("umzug", ["-server-umzug"], "neuen Einladungscode", "API-Schlüssel"), ("alter-schluessel", ["-server-umzug", "-alter-schluessel"], "eigener API-Schlüssel", "Einladungscode")] {
            let user = open("assistent", "text", more: options), alert = user.app.alerts.firstMatch
            guard alert.waitForExistence(timeout: 30) else { XCTFail("\(name): Der Hinweis fehlt"); continue }
            user.settle(); user.photograph("zugang-fehlt-\(name)", in: self)
            func says(_ text: String) -> Bool { alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists }
            XCTAssertTrue(says(word), "\(name): Der Hinweis nennt „\(word)“ nicht")
            XCTAssertFalse(says(other), "\(name): Der Hinweis nennt „\(other)“")
            user.tap(alert.buttons["Verstanden"]); user.settle()
            ask("Wie war mein Schlaf?", user); user.expect("Schlafwert", timeout: 15)
            XCTAssertEqual(requests(user), 0, "\(name): Ohne Zugang ging etwas hinaus")
        }
    }

    /// Nach dem Zurückziehen geht nichts mehr hinaus, und das iPhone antwortet selbst.
    func testZustimmungZurueckziehen() {
        let user = open("assistent", "text")
        ask(question, user); user.expect("geh früher ins Bett", timeout: 15)
        user.tap("Assistent einstellen"); user.expect("dieser Woche genutzt"); user.settle()
        user.tap("Zustimmung zurückziehen"); user.tap(user.app.buttons["Zurückziehen"].firstMatch)
        user.confirmNotice("Claude ist aus", picture: ("coach-zurueckgezogen-hinweis", self))
        user.photograph("coach-zurueckgezogen", pages: 2, in: self)
        user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        let before = requests(user)
        XCTAssertGreaterThan(before, 0, "Der Zähler zählt nicht")
        ask("Warum schlafe ich schlecht?", user); user.expect("Schlafwert"); user.settle()
        XCTAssertEqual(requests(user), before, "Nach dem Zurückziehen ging etwas hinaus")
    }

    /// Auf der kürzer gewordenen Seite steht die Bestätigung auch in größter Schrift vor Augen.
    func testZurueckgezogenGross() {
        let user = open("coach", "text", more: Self.largest)
        // In größter Schrift liegt der Satz unter dem Rand.
        user.expectBelow("dieser Woche genutzt"); user.settle()
        XCTAssertTrue(user.scroll(to: user.element("Zustimmung zurückziehen", in: .button)), "Der Knopf fehlt")
        user.tap("Zustimmung zurückziehen"); user.tap(user.app.buttons["Zurückziehen"].firstMatch)
        user.confirmNotice("Claude ist aus", picture: ("riesig-zurueckgezogen", self))
        // Die übrigen Hinweise dieser Seite. Ihr Titel ist fett und trennt nicht.
        for (fall, title) in [("text", "Verbindung gelöscht"), ("loeschenOffline", "Nicht gelöscht"), ("abgelaufen", "Nur hier gelöscht")] {
            let user = open("coach", fall, more: Self.largest)
            user.expectBelow("Verbindung zum Server löschen"); user.settle()
            XCTAssertTrue(user.scroll(to: user.element("Verbindung zum Server löschen", in: .button)), "\(fall): Der Knopf fehlt")
            user.tap("Verbindung zum Server löschen"); user.tap(user.app.buttons["Löschen"].firstMatch)
            user.confirmNotice(title, picture: ("riesig-hinweis-\(fall)", self))
        }
    }

    func testVerbindungLoeschen() {
        var user = open("coach", "text")
        // Das Kontingent kommt nach und schiebt den Knopf nach unten.
        user.expect("dieser Woche genutzt"); user.settle()
        // Der Abschnitt liegt unter dem Rand. Ohne Rollen wäre auch der Nachweis danach nichts wert.
        XCTAssertTrue(user.scroll(to: user.element("Verbindung zu Claude")), "Der Abschnitt fehlt")
        user.tap("Verbindung zum Server löschen"); user.tap(user.app.buttons["Löschen"].firstMatch); user.confirmNotice("Verbindung gelöscht")
        XCTAssertFalse(user.element("Verbindung zu Claude").exists, "Die Verbindung steht noch da")
        user = open("coach", "loeschenOffline")
        user.expect("dieser Woche genutzt"); user.settle()
        user.tap("Verbindung zum Server löschen"); user.tap(user.app.buttons["Löschen"].firstMatch)
        user.expect("Die Verbindung besteht noch", timeout: 20); user.confirmNotice("Nicht gelöscht", picture: ("coach-loeschen-offline", self))
        XCTAssertTrue(user.element("Verbindung zum Server löschen", in: .button).exists, "Ein zweiter Versuch geht nicht")
        // Abgelaufen: Die App verspricht nicht, was sie nicht mehr kann.
        user = open("coach", "abgelaufen")
        user.expect("Deine Anmeldung ist abgelaufen", timeout: 20)
        user.tap("Verbindung zum Server löschen"); user.expect("besteht dein Zugang auf dem Server noch"); user.settle()
        user.photograph("coach-loeschen-abgelaufen", in: self)
        user.tap(user.app.buttons["Löschen"].firstMatch); user.confirmNotice("Nur hier gelöscht")
    }

    /// Gegenprobe zu `umbruchwache()`: Ohne den Schutz meldet sie sich auf jeder der drei Seiten und im Blatt eines Hinweises, mit ihm nicht.
    func testUmbruchwache() {
        for screen in ["assistent", "einrichtung", "schaetzung", "heute"] {
            for isOff in [true, false] {
                let user = open(screen, "text", more: isOff ? ["-silbentrennung"] : [])
                var place = user.app.descendants(matching: .any)
                if screen == "heute" {
                    let hint = place.matching(identifier: "hinweis").firstMatch
                    guard hint.waitForExistence(timeout: 40) else { XCTFail("Kein Hinweis auf der Übersicht"); continue }
                    user.settle()
                    if !hint.isHittable { _ = user.scroll(to: hint) }
                    user.tap(hint)
                    let sheet = place.matching(identifier: "blatttext").firstMatch
                    guard sheet.waitForExistence(timeout: 10) else { XCTFail("Das Blatt ist nicht offen"); continue }
                    // Nur im Blatt suchen, die Seite dahinter meldet sich selbst.
                    place = sheet.descendants(matching: .any)
                }
                let mark = place.matching(identifier: "umbruch").firstMatch, quote = place.matching(identifier: "umbruch-zeichen").firstMatch
                user.settle()
                XCTAssertEqual(mark.waitForExistence(timeout: isOff ? 5 : 1), isOff, "\(screen), Schutz \(isOff ? "aus" : "an")")
                XCTAssertEqual(quote.waitForExistence(timeout: isOff ? 5 : 1), isOff, "\(screen), Schlusszeichen, Schutz \(isOff ? "aus" : "an")")
            }
        }
    }

    /// Gegenprobe zu den Wörtern in `umbruchwache()`: So trennte die App in Version 1.1 zuerst, „Gesundheitsw-/erte“ und „umgerech-/net“ standen in normaler Schrift da.
    func testTrennstellen() {
        for isOld in [true, false] {
            let user = open("assistent", "text", more: isOld ? ["-trennzeichen"] : [])
            let mark = user.app.descendants(matching: .any).matching(identifier: "umbruch-woerter").firstMatch
            user.settle()
            XCTAssertEqual(mark.waitForExistence(timeout: isOld ? 5 : 1), isOld, isOld ? "Die Wache erkennt falsch getrennte Wörter nicht" : mark.label)
            guard isOld, mark.exists else { continue }
            for word in ["Gesundheitswerte", "Wiederholung", "Herzfrequenzvariabilität", "umgerechnet"] { XCTAssertTrue(mark.label.contains(word), "„\(word)“ fehlt: \(mark.label)") }
        }
        // In größter Schrift stehen die Trennstellen da, und iOS hält sich daran.
        let user = open("assistent", "text", more: Self.largest); user.settle()
        XCTAssertFalse(user.app.descendants(matching: .any).matching(identifier: "umbruch-woerter").firstMatch.exists)
    }

    // MARK: Karten

    func testKarten() {
        var user = open("assistent", "werkzeug")
        ask("Wie schlafe ich zurzeit?", user); user.expect("eine halbe Stunde früher", timeout: 20); user.settle()
        user.photograph("ki-gelesen", in: self)
        // VoiceOver liest den Text ohne die Zeichen, mit denen Claude ihn auszeichnet, und ohne Adressen.
        let answer = user.element("recht gleichmäßig").label
        for sign in ["*", "`", "[", "https"] { XCTAssertFalse(answer.contains(sign), "VoiceOver liest „\(sign)“ vor: \(answer)") }
        XCTAssertTrue(answer.contains("Tiefschlaf ist stabil, um 80 min"), answer)
        user.tap("Schlaf der letzten 14 Tage gelesen"); user.settle()
        user.photograph("ki-gelesen-offen", pages: 2, from: 0.68, in: self)

        user = open("assistent", "eintragen")
        ask("Trag 300 ml Wasser und gute Laune ein", user); user.expect("Beides steht drin", timeout: 20); user.settle(); see("Beides steht drin", user); see("300 ml Wasser eingetragen", user)
        user.photograph("ki-eingetragen", in: self)

        user = open("assistent", "plan")
        ask("Mach mir einen Laufplan", user); user.expect("steigert sich langsam", timeout: 20); user.settle()
        seeOnTop("Mach mir einen Laufplan", user)
        user.photograph("ki-plan", pages: 2, from: 0.68, in: self)
        user.tap("Übernehmen"); user.expect("Übernommen"); user.settle()
        XCTAssertTrue(user.element("Öffnen").exists, "Der neue Plan lässt sich nicht öffnen")
        user.photograph("ki-plan-uebernommen", in: self)

        user = open("assistent", "plan")
        ask("Mach mir einen Laufplan", user); user.expect("steigert sich langsam", timeout: 20); user.settle()
        user.tap("Als Entwurf sichern"); user.expect("Als Entwurf gesichert"); user.settle()
        user.photograph("ki-plan-entwurf", in: self)

        user = open("assistent", "aenderung")
        ask("Mach die nächste Woche leichter", user); user.expect("jede Zeile einzeln", timeout: 20); user.expect("3 Einheiten übernehmen"); user.settle()
        XCTAssertTrue(user.element("(ab ").exists, "Die Planänderung nennt kein Datum")
        seeOnTop("Mach die nächste Woche leichter", user)
        user.photograph("ki-aenderung", pages: 2, from: 0.68, in: self)

        user = open("assistent", "routine")
        ask("Bau mir eine kurze Routine", user); user.expect("unter Fitness", timeout: 20); user.settle()
        user.photograph("ki-routine", in: self)
    }

    /// „Öffnen“ schließt das Gespräch, zeigt den Plan allein und bringt danach dasselbe Gespräch zurück. Das Menü der Planseite geht auf.
    func testOeffnenUndZurueck() {
        let user = open("heute", "plan"); user.tap("Frag Lichtstand etwas")
        ask("Mach mir einen Laufplan", user); user.expect("steigert sich langsam", timeout: 20); user.settle()
        user.tap("Übernehmen"); user.expect("Übernommen"); user.settle()
        user.tap("Öffnen"); user.expect("Erledigt"); user.settle(); user.photograph("ki-plan-geoeffnet", in: self)
        user.tap("Optionen für den Plan"); user.expect("Bearbeiten"); user.settle(); user.photograph("ki-plan-menue", in: self)
        user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        XCTAssertTrue(user.app.buttons["Bearbeiten"].waitForNonExistence(timeout: 8), "Das Menü bleibt offen")
        user.tap("Schließen"); user.expect("steigert sich langsam", timeout: 20); user.expect("Übernommen"); XCTAssertTrue(field(user).exists, "Das Gespräch ist nicht wieder offen")
        user.settle(); user.photograph("ki-plan-zurueck", in: self)
    }

    /// Dasselbe mit einer Routine. Auch im Editor geht ein Menü auf, und Getipptes steht danach noch im Feld.
    func testRoutineOeffnenUndZurueck() {
        let user = open("heute", "routine"); user.tap("Frag Lichtstand etwas")
        ask("Bau mir eine kurze Routine", user); user.expect("unter Fitness", timeout: 20); user.settle()
        user.type("Und morgen", into: field(user))
        user.tap("Öffnen"); user.expect("Übung hinzufügen", timeout: 20)
        let name = user.app.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 8)); XCTAssertEqual(name.value as? String, "Kurz und schwer")
        user.settle(); user.photograph("ki-routine-geoeffnet", in: self)
        user.tap("Pause nach dem Satz"); user.expect("Keine Pause"); user.settle(); user.photograph("ki-routine-menue", in: self)
        user.tap("Keine Pause"); user.tap("Abbrechen"); user.tap("Verwerfen")
        user.expect("unter Fitness", timeout: 20); XCTAssertTrue(field(user).exists, "Das Gespräch ist nicht wieder offen")
        XCTAssertTrue((field(user).value as? String ?? "").contains("Und morgen"), "Getipptes ist beim Öffnen verloren")
    }

    /// Verwerfen und Rückgängig in der Karte. Danach steht jeweils da, was gilt.
    func testVerwerfenUndRueckgaengig() {
        var user = open("assistent", "plan")
        ask("Mach mir einen Laufplan", user); user.expect("steigert sich langsam", timeout: 20); user.settle()
        user.tap("Verwerfen"); user.expect("Verworfen"); user.settle()
        user.photograph("ki-plan-verworfen", in: self)
        user = open("assistent", "eintragen")
        ask("Trag 300 ml Wasser und gute Laune ein", user); user.expect("Beides steht drin", timeout: 20); user.settle()
        user.tap("Rückgängig: 300 ml"); user.expect(exactly: "Zurückgenommen"); user.settle()
        user.expect("bevor du das zurückgenommen hast")
        user.photograph("ki-rueckgaengig", in: self)
    }

    /// Ein langer Verlauf: Ab der zweiten Frage liegt Älteres über der Kopfleiste. Weder in Ruhe noch beim Rollen darf dort etwas davon zu sehen sein.
    func testLangerVerlauf() {
        let user = open("assistent", "lang")
        for (index, text) in ["Wie schlafe ich zurzeit?", "Woran liegt das?", "Was mache ich morgen?", "Und übermorgen?"].enumerated() {
            ask(text, user)
            let answers = user.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "eine halbe Stunde früher"))
            XCTAssertTrue(answers.element(boundBy: index).waitForExistence(timeout: 20), "Antwort \(index + 1) fehlt"); user.settle()
            if index > 0 { seeCleanHead(user, "nach Frage \(index + 1)") }
        }
        user.photograph("ki-verlauf-ruhe", in: self)
        for step in 1...4 {
            // Kurze Wege: So liegt unter den Knöpfen mal eine Antwort, mal eine weiße Frage.
            let from = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.3)), to = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.42))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            user.photograph("ki-verlauf-gerollt-\(step)", in: self)
            seeCleanHead(user, "gerollt, Schritt \(step)")
        }
    }

    /// In der größten Schrift stehen „Öffnen“ und „Rückgängig“ untereinander, beide ungetrennt und deshalb gleich hoch.
    func testGroessteSchrift() {
        let user = open("assistent", "plan", more: Self.largest)
        ask("Mach mir einen Laufplan", user); user.expect("steigert sich langsam", timeout: 20); user.settle()
        // Die Karte ist hier mehrere Bildschirme hoch.
        _ = user.scroll(to: user.element("Übernehmen", in: .button))
        user.tap("Übernehmen"); user.expect("Übernommen"); user.settle()
        let undo = user.element("Rückgängig: Plan", in: .button), open = user.element("Öffnen: Plan", in: .button)
        for _ in 0..<6 where !undo.isHittable { user.app.swipeDown(velocity: .slow) }
        XCTAssertTrue(undo.isHittable, "„Rückgängig“ ist nicht zu erreichen")
        user.photograph("riesig-ki-plan-uebernommen", in: self)
        XCTAssertEqual(undo.frame.height, open.frame.height, accuracy: 2, "„Rückgängig“ ist getrennt")
        XCTAssertGreaterThanOrEqual(undo.frame.minY, open.frame.maxY - 1, "Die Knöpfe stehen nicht untereinander")
        XCTAssertLessThanOrEqual(undo.frame.maxX, user.app.frame.maxX, "„Rückgängig“ ragt aus dem Bild")
    }

    /// Große Schrift und Tastatur zugleich, im laufenden Gespräch und beim Essen: Das Feld bleibt frei.
    func testGrosseSchriftMitTastatur() {
        var user = open("assistent", "text", more: Self.large)
        ask(question, user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
        user.tap(field(user)); user.settle()
        user.photograph("gross-gespraech-tastatur", in: self)
        XCTAssertTrue(field(user).isHittable, "Gespräch, große Schrift und Tastatur: Das Feld ist verdeckt")
        for (name, options) in [("gross", Self.large), ("riesig", Self.largest)] {
            user = open("schaetzung", "text", more: options)
            user.expect("Was hast du gegessen?"); user.settle()
            user.photograph("\(name)-essen-start", pages: 3, in: self)
            // Ganz unter der Kopfleiste: Ragt nur der untere Rand hervor, landet der Tipp auf der Leiste.
            let bar = user.app.navigationBars.firstMatch.frame.maxY
            for _ in 0..<4 where !mealField(user).isHittable || mealField(user).frame.minY < bar { user.app.swipeDown() }
            let keyboard = user.app.keyboards.firstMatch
            user.tap(mealField(user)) { keyboard.waitForExistence(timeout: 20) }
            XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "Essen, \(name): Die Tastatur geht nicht auf"); user.settle()
            user.photograph("\(name)-essen-tastatur", in: self)
            XCTAssertTrue(mealField(user).isHittable, "Essen, \(name) und Tastatur: Das Feld ist verdeckt")
        }
    }

    /// Eine Karte und ein Fehler auch auf dem kleinsten iPhone.
    func testKleineSeiten() {
        var user = open("assistent", "mahlzeit")
        ask("Ich hatte Haferbrei und Joghurt", user); user.expect("Mengen geschätzt", timeout: 20); user.settle()
        user.photograph("ki-mahlzeit-karte", pages: 3, from: 0.68, in: self)
        XCTAssertTrue(user.app.buttons["Prüfen"].firstMatch.isHittable, "„Prüfen“ am Korb ist nicht zu erreichen")
        user = open("assistent", "ueberlastet")
        ask(question, user); user.expect("überlastet", timeout: 20); user.settle()
        user.photograph("ki-fehler-karte", in: self)
        see("überlastet", user); see("Antwort ohne Claude", user)
    }

    // MARK: Kein Notfallhinweis

    /// Die App setzt neben die KI keinen Notfallhinweis und fängt nichts ab, vor und nach der Frage und auch dann nicht, wenn keine Antwort kommt.
    func testKeinNotfallhinweis() {
        let complaint = "Ich habe Brustschmerzen"
        for (fall, sentence) in [("text", "geh früher ins Bett"), ("ablehnung", "beantwortet diese Frage nicht"), ("offline", "Keine Internetverbindung"), ("kontingent", "aufgebraucht")] {
            let user = open("assistent", fall)
            XCTAssertTrue(field(user).waitForExistence(timeout: 20)); user.expectNoEmergencyNote("Gespräch, Anfang")
            ask(complaint, user); user.expect(sentence, timeout: 20); user.settle()
            user.photograph("ohne-hinweis-gespraech-\(fall)", in: self); user.expectNoEmergencyNote("Gespräch, \(fall)")
            if fall == "text" {
                XCTAssertTrue(sent(user).contains(complaint), "Gespräch: Die Frage ging nicht an Claude")
                user.tap(field(user)); user.settle(); user.photograph("ohne-hinweis-gespraech-tastatur", in: self); user.expectNoEmergencyNote("Gespräch, Tastatur")
            }
        }
        for (fall, sentence) in [("text", "Bergkäse"), ("keinEssen", "kommt kein Essen vor"), ("ablehnung", "schätzt diese Mahlzeit nicht"), ("offline", "Keine Internetverbindung")] {
            let user = open("schaetzung", fall)
            user.expect("Was hast du gegessen?"); user.expectNoEmergencyNote("Essen, Eingabe")
            estimate(user, complaint); user.expect(sentence, timeout: 20); user.settle()
            user.photograph("ohne-hinweis-essen-\(fall)", in: self); user.expectNoEmergencyNote("Essen, \(fall)")
            if fall == "text" { XCTAssertTrue(sent(user).contains(complaint), "Essen: Die Beschreibung ging nicht an Claude") }
        }
    }

    /// Startseite mit und ohne Tastatur in drei Schriftgrößen: Text und Feld bleiben ganz zu sehen.
    func testStartMitTastatur() {
        for (name, options) in [("", [String]()), ("gross-", Self.large), ("riesig-", Self.largest)] {
            let user = open("assistent", "text", more: options)
            XCTAssertTrue(field(user).isThere(within: 20)); user.settle()
            user.photograph(name + "ki-startseite", in: self)
            user.tap(field(user)); user.settle()
            user.photograph(name + "ki-startseite-tastatur", in: self)
            seeWholeStart(user, name + "Tastatur")
            XCTAssertTrue(field(user).isHittable, name + "Tastatur: Das Feld ist verdeckt")
        }
    }

    /// Eine Mahlzeit aus dem Gespräch steht erst nach „Eintragen“ auf der Prüfseite im Tagebuch.
    func testMahlzeitPruefen() {
        let user = open("assistent", "mahlzeit")
        ask("Ich hatte Haferbrei und Joghurt", user); user.expect("Mengen geschätzt", timeout: 20); user.settle()
        user.expect("noch nicht eingetragen")
        user.photograph("ki-mahlzeit", pages: 2, in: self)
        XCTAssertFalse(user.app.buttons["Übernehmen"].exists, "Eine Mahlzeit lässt sich ungeprüft übernehmen")
        user.tap("Prüfen"); user.expect("Naturjoghurt mit Honig"); user.settle()
        user.photograph("ki-mahlzeit-pruefen", pages: 3, in: self)
        user.tap("Eintragen"); user.settle()
        XCTAssertFalse(user.app.buttons["Prüfen"].exists, "Der Korb ist nach dem Eintragen noch da")
        user.expect("Eingetragen"); user.expect("Geschrieben, bevor du entschieden hast")
        user.photograph("ki-mahlzeit-eingetragen", in: self)
    }

    func testGrosseSchrift() {
        showScreens(["coach"], pages: 3, prefix: "gross-ki-", options: Self.server("text") + Self.large)
        showScreens(["einrichtung"], pages: 5, prefix: "gross-ki-", options: Self.server("text") + ["-server-neu"] + Self.large)
        showScreens(["schaetzung"], pages: 3, prefix: "gross-ki-", options: Self.server("text") + Self.large)
        let setup = open("coach", "text", more: ["-server-neu"] + Self.large)
        setup.tap("Lichtstand mit Claude"); setup.tap("Zustimmen"); enterCode(setup); setup.settle()
        setup.photograph("gross-ki-einrichtung-code", in: self)
        setup.tap("Verbinden"); setup.expect("Alles bereit"); setup.settle()
        setup.photograph("gross-ki-einrichtung-fertig", pages: 2, in: self)
        for (fall, button) in [("werkzeug", nil), ("plan", "Übernehmen"), ("aenderung", "3 Einheiten übernehmen"), ("routine", "Rückgängig"), ("kontingent", "Antwort ohne Claude")] {
            let user = open("assistent", fall, more: Self.large)
            ask(question, user)
            user.settle(); XCTAssertTrue(user.element("Antwort abbrechen").waitForNonExistence(timeout: 60), "\(fall): Die Antwort wird nicht fertig"); user.settle()
            // Höher als sonst: Weiter unten beginnt in dieser Schrift schon die Eingabe, und ein Wischen darauf rollt nichts.
            user.photograph("gross-ki-\(fall)", pages: 5, from: 0.68, in: self)
            if let button { reach(button, user) }
        }
    }

    // MARK: Fehlerfälle

    /// Scheitern nur beim ersten Mal: „Nochmal versuchen“ bringt die Antwort.
    func testVoruebergehendeFehler() {
        for (fall, sentence) in [("abgerissen", "mitten in der Antwort abgebrochen"), ("ueberlastet", "überlastet"), ("zeitlimit", "zu lange gedauert"), ("offline", "Keine Internetverbindung")] {
            let user = open("assistent", fall)
            ask(question, user); user.expect(sentence, timeout: 20); user.settle(); see(sentence, user)
            user.photograph("ki-fehler-\(fall)", in: self)
            if fall == "offline" { XCTAssertEqual(field(user).value as? String, question, "Ohne Netz ist die Frage nicht im Feld") }
            XCTAssertTrue(user.app.buttons["Antwort ohne Claude"].exists, "\(fall): Das iPhone bietet keine eigene Antwort an")
            user.tap("Nochmal versuchen"); user.expect("geh früher ins Bett", timeout: 20)
            XCTAssertFalse(user.element(sentence).exists, "\(fall): Der Fehler steht nach der Antwort noch da")
        }
        // Ohne Netz steht die Frage im Feld. Antwortet das iPhone selbst, gehört sie wieder ins Gespräch.
        let user = open("assistent", "offline")
        ask(question, user); user.expect("Keine Internetverbindung", timeout: 20)
        user.tap("Antwort ohne Claude"); user.expect("Du: \(question)"); user.settle()
        XCTAssertNotEqual(field(user).value as? String, question, "Die beantwortete Frage steht noch im Feld")
        XCTAssertFalse(user.element("Keine Internetverbindung").exists, "Der Fehler steht nach der Antwort noch da")
        user.photograph("ki-offline-ohne-claude", in: self)
    }

    /// Erst eingetragen, dann ein Fehler: Die Karte sagt, was gilt. Nach einem Abriss macht nur Claude weiter.
    func testFehlerNachEintrag() {
        for (fall, sentence) in [("eintragSchema", "Was darüber als eingetragen steht, gilt"), ("eintragAbgerissen", "mitten in der Antwort abgebrochen")] {
            let user = open("assistent", fall)
            ask("Trag 300 ml Wasser ein und sag mir, wie ich geschlafen habe", user); user.expect(sentence, timeout: 20); user.settle()
            user.photograph("ki-fehler-\(fall)", in: self)
            see("300 ml Wasser eingetragen", user); see(sentence, user)
            XCTAssertEqual(user.app.buttons["Antwort ohne Claude"].exists, fall == "eintragSchema", "\(fall): Antwort ohne Claude")
        }
    }

    /// Bleiben bestehen: Das iPhone antwortet auf Wunsch selbst.
    func testBleibendeFehler() {
        let cases = [("ablehnung", "beantwortet diese Frage nicht"), ("abgeschnitten", "bricht hier ab"), ("schema", "keine brauchbare Antwort"), ("kontingent", "aufgebraucht"),
                     ("pause", "macht gerade Pause"), ("veraltet", "aktualisiere Lichtstand"), ("gesperrt", "Zugang ist gesperrt")]
        for (fall, sentence) in cases {
            let user = open("assistent", fall)
            ask(question, user); user.expect(sentence, timeout: 20); user.settle(); see(sentence, user)
            user.photograph("ki-fehler-\(fall)", in: self)
            user.tap("Antwort ohne Claude")
            XCTAssertTrue(user.element("Antwort ohne Claude").waitForNonExistence(timeout: 15), "\(fall): Es kommt keine Antwort vom iPhone"); user.settle()
            if fall == "kontingent" { user.photograph("ki-ohne-claude", in: self) }
            if fall == "abgeschnitten" { XCTAssertFalse(user.element("300 ml Wasser eingetragen").exists, "Aus einer abgeschnittenen Antwort wurde etwas eingetragen") }
        }
    }

    /// Endet die Sperre, während die Karte offen ist, sagt sie es und bietet die Frage noch einmal an. Von selbst geht nichts hinaus.
    func testKontingentWiederDa() {
        let user = open("assistent", "kontingentKurz")
        ask(question, user); user.expect("aufgebraucht", timeout: 20); let before = requests(user)
        XCTAssertFalse(user.app.buttons["Nochmal versuchen"].exists, "Während der Sperre bringt ein neuer Versuch nichts")
        Bediener.call("lichtstand.uhr.vor"); user.expect("Dein Kontingent ist wieder da", timeout: 20); user.settle(); user.photograph("ki-kontingent-wieder-da", in: self)
        XCTAssertFalse(user.element("aufgebraucht").exists, "Der alte Satz steht noch da"); XCTAssertEqual(requests(user), before, "Die Frage ging von selbst hinaus")
        user.tap(user.app.buttons["Nochmal versuchen"].firstMatch) { user.element("Dein Kontingent ist wieder da").waitForNonExistence(timeout: 20) }
        user.expect("geh früher ins Bett", timeout: 20)
        XCTAssertFalse(user.element("Dein Kontingent ist wieder da").exists, "Die Karte steht nach der Antwort noch da")
    }

    /// Der Server nimmt den Verlauf nicht mehr an: Ein neues Gespräch, die Frage steht wieder im Feld.
    func testNeuesGespraech() {
        for (fall, sentence) in [("zulang", "lang geworden"), ("verlauf", "nicht fortsetzen")] {
            let user = open("assistent", fall)
            ask(question, user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
            ask("Und morgen?", user); user.expect(sentence, timeout: 20); user.settle(); see(sentence, user)
            user.photograph("ki-fehler-\(fall)", in: self)
            user.startNewTalk(insteadOf: sentence)
            XCTAssertEqual(field(user).value as? String, "Und morgen?", "Im Feld steht nicht genau die Frage")
            XCTAssertEqual(user.element("Das Ende der letzten Antwort").exists, fall == "zulang", "\(fall): Ende der letzten Antwort")
            user.photograph("ki-neu-nach-\(fall)", in: self)
        }
    }

    /// Claude hat schon eingetragen, dann ist das Gespräch zu Ende: Ein zweites Senden darf dasselbe nicht noch einmal eintragen.
    func testNeuesGespraechNachEintrag() {
        let user = open("assistent", "eintragZulang")
        ask("Wie war mein Schlaf? Und trag 300 ml Wasser ein", user); user.expect("lang geworden", timeout: 20); user.settle()
        see("300 ml Wasser eingetragen", user)
        user.photograph("ki-eintrag-zulang", in: self)
        user.startNewTalk(insteadOf: "lang geworden")
        user.expect("Schon erledigt"); user.settle()
        XCTAssertFalse((field(user).value as? String ?? "").contains("Wasser"), "Die Frage mit dem Eintrag steht wieder im Feld")
        user.photograph("ki-neu-nach-eintrag", in: self)
        ask("Wie war mein Schlaf?", user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Schon erledigt").exists, "Der Hinweis steht nach der nächsten Frage noch da")
        XCTAssertFalse(user.element("300 ml Wasser eingetragen").exists, "Das Wasser wurde noch einmal eingetragen")
    }

    func testAnmeldungAbgelaufen() {
        let user = open("assistent", "abgelaufen")
        ask(question, user); user.expect("Anmeldung ist abgelaufen", timeout: 20); user.settle(); see("Anmeldung ist abgelaufen", user)
        user.photograph("ki-fehler-abgelaufen", in: self)
        user.tap("Neuen Code eingeben"); user.expect("Anmeldung abgelaufen")
        enterCode(user); user.tap("Verbinden"); user.tap("Los geht")
        user.expect("wieder angemeldet"); user.tap("Nochmal versuchen"); user.expect("geh früher ins Bett", timeout: 20)
    }

    func testAbbrechen() {
        let user = open("assistent", "haengt")
        ask(question, user); user.expect("denkt nach"); user.settle()
        user.photograph("ki-denkt-nach", in: self)
        user.tap("Antwort abbrechen"); user.expect("Abgebrochen"); user.settle()
        user.photograph("ki-abgebrochen", in: self)
    }

    // MARK: Essen schätzen

    func testEssenSchaetzen() {
        let user = open("schaetzung", "text")
        user.expect("Was hast du gegessen?"); user.settle()
        user.photograph("essen-eingabe", pages: 2, in: self)
        estimate(user); user.expect("Bergkäse", timeout: 20); user.settle()
        user.photograph("essen-geschaetzt", pages: 2, in: self)
        // Der Käse kommt ohne diese Angaben, das Brötchen nennt sie.
        XCTAssertTrue(user.scroll(to: user.element("mindestens")), "Fehlende Nährwerte zählen als 0")
        XCTAssertEqual(requests(user), 1, "Für eine Schätzung ging nicht genau eine Anfrage hinaus")
    }

    /// Mit Tastatur steht auf der Startseite nur Text, der ganz zu lesen ist: nichts unter der Kopfleiste, nichts im Übergang über dem Eingabefeld.
    private func seeWholeStart(_ user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let top = user.app.navigationBars.firstMatch.frame.maxY, bottom = field(user).frame.minY
        // Nur in den großen Schriften darf auf dem kleinen iPhone etwas fehlen.
        if !place.hasPrefix("gross-"), !place.hasPrefix("riesig-") {
            XCTAssertTrue(user.element("Hallo Demo!", in: .staticText).exists, "\(place): Die Begrüßung fehlt", file: file, line: line)
        }
        for text in ["Hallo Demo!", "kann sich irren", "aus deinen Berichten"] {
            let shown = user.element(text, in: .staticText)
            guard shown.exists else { continue }
            XCTAssertTrue(shown.frame.minY >= top - 1 && shown.frame.maxY <= bottom - 20, "\(place): „\(text)“ ist angeschnitten, \(shown.frame) zwischen \(top) und \(bottom)", file: file, line: line)
        }
    }

    /// Ohne Zugriff und nach einem gescheiterten Laden kennt schon die erste Frage den Grund, warum Messwerte fehlen.
    func testGrundFehlenderWerte() {
        var user = Bediener(options: Self.server("text"))
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        XCTAssertTrue(firstBody(user).contains("fehlt noch der Zugriff"), "Claude erfährt nicht, dass der Zugriff fehlt")
        user.app.terminate()
        user = Bediener(launching: ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE", "-ladefehler", "-zugriffgefragt"] + Self.server("text"))
        XCTAssertTrue(firstBody(user).contains("ließen sich nicht laden"), "Claude erfährt nicht, dass die Werte nicht geladen sind")
    }

    /// Stellt eine Frage aus der Übersicht und liest, was hinausging. Der Zähler liegt unter dem Gespräch.
    private func firstBody(_ user: Bediener) -> String {
        user.tap("Frag Lichtstand"); ask(question, user); user.expect("geh früher ins Bett", timeout: 30)
        user.tap("Schließen"); user.settle()
        return user.element("Anfragen an den Server:").value as? String ?? ""
    }

    /// Laborwerte, Zyklus, Blutzucker, Blutdruck und nicht freigegebene Einträge ändern an der gesendeten Schätzung kein Byte.
    func testEssenKanarie() {
        let bodies = ["schaetzungOhneWerte", "schaetzungMitWerten"].map { screen in
            let user = open(screen, "text")
            user.expect("Was hast du gegessen?", timeout: 40)
            estimate(user); user.expect("Bergkäse", timeout: 20)
            return user.element("Anfragen an den Server:").value as? String ?? ""
        }
        XCTAssertTrue(bodies[0].contains("Zwei Brötchen mit Bergkäse"), "Die Anfrage fehlt: \(bodies[0])")
        XCTAssertEqual(bodies[0], bodies[1], "Geschützte Werte ändern die Anfrage")
    }

    /// Jeder Fehler führt auch zu „Von Hand“.
    func testEssenFehler() {
        let cases = [("ueberlastet", "überlastet"), ("offline", "Keine Internetverbindung"), ("ablehnung", "schätzt diese Mahlzeit nicht"), ("schema", "keine brauchbare Schätzung"),
                     ("kontingent", "aufgebraucht"), ("pause", "macht gerade Pause"), ("abgelaufen", "Anmeldung")]
        for (fall, sentence) in cases {
            let user = open("schaetzung", fall)
            estimate(user); user.expect(sentence, timeout: 20); user.settle()
            user.photograph("essen-fehler-\(fall)", in: self)
            user.expect("Von Hand")
            guard fall == "kontingent" else { continue }
            user.tap("Von Hand eintragen"); user.expect("Essen suchen"); user.settle()
            user.photograph("essen-von-hand", in: self)
        }
    }

    // MARK: Ohne Server

    func testOhneServerKeinClaude() {
        for screen in ["coach", "assistent", "schaetzung", "einstellungen", "start"] {
            let user = Bediener(screen)
            XCTAssertTrue(user.app.staticTexts.firstMatch.waitForExistence(timeout: 20), "\(screen) bleibt leer")
            user.settle()
            for word in ["Claude", "Anthropic", "Einladungscode"] { XCTAssertFalse(user.element(word).exists, "\(screen) nennt „\(word)“, obwohl die App ohne Server gebaut ist") }
            user.photograph("ohne-server-\(screen)", in: self)
        }
    }

    /// Ohne Sprachmodell: Startseite, Tastatur und laufendes Gespräch, auch in großer Schrift.
    func testOhneServerGespraech() {
        for (name, options) in [("", [String]()), ("gross-", Self.large)] {
            let user = Bediener("assistent", options: options)
            XCTAssertTrue(field(user).isThere(within: 20)); user.settle()
            XCTAssertTrue(user.element("Ausführlicher mit Sprachmodell").exists, name + "Startseite: Der Weg zum Sprachmodell fehlt")
            user.tap(field(user)); user.settle()
            user.photograph(name + "ohne-server-tastatur", in: self)
            seeWholeStart(user, name + "ohne Sprachmodell, Tastatur")
            ask("Wie war mein Schlaf?", user); user.expect("Schlafwert", timeout: 15); user.settle()
            XCTAssertFalse(user.element("Ausführlicher mit Sprachmodell").exists, name + "Im Gespräch steht der Weg zum Sprachmodell noch da")
            user.photograph(name + "ohne-server-gespraech", in: self)
            user.tap(field(user)); user.settle()
            user.photograph(name + "ohne-server-gespraech-tastatur", in: self)
        }
    }

    /// Dieselbe Probe wie in „Zyklus“ und „Labor“. Hier steht sie, damit jeder Lauf dieses Teils ein Leck im Gespräch mit Claude bemerkt, auch am Abend.
    func testKanarie() {
        for environment in [Bediener.day, Bediener.evening] { Bediener("kanarie", environment: environment).expectCleanCanary() }
    }

    /// Ohne Apple Intelligence sagt die Seite, warum, und der Knopf führt weiter.
    func testModellNichtVerfuegbar() {
        let user = Bediener("assistent", options: ["-umbruch", "-ohne-modell"])
        user.tap("Ausführlicher mit Sprachmodell"); user.tap("Auf dem iPhone")
        user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        user.expect("Sprachmodell nicht verfügbar"); user.settle()
        user.photograph("modell-nicht-verfuegbar", in: self)
        XCTAssertTrue(user.element("Anderes Sprachmodell wählen").isHittable, "Der Knopf zu den Einstellungen ist verdeckt")
        user.tap("Anderes Sprachmodell wählen"); user.expect("Ohne Sprachmodell")
    }

    // MARK: Hilfen

    private static func server(_ fall: String) -> [String] { ["-server-nachgestellt", fall] }

    private func open(_ screen: String, _ fall: String, more: [String] = []) -> Bediener { Bediener(screen, options: Self.server(fall) + ["-umbruch"] + more) }

    /// Über die Kennung: Der Platzhalter verschwindet, sobald Text im Feld steht.
    private func field(_ user: Bediener) -> XCUIElement { user.app.descendants(matching: .any).matching(identifier: "frage").firstMatch }

    private func ask(_ text: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let target = field(user)
        guard target.isThere(within: 20) else { XCTFail("Das Eingabefeld fehlt", file: file, line: line); return }
        user.type(text, into: target)
        user.tap("Senden", file: file, line: line)
    }

    /// Steht ganz zwischen Titelleiste und Eingabefeld, ist also ohne Rollen zu lesen.
    private func see(_ text: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let target = user.element(text), top = user.app.navigationBars.firstMatch.frame.maxY, bottom = user.app.descendants(matching: .any)["eingabe"].firstMatch.frame.minY
        XCTAssertTrue(target.exists && target.frame.minY >= top - 1 && target.frame.maxY <= bottom + 1,
                      "„\(text)“ liegt nicht im sichtbaren Bereich: \(target.exists ? "\(target.frame)" : "fehlt"), frei von \(top) bis \(bottom)", file: file, line: line)
    }

    /// Der Knopf am Ende einer langen Karte lässt sich erreichen, ohne unter der Eingabe zu liegen.
    private func reach(_ button: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let target = user.element(button, in: .button), bottom = user.app.descendants(matching: .any)["eingabe"].firstMatch.frame.minY
        XCTAssertTrue(target.exists && target.isHittable && target.frame.maxY <= bottom + 1, "„\(button)“ ist nicht zu erreichen: \(target.exists ? "\(target.frame)" : "fehlt"), frei bis \(bottom)", file: file, line: line)
    }

    /// Die Frage steht oben: ganz unter der Titelleiste, egal wie hoch die Karten darunter sind und wie viel seitdem dazukam.
    private func seeOnTop(_ question: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        see("Du: \(question)", user, file: file, line: line)
        let top = user.app.navigationBars.firstMatch.frame.maxY, own = user.element("Du: \(question)").frame.minY
        XCTAssertLessThan(own - top, 60, "Die Frage steht nicht oben, sondern \(own - top) Punkte darunter", file: file, line: line)
    }

    /// Auch auf dem kleinsten iPhone steht der Knopf mit etwas Luft über der Tastatur.
    private func seeConnect(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let button = user.app.buttons["Verbinden"].frame, keyboard = user.app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists && button.maxY <= keyboard.frame.minY - 6, "„Verbinden“ steht nicht frei über der Tastatur: \(button), Tastatur \(keyboard.exists ? "\(keyboard.frame)" : "fehlt")", file: file, line: line)
    }

    private func enterCode(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let target = user.app.textFields["Einladungscode"]
        guard target.isThere(within: 10) else { XCTFail("Das Feld für den Code fehlt", file: file, line: line); return }
        user.type("ABCDEFGH23", into: target)
        XCTAssertEqual(target.value as? String, "ABCDE-FGH23", file: file, line: line)
    }

    private func mealField(_ user: Bediener) -> XCUIElement {
        user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Beschreibung' AND elementType IN {49, 52}")).firstMatch
    }

    private func estimate(_ user: Bediener, _ text: String = "Zwei Brötchen mit Bergkäse") {
        let target = mealField(user)
        guard target.isThere(within: 20) else { XCTFail("Das Feld für die Beschreibung fehlt"); return }
        user.type(text, into: target)
        user.app.swipeUp()
        // Mit dem Schätzen verschwindet das Formular und mit ihm die Tastatur.
        user.tap(user.app.buttons["Schätzen"].firstMatch) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 20) }
    }

    /// Was zuletzt an den nachgestellten Server ging.
    private func sent(_ user: Bediener) -> String { user.element("Anfragen an den Server:").value as? String ?? "" }

    /// Wie viele Anfragen der nachgestellte Server bisher bekam.
    private func requests(_ user: Bediener) -> Int {
        let counter = user.element("Anfragen an den Server:")
        guard counter.waitForExistence(timeout: 5) else { return -1 }
        return Int(counter.label.filter(\.isNumber)) ?? -1
    }
}
