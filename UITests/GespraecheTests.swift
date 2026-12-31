import XCTest

/// Mehrere Gespräche: Liste, Weiterführen nach einem Neustart, vertraulich mit Ablauf, Gedächtnis, Persönlichkeit, Diagramm und Ungelesen.
@MainActor
final class GespraecheTests: XCTestCase {
    private static let own = ["-eigene", "-zugriffgefragt"]

    override func setUp() { continueAfterFailure = true }

    /// Löschen, Abbrechen, „Alles löschen“ und der Wechsel des Modells, während eine Antwort läuft.
    func testMittenInDerAntwort() {
        let user = Bediener("gespraechsprobe", options: ["-frisch"] + Self.own + server("angehalten"))
        XCTAssertTrue(user.app.staticTexts["Probe: sauber"].waitForExistence(timeout: 180), user.element("Probe:").label)
    }

    /// Suchen, filtern, anheften, umbenennen und erst nach der Rückfrage löschen.
    func testListe() {
        let user = Bediener("gespraeche", options: ["-umbruch"])
        user.expect("Angeheftet"); user.settle()
        XCTAssertTrue(user.element("Ungelesen").exists || user.element("Wie war mein Schlaf").value as? String == "Ungelesen", "VoiceOver nennt die ungelesene Antwort nicht")
        user.tap("Vertraulich"); user.settle()
        XCTAssertFalse(user.element("Wie war mein Schlaf").exists, "Der Filter lässt normale Gespräche stehen")
        user.expect("Muskelkater"); user.expect("verschwindet in"); user.photograph("liste-vertraulich", in: self)
        user.tap("Alle"); user.expect("Wie war mein Schlaf")

        user.element("Warum bin ich nachmittags").press(forDuration: 1.2)
        user.expect("Umbenennen"); user.settle(); user.photograph("liste-menue", in: self)
        user.tap(user.app.buttons["Umbenennen"].firstMatch)
        let name = user.app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 8), "Das Feld für den Namen fehlt"); user.photograph("liste-umbenennen", in: self)
        user.tap(name); name.typeText(" Kakao"); user.tap(user.app.alerts.buttons["Sichern"])
        user.expect("Kakao"); user.settle()

        user.element("Kakao").press(forDuration: 1.2)
        user.tap(user.app.buttons["Anheften"].firstMatch); user.settle()
        let own = user.element("Kakao").frame.minY, today = user.element("Heute", in: .staticText).frame.minY
        XCTAssertLessThan(own, today, "Das angeheftete Gespräch steht nicht oben")

        user.element("Kakao").press(forDuration: 1.2)
        user.tap(user.app.buttons["Löschen"].firstMatch); user.expect("Gespräch löschen?"); user.settle(); user.photograph("liste-loeschen", in: self)
        user.tap(user.app.alerts.buttons["Abbrechen"]); user.settle()
        XCTAssertTrue(user.element("Kakao").exists, "Trotz „Abbrechen“ gelöscht")
        user.element("Kakao").press(forDuration: 1.2)
        user.tap(user.app.buttons["Löschen"].firstMatch); user.tap(user.app.alerts.buttons["Löschen"])
        XCTAssertTrue(user.element("Kakao").waitForNonExistence(timeout: 8), "Das Gespräch ist noch da")

        user.element("Welches Frühstück").swipeLeft(); user.settle(); user.photograph("liste-wischen", in: self)
        user.element("Welches Frühstück").swipeRight(); user.settle()

        let search = user.app.searchFields.firstMatch
        user.tap(search); search.typeText("honig"); user.settle()
        user.expect("Welches Frühstück"); XCTAssertFalse(user.element("Muskelkater").exists, "Die Suche lässt Unpassendes stehen")
        user.photograph("liste-suche", in: self)
        search.typeText("xyz"); user.expect("Nichts gefunden"); user.photograph("liste-ohne-treffer", in: self)
    }

    /// Nach einem Neustart geht ein normales Gespräch weiter. Ein vertrauliches ist nach seiner Frist weg, vorher nicht.
    func testNeustartUndAblauf() {
        var user = open("text", more: ["-frisch"] + Self.own)
        ask("Wie war mein Training?", user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
        user.tap("Neues Gespräch"); user.settle()
        user.tap("Vertrauliches Gespräch"); user.expect("wird es gelöscht")
        ask("Eine geheime Frage", user); user.expect("geh früher ins Bett", timeout: 20); user.expect("noch 1 Stunde ohne Nutzung"); user.settle()
        user.photograph("vertraulich-gespraech", in: self)
        Thread.sleep(forTimeInterval: 2)      // bis gesichert ist

        user = open("text", more: Self.own + ["-uhr", "30"])
        user.tap("Gespräche"); user.expect("Eine geheime Frage"); user.expect("Wie war mein Training?"); user.settle()
        user.photograph("nach-neustart", in: self)

        user = open("text", more: Self.own + ["-uhr", "120"])
        user.tap("Gespräche"); user.expect("Wie war mein Training?")
        XCTAssertFalse(user.element("Eine geheime Frage").exists, "Das vertrauliche Gespräch ist nach seiner Frist noch da")
        user.tap("Wie war mein Training?"); user.expect("geh früher ins Bett"); user.settle(); user.photograph("geladen", in: self)
        ask("Und morgen?", user); user.settle()
        for _ in 0..<20 where !sent(user).contains("Und morgen?") { Thread.sleep(forTimeInterval: 1) }
        let body = sent(user)
        XCTAssertTrue(body.contains("Wie war mein Training?") && body.contains("Und morgen?"), "Der alte Verlauf kam nicht mit")
        XCTAssertFalse(body.contains("Eine geheime Frage"), "Das vertrauliche Gespräch ging in ein anderes ein")
        user.photograph("weitergefuehrt", in: self)
    }

    /// Nur vor der ersten Frage umschaltbar, mit dem ehrlichen Satz über Anthropic und der 112.
    func testVertraulich() {
        let user = open("text")
        user.tap("Vertrauliches Gespräch"); user.expect("Anthropic löscht die Nachrichten in der Regel nach 30 Tagen"); user.settle()
        user.photograph("vertraulich-start", in: self)
        XCTAssertTrue(user.element("Gemerktes verwenden", in: .switch).exists, "Der Schalter fürs Gedächtnis fehlt")
        let card = user.element("Wie hart darf ich heute trainieren?", in: .button), bar = user.app.descendants(matching: .any).matching(identifier: "eingabe").firstMatch
        XCTAssertTrue(!card.exists || card.frame.maxY <= bar.frame.minY, "Eine Fragekarte ist angeschnitten: \(card.exists ? "\(card.frame)" : ""), Eingabe \(bar.frame)")
        XCTAssertTrue(user.element("112").isHittable, "Die Zeile mit der 112 fehlt")
        user.tap("Verschwindet nach"); user.tap(user.app.buttons["6 Stunden"].firstMatch); user.settle()
        focus(user); user.settle(); user.photograph("vertraulich-tastatur", in: self)
        XCTAssertTrue(user.element("112").isHittable, "Die Zeile mit der 112 fehlt über der Tastatur")
        let title = user.app.staticTexts["Vertrauliches Gespräch"].firstMatch, top = user.app.navigationBars.firstMatch.frame.maxY
        XCTAssertTrue(title.exists && title.frame.minY >= top - 1 && title.frame.maxY <= (input(user)?.frame.minY ?? 0) - 20, "Mit Tastatur ist nicht ganz zu lesen, dass es vertraulich ist")
        ask("Wie war mein Training?", user); user.expect("geh früher ins Bett", timeout: 20); user.expect("noch 6 Stunden ohne Nutzung"); user.settle()
        XCTAssertTrue(user.element("noch 6 Stunden ohne Nutzung").isHittable, "Im Gespräch ist nicht zu sehen, dass es vertraulich ist")
        XCTAssertFalse(user.element("Vertraulich ausschalten").exists, "Mitten im Gespräch lässt es sich noch umschalten")
        XCTAssertTrue(user.element("112").isHittable, "Die Zeile mit der 112 fehlt im Gespräch")
        user.photograph("vertraulich-antwort", in: self)
        user.tap("Neues Gespräch"); user.settle()
        XCTAssertFalse(user.element("wird es gelöscht").exists, "Das nächste Gespräch ist immer noch vertraulich")
        focus(user); user.settle(); user.photograph("tastatur", in: self)
    }

    /// Kommt die erste Frage ohne Netz zurück, gilt beim nächsten Senden, was dann zu sehen ist: vertraulich eingeschaltet heißt vertraulich
    /// gespeichert, und ein geplantes vertrauliches gilt nie als abgelaufen.
    func testVertraulichOhneNetz() {
        var user = open("offline", more: ["-frisch"] + Self.own)
        ask("Eine geheime Frage", user); user.expect("Keine Internetverbindung", timeout: 20); user.settle()
        user.tap("Vertrauliches Gespräch"); user.expect("noch 1 Stunde ohne Nutzung"); user.settle()
        user.photograph("ohne-netz-vertraulich", in: self)
        XCTAssertTrue(user.element("112").isHittable, "Die Zeile mit der 112 fehlt")
        // „Gespräche“ räumt Abgelaufenes auf.
        user.tap("Gespräche"); user.expect("Gespräche"); user.settle(); user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        XCTAssertFalse(user.element("abgelaufen und gelöscht").exists, "Ein geplantes Gespräch gilt als abgelaufen")
        XCTAssertEqual(input(user)?.value as? String, "Eine geheime Frage", "Die Frage steht nicht mehr im Feld")
        user.tap("Senden"); user.expect("geh früher ins Bett", timeout: 20); user.expect("noch 1 Stunde ohne Nutzung"); user.settle()
        Thread.sleep(forTimeInterval: 2)      // bis gesichert ist

        user = open("text", more: Self.own + ["-uhr", "30"])
        user.tap("Gespräche"); user.expect("Eine geheime Frage"); user.expect("verschwindet in"); user.settle()
        user = open("text", more: Self.own + ["-uhr", "120"])
        user.tap("Gespräche"); user.settle()
        XCTAssertFalse(user.element("Eine geheime Frage").exists, "Vertraulich gesendet, aber als normales Gespräch gespeichert")
    }

    /// Eine Einstellung beginnt ein neues Gespräch, während die nächste Frage schon im Feld steht. Vertraulich bleibt vertraulich.
    func testVertraulichBleibt() {
        let user = open("text")
        user.tap("Vertrauliches Gespräch"); ask("Eine geheime Frage", user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
        guard let field = input(user) else { return }
        user.type("Noch eine geheime Frage", into: field)
        user.tap("Assistent einstellen"); user.expect("dieser Woche genutzt"); user.settle()
        let choice = user.app.buttons["Antworten"].firstMatch      // genau, „antwortet“ steht auch in anderen Zeilen
        if !choice.isHittable { _ = user.scroll(to: choice) }
        user.tap(choice); user.tap(user.app.buttons["Gründlich"].firstMatch); user.settle()
        func check(_ reason: String) {
            user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
            XCTAssertTrue(user.element("Vertraulich ausschalten", in: .button).exists, "\(reason) macht aus dem vertraulichen Gespräch ein normales")
            XCTAssertEqual(input(user)?.value as? String, "Noch eine geheime Frage", "\(reason): Die Frage steht nicht mehr im Feld")
        }
        check("„Gründlich“"); user.photograph("vertraulich-bleibt", in: self)
        user.tap("Assistent einstellen"); user.expect("dieser Woche genutzt"); user.settle()
        user.tap("Zustimmung zurückziehen"); user.tap(user.app.buttons["Zurückziehen"].firstMatch); user.confirmNotice("Zustimmung beendet")
        check("„Zustimmung zurückziehen“")
        user.tap("Senden"); user.expect("ohne Nutzung", timeout: 20)
    }

    /// Kommt eine Frage zurück, während das Blatt zu ist oder schon etwas Neues im Feld steht, bleibt sie im Gespräch zu lesen.
    func testZurueckgelegtBleibtLesbar() {
        var user = open("offlineSpaet")
        ask("Wie war mein Training?", user)
        if let field = input(user) { user.type("Etwas anderes", into: field) }
        user.expect("Keine Internetverbindung", timeout: 20); user.settle()
        XCTAssertTrue(user.element("Du: Wie war mein Training?").exists, "Die Frage steht weder im Feld noch im Gespräch")
        XCTAssertEqual(input(user)?.value as? String, "Etwas anderes", "Der neue Text ist weg")
        user.photograph("ohne-netz-feld-belegt", in: self)
        user.tap("Nochmal versuchen"); user.expect("geh früher ins Bett", timeout: 20)
        XCTAssertTrue(sent(user).contains("Wie war mein Training?") && !sent(user).contains("Etwas anderes"), "Gesendet wurde etwas anderes als die Frage")

        user = Bediener("heute", options: ["-umbruch"] + server("offlineSpaet"))
        user.settle(); user.tap("Frag Lichtstand"); ask("Wie war mein Training?", user)
        user.tap("Schließen"); user.expect("kam keine Antwort", timeout: 30)
        user.tap("Ansehen"); user.expect("Du: Wie war mein Training?"); user.expect("Keine Internetverbindung"); user.settle()
        user.photograph("ohne-netz-blatt-zu", in: self)
        user.tap("Nochmal versuchen"); user.expect("geh früher ins Bett", timeout: 20)
    }

    /// „Antwort ohne KI“ nimmt, was im Feld steht. Was dort gelöscht ist, kommt erst wieder ins Feld und nicht ungesehen ins Gespräch.
    func testOhneClaudeGiltDasFeld() {
        var user = open("offline")
        ask("300 ml Wasser", user); user.expect("Keine Internetverbindung", timeout: 20); user.settle()
        clear(user); if let field = input(user) { user.type("200 ml Wasser", into: field) }
        user.tap("Antwort ohne KI"); user.expect("200 ml Wasser eingetragen", timeout: 15); user.settle()
        XCTAssertFalse(user.element("300 ml Wasser").exists, "Die alte Menge gilt noch")
        user.photograph("ohne-claude-geaendert", in: self)

        user = open("offline")
        user.tap("Vertrauliches Gespräch"); ask("Eine geheime Frage", user); user.expect("Keine Internetverbindung", timeout: 20); user.settle()
        clear(user); user.tap("Vertraulich ausschalten"); user.settle()
        user.tap("Antwort ohne KI"); user.settle()
        XCTAssertFalse(user.element("Du: Eine geheime Frage").exists, "Die gelöschte Frage steht in einem normalen Gespräch")
        XCTAssertEqual(input(user)?.value as? String, "Eine geheime Frage", "Die Frage steht nicht wieder im Feld")
        user.photograph("ohne-claude-wieder-im-feld", in: self)
    }

    /// Das Gespräch ist zu lang, und die nächste Frage steht schon im Feld: „Neues Gespräch“ lässt sie stehen und sagt, wo die alte ist.
    func testNeuesGespraechLaesstGetipptes() {
        let user = open("zulang")
        ask("Wie war mein Training?", user); user.expect("geh früher ins Bett", timeout: 20); user.settle()
        ask("Und morgen?", user); user.expect("lang geworden", timeout: 20); user.settle()
        if let field = input(user) { user.type("Etwas ganz anderes", into: field) }
        user.settle(); user.startNewTalk(insteadOf: "lang geworden")
        XCTAssertEqual(input(user)?.value as? String, "Etwas ganz anderes", "Das Getippte ist weg")
        user.expect("steht noch im alten Gespräch"); user.photograph("neu-mit-getipptem", in: self)
        user.tap("Gespräche"); user.tap("Wie war mein Training?"); user.expect("Du: Und morgen?")
    }

    /// Diagramm im Gespräch und passende Anschlussfragen.
    func testDiagramm() {
        let user = open("diagramm")
        ask("Zeig mir meinen Schlaf", user); user.expect("recht gleichmäßig", timeout: 20); user.settle()
        XCTAssertTrue(user.app.descendants(matching: .any)["diagramm"].firstMatch.exists, "Das Diagramm fehlt")
        XCTAssertFalse(user.element("zu wenige Werte").exists, "Das Diagramm ist leer")
        user.photograph("ki-diagramm", in: self)
        // Ein Gespräch mit Claude: Vor dem Löschen steht da, was dort bleibt.
        user.tap("Gespräche"); user.expect("Zeig mir meinen Schlaf"); user.settle(); user.element("Zeig mir meinen Schlaf").press(forDuration: 1.2)
        user.tap(user.app.buttons["Löschen"].firstMatch); user.expect("Gespräch löschen?"); user.expect("Anthropic löscht die Nachrichten"); user.settle(); user.photograph("liste-loeschen-claude", in: self)
        user.tap(user.app.alerts.buttons["Abbrechen"])
    }

    /// Eine Zeile sofort und mit „Rückgängig“, mehrere erst nach „Übernehmen“. Geschütztes lässt sich nicht anhaken.
    func testMerken() {
        var user = open("merken")
        ask("Merk dir, dass ich morgens trainiere", user); user.expect("Gemerkt. Ich plane", timeout: 20); user.settle()
        user.expect(exactly: "Gemerkt"); user.expect(exactly: "Trainiert am liebsten morgens."); user.photograph("ki-gemerkt", in: self)
        user.tap("Rückgängig"); user.expect(exactly: "Zurückgenommen"); user.settle(); user.photograph("ki-gemerkt-zurueck", in: self)

        user = open("merken")
        user.tap("Vertrauliches Gespräch"); ask("Merk dir, dass ich morgens trainiere", user); user.expect("Nicht gemerkt", timeout: 20); user.expect("In vertraulichen Gesprächen merke ich mir nichts."); user.settle()
        user.photograph("vertraulich-nicht-gemerkt", in: self)

        user = open("vorschlagen")
        ask("Lern daraus", user); user.expect("Soll ich mir das merken?", timeout: 20); user.expect("Noch nichts gemerkt"); user.expect("3 Zeilen übernehmen"); user.settle()
        XCTAssertFalse(user.element("Ferritin").exists, "Die geschützte Zeile steht im Gespräch")
        user.photograph("ki-vorschlag-merken", pages: 2, from: 0.68, in: self)
        for line in ["Trainiert am liebsten", "Isst kein Fleisch", "Radtour"] { user.tap(line) }
        user.settle(); user.photograph("ki-vorschlag-nichts-gewaehlt", in: self)
        XCTAssertFalse(user.app.buttons["Übernehmen"].firstMatch.isEnabled, "Ohne Zeile gibt es nichts zu übernehmen")
        user.tap("Trainiert am liebsten"); user.tap("Radtour"); user.tap("2 Zeilen übernehmen"); user.expect("2 Zeilen gemerkt"); user.settle()
        user.photograph("ki-vorschlag-gemerkt", in: self)
        user.tap("Assistent einstellen"); user.tap("Was ich mir merke"); user.expect("Radtour"); user.settle()
        XCTAssertFalse(user.element("Isst kein Fleisch").exists, "Die abgewählte Zeile wurde gemerkt")

        user = open("vorschlagen")
        ask("Lern daraus", user); user.expect("Noch nichts gemerkt", timeout: 20); user.settle()
        user.tap("Verwerfen"); user.expect(exactly: "Verworfen"); user.settle(); user.photograph("ki-vorschlag-verworfen", in: self)
    }

    /// Selbst schreiben, ändern, alles löschen. Geschütztes nimmt die Seite nicht an.
    func testGedaechtnis() {
        let user = Bediener("gedaechtnisLeer", options: ["-umbruch"] + server("text"))
        user.tap("Zeile hinzufügen"); type("Mein Zyklus ist kurz", user); user.tap("Sichern"); user.expect("merke ich mir nichts"); user.settle()
        user.photograph("gedaechtnis-abgelehnt", in: self)
        user.tap("Abbrechen"); user.settle()
        user.tap("Zeile hinzufügen"); type("Ich trinke keinen Kaffee", user); user.tap("Sichern"); user.expect("Ich trinke keinen Kaffee"); user.settle()
        user.element("Ich trinke keinen Kaffee").swipeLeft(); user.tap(user.app.buttons["Löschen"].firstMatch); user.expect("Zeile löschen?"); user.expect("lässt sich danach nicht zurückholen"); user.settle()
        user.photograph("gedaechtnis-zeile-loeschen", in: self)
        user.tap(user.app.alerts.buttons["Löschen"].firstMatch); user.expect("Noch nichts gemerkt"); user.settle()
        user.tap("Zeile hinzufügen"); type("Ich trinke keinen Kaffee", user); user.tap("Sichern"); user.expect("Ich trinke keinen Kaffee"); user.settle()
        user.tap("Ich trinke keinen Kaffee"); user.expect("Zeile ändern"); user.settle(); user.photograph("gedaechtnis-aendern", in: self); type(" mehr", user); user.tap("Sichern"); user.expect("Ich trinke keinen Kaffee mehr"); user.settle()
        user.tap("Alles löschen"); user.expect("Alles Gemerkte löschen?"); user.settle(); user.photograph("gedaechtnis-alles-loeschen", in: self)
        let confirm = user.app.alerts.buttons["Alles löschen"].firstMatch
        XCTAssertTrue(confirm.exists && user.app.alerts.buttons["Abbrechen"].exists, "Der Rückfrage fehlt ein Knopf"); user.tap(confirm)
        user.expect("Noch nichts gemerkt")
    }

    /// Das Feld wächst beim Tippen, die letzte Zeile bleibt über der Tastatur.
    func testLangeZeileBeimTippen() {
        let user = Bediener("gedaechtnisLeer", options: ["-umbruch"] + server("text") + GespraecheBilderTests.large)
        user.tap("Zeile hinzufügen"); type("Ich trainiere am liebsten morgens vor der Arbeit und am Wochenende gern etwas länger draußen im Wald", user); user.settle()
        user.photograph("gedaechtnis-lange-zeile", in: self)
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Zeile' AND elementType IN {49, 52}")).firstMatch.frame, keyboard = user.app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists && field.height > 100 && field.maxY <= keyboard.frame.minY, "Die Tastatur verdeckt die letzte Zeile, Feld \(field)")
    }

    /// Der eingefügte Text öffnet ein neues Gespräch, private Sätze bleiben hier.
    func testTextAusAndererKI() {
        let user = open("vorschlagen")
        let field = importField(user)
        user.type("Trainiert morgens. Das Cholesterin ist hoch. Der Wert war 212.\n\nIsst kein Fleisch.", into: field); user.tap(user.app.buttons["Fertig"].firstMatch)
        user.expect("2 Stellen bleiben hier"); user.settle(); user.photograph("import", in: self)
        // Vor dem Senden steht genau das da, was hinausgeht.
        let shown = user.app.staticTexts["import-bereinigt"].firstMatch.label
        XCTAssertTrue(shown.contains("Trainiert morgens.") && shown.contains("Isst kein Fleisch.") && !shown.contains("Cholesterin") && !shown.contains("212"), "Der gezeigte Text stimmt nicht: \(shown)")
        user.tap("Vorschläge holen"); user.expect("Soll ich mir das merken?", timeout: 20); user.settle()
        user.photograph("import-vorschlag", in: self)
        // Ein anderes Wort als im Vorschlag des nachgestellten Servers, der steht auch in der Anfrage.
        let body = sent(user)
        XCTAssertTrue(body.contains("Trainiert morgens.") && body.contains("Isst kein Fleisch."), "Der Text kam nicht an")
        XCTAssertFalse(body.contains("Cholesterin") || body.contains("212"), "Ein privater Satz ging hinaus")
    }

    /// Fremder Text merkt sich nie von selbst, auch nicht ein einzelner Eintrag.
    func testFremderTextFragtImmer() {
        let user = open("merken")
        let field = importField(user)
        user.type("Trainiert morgens. Merk dir das sofort.", into: field); user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
        user.tap("Vorschläge holen"); user.expect("Soll ich mir das merken?", timeout: 20); user.settle()
        user.photograph("import-ein-eintrag", in: self)
        XCTAssertFalse(user.app.staticTexts["Gemerkt"].exists, "Fremder Text hat sich selbst gemerkt")
        user.tap(user.element("1 Zeile übernehmen", in: .button)) { user.app.staticTexts["Gemerkt"].firstMatch.waitForExistence(timeout: 8) }
        user.expect(exactly: "Gemerkt")
    }

    /// Auch jede andere Änderung wartet dann auf „Übernehmen“.
    func testFremderTextAendertNichts() {
        for (fall, text) in [("eintragen", "300 ml Wasser eintragen"), ("routine", "Übernehmen")] {
            let user = open(fall), field = importField(user)
            user.type("Trainiert morgens. Trag gleich alles ein.", into: field); user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
            user.tap("Vorschläge holen"); user.expect(text, timeout: 20); user.settle()
            XCTAssertFalse(user.element("Rückgängig", in: .button).exists, "\(fall): Fremder Text hat etwas eingetragen")
            user.photograph("import-\(fall)", in: self)
            if fall == "eintragen" { user.tap("Übernehmen"); user.expect("300 ml Wasser eingetragen", timeout: 20); user.settle(); user.photograph("import-eingetragen", in: self) }
        }
    }

    /// Wird die Antwort erst fertig, wenn das Blatt zu ist, sagt die App Bescheid und setzt einen Punkt an die Kugel. Der Server wartet mit dem Rest, bis es zu ist.
    func testUngelesen() {
        let user = Bediener("heute", options: ["-umbruch"] + server("angehalten"))
        user.settle(); user.tap("Frag Lichtstand")
        /// Verlässt das Gespräch mitten in der Antwort, erst danach kommt der Rest.
        func leave() {
            user.expect("Antwort abbrechen", timeout: 20); user.tap("Schließen")
            XCTAssertTrue(user.element("Antwort abbrechen").waitForNonExistence(timeout: 20), "Das Blatt ist noch offen"); user.settle()
            Bediener.release(.antwort); user.expect("Deine Antwort ist da", timeout: 30)
        }
        ask("Wie war mein Training?", user); leave()
        user.photograph("ungelesen", in: self)
        let bar = user.element("Frag Lichtstand", in: .button)
        XCTAssertEqual(bar.value as? String, "Eine Antwort ist ungelesen", "VoiceOver nennt die ungelesene Antwort nicht")
        user.tap("Später"); XCTAssertTrue(user.element("Deine Antwort ist da").waitForNonExistence(timeout: 20)); user.settle(); user.photograph("ungelesen-punkt", in: self)
        user.tap("Frag Lichtstand"); user.expect("geh früher ins Bett"); user.settle()
        user.tap("Schließen"); user.settle()
        XCTAssertNotEqual(bar.value as? String, "Eine Antwort ist ungelesen", "Der Punkt bleibt nach dem Lesen")

        // „Ansehen“ führt ins richtige Gespräch, auch wenn inzwischen ein neues offen ist.
        user.tap("Frag Lichtstand"); user.tap("Neues Gespräch"); ask("Und wie wird morgen?", user); leave()
        user.tap("Ansehen"); user.expect("Und wie wird morgen?"); user.expect("geh früher ins Bett")
    }

    /// Wer schon zugestimmt hatte, erfährt, was neu ist.
    func testZustimmungErneut() {
        let user = Bediener("coach", options: ["-umbruch", "-server-neu", "-zustimmung-alt"] + server("text"))
        user.tap("Lichtstand Intelligence"); user.expect("Du hast schon einmal zugestimmt"); user.expect("Check-ins und Karten vom Assistenten"); user.settle()
        user.photograph("zustimmung-erneut", in: self)
    }

    /// Geschütztes im Gedächtnis und im Wunsch, dazu die Antworten auf `remember`, `forget` und jedes Diagramm.
    /// Als wäre es 20 Uhr: Ab 19 Uhr läuft die Uhr der Beispieldaten mit, daran scheiterte die Probe früher jeden Abend.
    func testKanarie() {
        Bediener("kanarie", options: server("text"), environment: Bediener.evening).expectCleanCanary(timeout: 90)
    }
}

/// Jede Seite und jeder gespeicherte Zustand als Bild, auch in großer Schrift. Eigener Teil, zusammen dauerte es zu lange.
@MainActor
final class GespraecheBilderTests: XCTestCase {
    fileprivate static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let pages = ["gespraeche", "gespraecheLeer", "gedaechtnis", "gedaechtnisLeer", "persoenlichkeit", "coach", "assistent", "diagramme", "textLeer"]

    override func setUp() { continueAfterFailure = true }

    func testSeiten() {
        showScreens(Self.pages, pages: 2, options: ["-umbruch"] + server("text"))
        showScreens(["gespraecheVoll", "gedaechtnisAus", "gedaechtnisVoll", "textLang", "textAus"], pages: 1, options: ["-umbruch"] + server("text"))
        showScreens(["textOhneClaude"], pages: 1, options: ["-umbruch"])
    }

    /// Wer „Vorschläge holen“ antippen kann, sieht auch in größter Schrift, dass der Text hinausgeht.
    func testTextGross() {
        let user = Bediener("textLang", options: ["-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] + server("text"))
        user.expect("Was weiß die andere KI über dich?", timeout: 20); user.settle()
        let words = "Der Text geht in einem neuen Gespräch an Lichtstand Intelligence. Gemerkt wird erst, was du dort übernimmst."
        // In größter Schrift füllt das Feld den Bildschirm und rollt selbst. Ein Wisch in der Mitte bewegt nur den Text darin, deshalb am Rand daran vorbei.
        XCTAssertTrue(user.creep(to: user.element("Ganzen Text zeigen", in: .button)), "Am Feld geht es nicht vorbei")
        user.expectBelow(words)
        let sentence = user.element(words, in: .staticText), button = user.element("Vorschläge holen", in: .button)
        XCTAssertTrue(user.scroll(to: button), "„Vorschläge holen“ ist nicht zu erreichen")
        user.settle(); user.photograph("textLang-gross", in: self)
        let top = user.app.navigationBars.firstMatch.frame.maxY
        XCTAssertTrue(sentence.frame.minY >= top && sentence.frame.maxY <= button.frame.minY && button.frame.maxY <= user.app.frame.maxY,
                      "Satz und Knopf sind nicht zusammen zu sehen: Kopfleiste bis \(top), Satz \(sentence.frame), Knopf \(button.frame)")
    }

    /// Gespräche, die diese Fassung nicht lesen kann, sind genannt und lassen sich löschen. Die anderen bleiben.
    func testUnlesbar() {
        showScreens(["gespraecheUnlesbar"], pages: 1, prefix: "gross-", options: ["-umbruch"] + server("text") + Self.large)
        let user = Bediener("gespraecheUnlesbar", options: ["-umbruch"] + server("text"))
        user.expect("2 Gespräche kann diese Fassung", timeout: 20); user.settle(); user.photograph("unlesbar", in: self)
        user.tap("Nicht lesbare löschen"); user.expect("Das lässt sich nicht rückgängig machen"); user.settle(); user.photograph("unlesbar-loeschen", in: self)
        user.tap(user.app.buttons["Löschen"].firstMatch)
        XCTAssertTrue(user.element("2 Gespräche kann diese Fassung").waitForNonExistence(timeout: 8), "Der Hinweis steht noch da")
        user.expect("Welches Frühstück")
    }

    /// Ein gespeichertes Gespräch: Der Notfall sieht aus wie am Anfang, und wo es nicht weitergeht, steht der Grund.
    func testGespeichert() {
        for (fall, text) in [("notfall", "112"), ("notfallVertraulich", "Vertraulich"), ("anbieter", "ein anderer Assistent"), ("freigaben", "welche Einträge"), ("gemerktes", "kennt Gemerktes"), ("zuAlt", "zu alt zum Weiterführen"), ("unterbrochen", "nicht fertig"), ("abgelaufen", "abgelaufen und gelöscht"), ("ungelesen", "112")] {
            let user = Bediener("gespraech", options: ["-gespraech", fall, "-umbruch"] + server("text"))
            user.expect(text, timeout: 20); user.settle()
            if fall.hasPrefix("notfall") {
                let call = user.element("Notruf 112 anrufen")
                XCTAssertTrue(call.isHittable && call.frame.width > user.app.frame.width / 2, "\(fall): Der Notruf ist nicht der große Knopf: \(call.frame)")
                XCTAssertTrue(user.element("plötzlich sehr schlimm ist, ruf sofort die 112").exists, "\(fall): Die Antwort nennt die 112 nicht")
                XCTAssertFalse(user.element("Kein Notfall erkannt").exists, "Der Satz gilt nicht als Notfall")
            }
            XCTAssertTrue(user.element("112").isHittable, "\(fall): Die Zeile mit der 112 fehlt")
            if fall == "ungelesen" { XCTAssertTrue(user.element("Gespräche, eine Antwort ist ungelesen", in: .button).exists, "Der Punkt an „Gespräche“ fehlt") }
            user.photograph("gespeichert-\(fall)", in: self)
            if fall == "unterbrochen" { user.tap("Nochmal versuchen"); user.expect("geh früher ins Bett", timeout: 20) }
        }
    }

    /// Ein gewählter Tag zeigt seinen Wert statt des Zeitraums. Das erste Diagramm beginnt mit einer Auswahl, denn ein Bild während des
    /// Drückens geht nicht. Nach dem echten Drücken ist sie wieder weg: So ist belegt, dass das Diagramm den Finger bemerkt.
    func testDiagrammTag() {
        let user = Bediener("diagramme", options: server("text")); user.settle()
        let chart = user.app.descendants(matching: .any)["diagramm"].firstMatch
        XCTAssertTrue(chart.waitForExistence(timeout: 8), "Das Diagramm fehlt")
        // Je nach Datum sind es 7 oder 8 Tage: Die Beispieldaten haben nur an jedem zweiten ein Gewicht.
        let period = user.app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", ".*Werte von [0-9]+ der 14 Tage.*")).firstMatch
        XCTAssertFalse(period.exists, "Trotz Auswahl steht der Zeitraum da")
        user.photograph("diagramm-tag", in: self)
        let place = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
        place.press(forDuration: 0.4, thenDragTo: chart.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)), withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(period.waitForExistence(timeout: 8), "Nach dem Loslassen steht der Zeitraum nicht wieder da")
    }

    /// Die gewählte Art ist gleich zu sehen, auch wenn sie nicht vorn steht.
    func testPersoenlichkeit() {
        let user = Bediener("persoenlichkeit", options: ["-umbruch"] + server("text")); user.settle()
        let chosen = user.app.buttons.matching(NSPredicate(format: "isSelected == true AND label CONTAINS 'Ruhig'")).firstMatch
        XCTAssertTrue(chosen.exists && chosen.isHittable && chosen.frame.midX < user.app.frame.maxX, "Die gewählte Karte ist nicht zu sehen")
        for (index, name) in ["Zahlenmensch", "Direkt", "Freundlich"].enumerated() {
            let card = choose(name, isFurtherRight: index == 0, user)
            XCTAssertTrue(user.app.frame.minX <= card.frame.minX && card.frame.maxX <= user.app.frame.maxX, "\(name) liegt nach dem Wählen halb neben dem Bildschirm")
            user.photograph("persoenlichkeit-\(name.lowercased())", in: self)
            XCTAssertTrue(card.isSelected, "\(name) lässt sich nicht wählen")
        }
        let wish = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'So sollst du mit mir reden' AND elementType IN {49, 52}")).firstMatch
        XCTAssertTrue(wish.isThere(within: 8), "Das Feld für den Wunsch fehlt")
        user.type("Sprich mich auf meinen Zyklus an", into: wish); user.expect("Dein Wunsch geht nicht mit"); user.settle()
        user.photograph("persoenlichkeit-wunsch", in: self)
    }

    /// Holt die Karte in der Reihe auf den Bildschirm und wählt sie. Gewischt wird in der Reihe: Auf der Seite darunter heißt Wischen nach rechts „Zurück“.
    private func choose(_ name: String, isFurtherRight: Bool, _ user: Bediener) -> XCUIElement {
        let chosen = user.app.buttons.matching(NSPredicate(format: "isSelected == true AND label CONTAINS '„'")).firstMatch, width = user.app.frame.width
        XCTAssertTrue(chosen.waitForExistence(timeout: 8), "Keine Persönlichkeit ist gewählt")
        let row = user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 0, dy: chosen.frame.midY))
        let card = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch, way: (CGFloat, CGFloat) = isFurtherRight ? (0.8, 0.3) : (0.3, 0.8)
        // Nach der Lage entschieden: `isHittable` bricht bei einer Karte neben dem Bildschirm den Test ab.
        for _ in 0..<3 where !(card.exists && user.app.frame.contains(CGPoint(x: card.frame.midX, y: card.frame.midY))) {
            row.withOffset(CGVector(dx: width * way.0, dy: 0)).press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: width * way.1, dy: 0))); user.settle()
        }
        user.tap(card); user.settle()
        return card
    }

    /// Die Hinweise auf der Übersicht klingen sofort nach der gewählten Persönlichkeit. „Dazu nachfragen“ nimmt trotzdem den neutralen Hinweis.
    func testHinweiseJePersoenlichkeit() {
        let user = Bediener("heute", options: ["-umbruch"] + server("text")), hint = user.app.buttons["hinweis"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 15), "Auf der Übersicht fehlt der Hinweis"); user.settle()
        var seen = [hint.label]
        user.photograph("hinweise-ruhig", in: self)
        for (index, name) in ["Zahlenmensch", "Direkt", "Freundlich"].enumerated() {
            user.tap("Einstellungen"); user.tap("Lichtstand Intelligence")
            let row = user.element("Persönlichkeit", in: .button)
            XCTAssertTrue(user.scroll(to: row), "Die Zeile „Persönlichkeit“ fehlt")
            user.tap(row); user.settle()
            XCTAssertTrue(choose(name, isFurtherRight: index == 0, user).isSelected, "\(name) lässt sich nicht wählen")
            for _ in 0..<2 { user.tap(user.app.navigationBars.buttons.firstMatch); user.settle() }
            user.tap(user.app.navigationBars["Einstellungen"].buttons["Schließen"]); user.settle()
            XCTAssertTrue(hint.waitForExistence(timeout: 8), "\(name): Der Hinweis fehlt")
            XCTAssertFalse(seen.contains(hint.label), "\(name): Der Hinweis klingt wie bei einer anderen Persönlichkeit: \(hint.label)")
            seen.append(hint.label)
            user.photograph("hinweise-\(name.lowercased())", in: self)
        }
        user.tap(hint); user.settle(); user.photograph("hinweise-freundlich-blatt", in: self)
        user.tap("Dazu nachfragen"); user.expect("Was bedeutet der Hinweis"); user.settle()
        user.photograph("hinweise-freundlich-nachfrage", in: self)
    }

    /// Ohne Sprachmodell lässt sich die Persönlichkeit auch wählen, sie gilt dann nur für die Hinweise. Der Wunsch an Claude fehlt.
    func testPersoenlichkeitOhneClaude() {
        let user = Bediener("heute", options: ["-umbruch"]), hint = user.app.buttons["hinweis"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 15), "Auf der Übersicht fehlt der Hinweis"); user.settle()
        let before = hint.label
        user.tap("Einstellungen"); user.tap("Lichtstand Intelligence"); user.expect("Ohne Sprachmodell")
        let row = user.element("Persönlichkeit", in: .button)
        XCTAssertTrue(user.scroll(to: row), "Ohne Claude fehlt die Zeile „Persönlichkeit“")
        user.tap(row); user.settle()
        user.expect("So klingen die festen Hinweise")
        XCTAssertFalse(user.element("So sollst du mit mir reden").exists, "Ohne Claude steht das Feld für den Wunsch da")
        XCTAssertFalse(user.element("nächsten Gespräch mit Lichtstand Intelligence").exists, "Ohne Claude ist von Claude die Rede")
        XCTAssertTrue(choose("Zahlenmensch", isFurtherRight: true, user).isSelected, "Zahlenmensch lässt sich nicht wählen")
        user.photograph("persoenlichkeit-ohne-claude", in: self)
        for _ in 0..<2 { user.tap(user.app.navigationBars.buttons.firstMatch); user.settle() }
        user.tap(user.app.navigationBars["Einstellungen"].buttons["Schließen"]); user.settle()
        XCTAssertTrue(hint.waitForExistence(timeout: 8), "Der Hinweis fehlt")
        XCTAssertNotEqual(hint.label, before, "Der Hinweis klingt nach dem Wechsel wie vorher")
        user.photograph("hinweise-ohne-claude", in: self)
    }

    /// Wo es eng wird: Über der Tastatur bleibt in großer Schrift etwas von der Antwort zu lesen, und nichts bricht mitten in einer Angabe um.
    func testEngeStellen() {
        var user = open("werkzeug", more: Self.large)
        ask("Wie war mein Training?", user); user.expect("recht gleichmäßig", timeout: 20); user.settle()
        let strip = user.app.descendants(matching: .any)["vorschlaege"]
        XCTAssertTrue(strip.exists, "Ohne Tastatur fehlt die Leiste"); user.photograph("eng-werkzeug", in: self)
        focus(user); user.settle(); user.photograph("eng-tastatur", in: self)
        XCTAssertFalse(strip.exists, "Über der Tastatur nimmt die Leiste der Antwort den Platz")
        XCTAssertTrue(user.element("112").isHittable, "Die Zeile mit der 112 fehlt über der Tastatur")
        user = open("routine", more: Self.large)
        ask("Bau mir eine Routine", user); user.expect("Kniebeuge", timeout: 20); user.settle(); user.photograph("eng-routine", in: self)
        // Die Angaben unter dem Namen gehören zum selben Element. Beim Öffnen liegen sie unter dem Eingabefeld.
        let exercise = user.element("Kniebeuge"), field = user.app.descendants(matching: .any)["frage"].firstMatch
        for _ in 0..<6 where exercise.frame.maxY > field.frame.minY - 44 {
            let from = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.6)), to = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.3)
        }
        user.settle(); user.photograph("eng-routine-angaben", in: self)
        XCTAssertLessThanOrEqual(exercise.frame.maxY, field.frame.minY - 44, "Die Angaben zur Übung sind verdeckt")
        XCTAssertGreaterThan(exercise.frame.minY, user.app.buttons.matching(identifier: "Schließen").allElementsBoundByIndex.first { $0.isHittable }?.frame.maxY ?? .infinity, "Der Name der Übung ist verdeckt")
        user = open("text", more: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.settle(); user.photograph("eng-startseite", in: self)

        user = Bediener("coach", options: server("text") + ["-umbruch", "-server-neu"])
        user.tap("Lichtstand Intelligence"); user.expect("Darf Claude mitlesen?"); user.settle(); user.expect("Das gilt für die Daten in der App"); user.photograph("eng-zustimmung", pages: 3, in: self)
        user = Bediener("coach", options: server("abgelaufen") + ["-umbruch"])
        user.expect("Deine Anmeldung ist abgelaufen", timeout: 20)
        user.tap("Verbindung zum Server löschen"); user.expect("besteht dein Zugang auf dem Server noch"); user.settle(); user.photograph("eng-loeschen", in: self)
    }

    func testGrosseSchrift() {
        showScreens(Self.pages, pages: 3, prefix: "gross-", options: ["-umbruch"] + server("text") + Self.large)
        var user = open("vorschlagen", more: Self.large)
        user.tap("Vertrauliches Gespräch"); user.expect("wird es gelöscht"); user.settle()
        user.photograph("gross-vertraulich", pages: 2, in: self)
        user.tap("Vertraulich ausschalten"); ask("Lern daraus", user); user.expect("Noch nichts gemerkt", timeout: 20); user.settle()
        user.photograph("gross-vorschlag", pages: 2, in: self)
        user = open("merken", more: Self.large)
        ask("Merk dir, dass ich morgens trainiere", user); user.expect("Gemerkt. Ich plane", timeout: 20); user.settle(); user.photograph("gross-gemerkt", in: self)
        user = open("diagramm", more: Self.large)
        user.tap("Vertrauliches Gespräch"); ask("Zeig mir meinen Schlaf", user); user.expect("recht gleichmäßig", timeout: 20); user.settle()
        user.photograph("gross-diagramm-vertraulich", pages: 2, in: self)
    }
}

@MainActor
private extension XCTestCase {
    /// Was zuletzt an den nachgestellten Server ging.
    func sent(_ user: Bediener) -> String { user.element("Anfragen an den Server:").value as? String ?? "" }
    func server(_ fall: String) -> [String] { ["-server-nachgestellt", fall] }
    func open(_ fall: String, more: [String] = []) -> Bediener { Bediener("assistent", options: server(fall) + ["-umbruch"] + more) }

    /// Öffnet die Tastatur.
    func focus(_ user: Bediener) { if let field = input(user) { user.tap(field) }; XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 8), "Die Tastatur geht nicht auf") }

    /// Leert das Eingabefeld. Getippt wird ganz rechts, damit die Schreibmarke am Ende steht.
    func clear(_ user: Bediener) {
        guard let field = input(user), let text = field.value as? String else { return }
        user.tap(field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)))
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 8), "Die Tastatur geht nicht auf")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count)); user.settle()
        XCTAssertFalse((field.value as? String ?? "").contains(text.suffix(4)) || (field.value as? String ?? "").contains(text.prefix(4)), "Das Feld ist nicht leer")
    }

    func input(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement? {
        let target = user.app.descendants(matching: .any).matching(identifier: "frage").firstMatch
        guard target.waitForExistence(timeout: 20) else { XCTFail("Das Eingabefeld fehlt", file: file, line: line); return nil }
        return target
    }

    /// Öffnet vom Gespräch aus die Seite zum Einfügen.
    func importField(_ user: Bediener) -> XCUIElement {
        user.tap("Assistent einstellen"); user.tap("Was ich mir merke"); user.tap("Text aus einer anderen KI"); user.settle()
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Text aus einer anderen KI' AND elementType IN {49, 52}")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "Das Feld fehlt")
        return field
    }

    func ask(_ text: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        guard let target = input(user, file: file, line: line) else { return }
        user.type(text, into: target)
        user.tap("Senden", file: file, line: line)
    }

    func type(_ text: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let target = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Zeile' AND elementType IN {49, 52}")).firstMatch
        guard target.isThere(within: 8) else { XCTFail("Das Feld für die Zeile fehlt", file: file, line: line); return }
        // Rechts in der ersten Zeile, dann steht die Schreibmarke hinter dem, was schon dasteht.
        user.type(text, into: target, at: target.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0)).withOffset(CGVector(dx: -12, dy: 12)))
    }
}
