import XCTest

/// Konto mit Apple gegen den nachgestellten Server: Startseite, Profil, Einladungscode, Abmelden und Löschen. An der Stelle von Apples Blatt steht „Apple (Test)“.
@MainActor
final class KontoTests: XCTestCase {
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private let button = "Mit Apple fortfahren", skip = "Ohne Konto starten"

    override func setUp() { continueAfterFailure = true }

    private func start(_ fall: String, more: [String] = []) -> Bediener {
        let user = Bediener(options: ["-ohne-dialog", "-umbruch", "-server-nachgestellt", "text", "-apple", fall] + more)
        user.expect("klar gelesen", timeout: 20)
        return user
    }
    private func profile(_ fall: String, server: String = "text", more: [String] = []) -> Bediener {
        let user = Bediener("einstellungen", options: ["-umbruch", "-server-nachgestellt", server, "-apple", fall] + more)
        user.tap("Profil, "); user.expectBelow("Konto"); user.settle()
        return user
    }
    /// Beantwortet, was für Apples Blatt steht.
    private func apple(_ answer: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let sheet = user.app.alerts["Apple (Test)"]
        guard sheet.isThere(within: 10) else { XCTFail("Apple fragt nicht", file: file, line: line); return }
        user.tap(sheet.buttons[answer], file: file, line: line) { sheet.waitForNonExistence(timeout: 10) }
    }
    private func signIn(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) { user.tap(button, file: file, line: line); apple("Fortfahren", user, file: file, line: line) }
    /// Tippt in einer Rückfrage und wartet, bis sie weg ist.
    private func answer(_ title: String, with choice: String, picture: String? = nil, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let alert = user.app.alerts[title]
        guard alert.isThere(within: 20) else { XCTFail("Die Rückfrage „\(title)“ fehlt", file: file, line: line); return }
        if let picture { user.settle(); user.photograph(picture, in: self) }
        user.tap(alert.buttons[choice], file: file, line: line) { alert.waitForNonExistence(timeout: 10) }
    }
    /// Fotografiert und prüft die Größe der Knöpfe.
    private func show(_ name: String, _ user: Bediener, pages: Int = 1, file: StaticString = #filePath, line: UInt = #line) {
        user.settle()
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "\(name): zu klein \(small)", file: file, line: line)
        user.photograph(name, pages: pages, in: self)
    }
    private func type(_ code: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let field = user.app.textFields["Einladungscode"]
        guard field.isThere(within: 10) else { XCTFail("Das Feld für den Code fehlt", file: file, line: line); return }
        if let old = field.value as? String, old.contains("-") {
            // Am rechten Rand, dann steht die Schreibmarke am Ende. In der Mitte getippt, bliebe die zweite Hälfte des alten Codes stehen.
            user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count), into: field, at: field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)), file: file, line: line)
        }
        user.type(code, into: field, file: file, line: line)
    }

    // MARK: Startseite

    /// Abbrechen lässt alles, wie es ist. Anmelden wartet sichtbar und bringt den Vornamen mit.
    func testStart() {
        let user = start("neu", more: ["-apple-haelt"])
        user.expect(skip); show("konto-start", user)
        user.tap(button); apple("Abbrechen", user); user.settle()
        XCTAssertFalse(user.element("nicht geklappt").exists, "Abbrechen gilt als Fehler")
        XCTAssertTrue(user.element(skip, in: .button).isEnabled, "Nach dem Abbrechen geht es nicht weiter")
        signIn(user); user.expect("Wird angemeldet"); show("konto-start-laedt", user)
        XCTAssertFalse(user.element(skip, in: .button).isEnabled, "„\(skip)“ geht mitten im Anmelden")
        Bediener.release(.antwort)
        user.expect("Schritt 2 von 12", timeout: 20)
        XCTAssertEqual(user.app.textFields["Name"].value as? String, "Kim", "Der Vorname von Apple fehlt")
        show("konto-start-name", user)
        // Zurück auf der ersten Seite ist die Anmeldung da und der Name bleibt.
        user.tap("Zurück"); user.expect("Du bist mit Apple angemeldet."); show("konto-start-angemeldet", user)
        XCTAssertFalse(user.element(button, in: .button).exists, "Angemeldet steht der Knopf von Apple noch da")
        user.tap("Weiter"); user.expect("Schritt 2 von 12")
    }

    /// Jeder Fehler steht über dem Knopf, und ohne Konto geht es immer weiter.
    func testStartFehler() {
        for (fall, sentence) in [("fehler", "Die Anmeldung hat nicht geklappt."), ("ohneNetz", "Du bist offline."), ("voll", "Heute entstehen keine neuen Konten mehr."), ("alterServer", "geht hier noch nicht.")] {
            let user = start(fall)
            signIn(user); user.expect(sentence, timeout: 20); show("konto-start-\(fall)", user)
            if ["fehler", "ohneNetz"].contains(fall) { signIn(user) } else { user.tap(skip) }
            user.expect("Schritt 2 von 12", timeout: 20)
        }
    }

    /// Nach einer Neuinstallation ist die Anmeldung noch im Schlüsselbund.
    func testStartNachNeuinstallation() {
        var user = start("frei")
        user.expect("Du bist mit Apple angemeldet."); show("konto-start-neuinstallation", user)
        user.tap("Weiter"); user.expect("Schritt 2 von 12")
        // Nach „Nur hier löschen“ gilt dort niemand als angemeldet, und einen Code nimmt die App nicht an.
        user = start("wirdGeloescht")
        user.expect("Dein Konto wird noch gelöscht"); show("konto-start-wird-geloescht", user)
        XCTAssertFalse(user.element("Du bist mit Apple angemeldet.").exists, "Ein Konto, das gelöscht wird, gilt als angemeldet")
        user = profile("wirdGeloescht")
        user.expectBelow("Dein Konto wird noch gelöscht"); show("konto-wird-noch-geloescht", user)
        for text in ["Mit Apple angemeldet", "Code eingeben", "Freigeschaltet"] { XCTAssertFalse(user.element(text).exists, "„\(text)“ steht noch da") }
    }

    // MARK: Profil

    /// Anmelden, dann der Einladungscode: falsch, zu oft, ohne Netz, richtig.
    func testProfil() {
        let user = profile("neu")
        user.expectBelow("Melde dich an, um Lichtstand Intelligence zu benutzen."); show("konto-profil", user)
        user.tap(button); apple("Abbrechen", user); user.settle()
        XCTAssertFalse(user.element("nicht geklappt").exists, "Abbrechen gilt als Fehler")
        signIn(user); user.expect("Mit Apple angemeldet", timeout: 20); user.expect("Code eingeben"); show("konto-angemeldet", user)
        user.tap("Code eingeben"); user.expect("Er gilt für dein Konto"); show("konto-code", user)
        for (code, sentence, name) in [("FBCDEFGH23", "Dieser Code gilt nicht", "falsch"), ("VBCDEFGH23", "zu viele falsche Codes", "zu-oft"), ("NBCDEFGH23", "Du bist offline", "ohne-netz")] {
            type(code, user); user.tap("Verbinden"); user.expect(sentence, timeout: 20); show("konto-code-\(name)", user)
        }
        type("ABCDEFGH23", user); user.tap("Verbinden")
        user.expect("Freigeschaltet", timeout: 20); show("konto-freigeschaltet", user)
        XCTAssertFalse(user.element("Code eingeben", in: .button).exists, "Der Code steht noch aus")
    }

    func testProfilFehler() {
        for (fall, sentence) in [("fehler", "Die Anmeldung hat nicht geklappt."), ("voll", "Heute entstehen keine neuen Konten mehr.")] {
            let user = profile(fall)
            signIn(user); user.expect(sentence, timeout: 20); show("konto-profil-\(fall)", user)
            XCTAssertFalse(user.element("ohne Konto").exists, "\(fall): Im Profil gibt es kein „ohne Konto“")
        }
    }

    /// Ein Zugang nur mit Code lässt sich verknüpfen. Gehört das Apple-Konto schon jemandem, entscheidet die Person.
    func testVerknuepfen() {
        var user = profile("nurCode")
        user.expectBelow("Dein Zugang gilt bisher nur auf diesem iPhone."); show("konto-nur-code", user)
        XCTAssertFalse(user.element("Abmelden", in: .button).exists, "Ohne Apple ist der Zugang nach dem Abmelden verloren")
        signIn(user); user.expect("Mit Apple angemeldet", timeout: 20); user.expect("Freigeschaltet"); show("konto-verknuepft", user)

        user = profile("vergeben")
        signIn(user); answer("Dieses Apple-Konto wird schon benutzt", with: "Abbrechen", picture: "konto-vergeben", user)
        user.expect("Dein Zugang gilt bisher nur auf diesem iPhone.")
        signIn(user); answer("Dieses Apple-Konto wird schon benutzt", with: "Dort anmelden", user)
        user.expect("Mit Apple angemeldet", timeout: 20)
    }

    /// Danach steht wieder der Knopf da, und Anmelden bringt die Freischaltung zurück.
    func testAbmelden() {
        let user = profile("frei")
        user.expectBelow("Konto löschen")
        user.tap("Abmelden"); answer("Abmelden?", with: "Abbrechen", picture: "konto-abmelden", user)
        user.expect("Mit Apple angemeldet")
        user.tap("Abmelden"); answer("Abmelden?", with: "Abmelden", user)
        user.expect("Melde dich an, um Lichtstand Intelligence zu benutzen.", timeout: 20); show("konto-abgemeldet", user)
        signIn(user); user.expect("Mit Apple angemeldet", timeout: 20); user.expect("Freigeschaltet")
    }

    /// Mit verbundener KI fragt die App, was aus der Kopie wird. Ohne Bestätigung vom Server bleibt die Anmeldung.
    func testAbmeldenMitEigenerKI() {
        var user = profile("frei", server: "kiVerbunden")
        user.expectBelow("Konto löschen")
        user.tap("Abmelden"); user.expect("über Lichtstand MCP verbunden", timeout: 20)
        answer("Abmelden?", with: "Erst trennen und löschen", picture: "konto-abmelden-eigene-ki", user)
        user.expect("Melde dich an, um Lichtstand Intelligence zu benutzen.", timeout: 30)

        user = profile("frei", server: "kiOffline")
        user.expectBelow("Konto löschen")
        user.tap("Abmelden"); answer("Abmelden?", with: "Erst trennen und löschen", user)
        answer("Nicht abgemeldet", with: "Verstanden", picture: "konto-nicht-abgemeldet", user)
        user.expect("Mit Apple angemeldet")

        // Zweites iPhone: Ungeprüft heißt nicht „keine eigene KI“.
        user = profile("zweites", server: "kiVerbunden")
        user.expectBelow("Konto löschen")
        user.tap("Abmelden")
        let unchecked = user.app.alerts["Trotzdem abmelden?"]
        XCTAssertTrue(unchecked.isThere(within: 20), "Die Rückfrage „Trotzdem abmelden?“ fehlt"); user.expect("über Lichtstand MCP verbunden"); show("konto-abmelden-ungeprueft", user)
        // Hier kommt dieselbe Rückfrage sofort noch einmal. Sie darf nicht verschluckt werden.
        user.tap(unchecked.buttons["Nochmal prüfen"]) { user.element("konnte wieder nicht prüfen").waitForExistence(timeout: 20) }
        answer("Trotzdem abmelden?", with: "Abbrechen", picture: "konto-abmelden-wieder-ungeprueft", user)
        Bediener.release(.netz)
        user.tap("Abmelden"); answer("Abmelden?", with: "Nur abmelden", user)
        user.expect("Melde dich an, um Lichtstand Intelligence zu benutzen.", timeout: 20)
    }

    /// Wer bei Apple abbricht, behält das Konto und kann es ohne Apple löschen. Widerruft Apple nicht oder fehlt die Antwort, sagt die App es.
    func testLoeschen() {
        var user = profile("frei", more: ["-apple-haelt"])
        user.expectBelow("Konto löschen"); show("konto-ende", user)
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Abbrechen", picture: "konto-loeschen", user)
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Abbrechen", user)
        answer("Apple hat nicht bestätigt", with: "Abbrechen", picture: "konto-loeschen-ohne-apple", user)
        user.expect("Mit Apple angemeldet")
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Fortfahren", user)
        user.expect("Konto wird gelöscht"); show("konto-wird-geloescht", user)
        Bediener.release(.antwort)
        answer("Konto gelöscht", with: "OK", picture: "konto-geloescht", user)
        user.expect("Melde dich an, um Lichtstand Intelligence zu benutzen.")

        user = profile("bleibt")
        user.expectBelow("Konto löschen")
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Fortfahren", user)
        user.expect("Bei Apple steht Lichtstand noch in deiner Liste", timeout: 20)
        answer("Konto gelöscht", with: "OK", picture: "konto-geloescht-apple-bleibt", user)

        user = profile("frei")
        user.expectBelow("Konto löschen")
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Abbrechen", user)
        answer("Apple hat nicht bestätigt", with: "Ohne Apple löschen", user)
        user.expect("Bei Apple steht Lichtstand noch in deiner Liste", timeout: 20); answer("Konto gelöscht", with: "OK", user)

        user = profile("loeschenVerloren")
        user.expectBelow("Konto löschen")
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Fortfahren", user)
        answer("Löschen nicht bestätigt", with: "Nochmal", picture: "konto-loeschen-offen", user); apple("Fortfahren", user)
        // Der erste Versuch hatte gewirkt, nur bestätigt hat es niemand.
        answer("Konto wohl gelöscht", with: "OK", picture: "konto-wohl-geloescht", user)

        // Nach „Ohne Apple löschen“ folgt sofort die nächste Rückfrage.
        user = profile("loeschenOhneNetz")
        user.expectBelow("Konto löschen")
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Löschen", user); apple("Abbrechen", user)
        answer("Apple hat nicht bestätigt", with: "Ohne Apple löschen", user)
        answer("Löschen nicht bestätigt", with: "Abbrechen", user)
        user.expect("Mit Apple angemeldet")
    }

    /// In den iPhone-Einstellungen getrennt: Die App meldet sich ab und sagt es. Fehlte ihr die Antwort auf ein Löschen, sagt sie „wahrscheinlich gelöscht“ und nie, die Person habe getrennt.
    func testEntzogen() {
        var user = Bediener("einstellungen", options: ["-umbruch", "-server-nachgestellt", "text", "-apple", "entzogen"])
        user.confirmNotice("Abgemeldet", picture: ("konto-entzogen", self))
        user.tap("Profil, "); user.expectBelow("Melde dich an, um Lichtstand Intelligence zu benutzen.")

        user = Bediener("einstellungen", options: ["-umbruch", "-server-nachgestellt", "text", "-apple", "geloescht"])
        user.expect("Der Server hat es aber nicht bestätigt", timeout: 20)
        answer("Konto wohl gelöscht", with: "OK", picture: "konto-geloescht-nachtraeglich", user)
        user.tap("Profil, "); user.expectBelow("Melde dich an, um Lichtstand Intelligence zu benutzen.")
    }

    // MARK: Lichtstand Intelligence

    /// Die Einrichtung führt über dasselbe Konto. Kennt der Server Apple noch nicht, geht es dort mit dem Code allein.
    func testEinrichtung() {
        var user = Bediener("coach", options: ["-umbruch", "-server-nachgestellt", "text", "-apple", "neu", "-server-neu"])
        user.tap("Lichtstand mit Claude"); user.tap("Zustimmen")
        user.expect(button); show("konto-einrichtung", user)
        signIn(user); user.expect("Er gilt für dein Konto", timeout: 20)
        type("ABCDEFGH23", user); user.tap("Verbinden"); user.expect("Alles bereit", timeout: 20)

        user = Bediener("coach", options: ["-umbruch", "-server-nachgestellt", "text", "-apple", "alterServer", "-server-neu"])
        user.tap("Lichtstand mit Claude"); user.tap("Zustimmen")
        signIn(user); user.expect("Er gilt für dieses iPhone", timeout: 20)
        type("ABCDEFGH23", user); user.tap("Verbinden"); user.expect("Alles bereit", timeout: 20)
    }

    // MARK: Schrift

    func testGroessteSchrift() {
        var user = start("voll", more: Self.largest)
        user.expect(skip); show("riesig-konto-start", user, pages: 2)
        XCTAssertTrue(user.isReachable(user.element(skip, in: .button)), "„\(skip)“ ist nicht zu sehen")
        signIn(user); user.expect("Heute entstehen keine neuen Konten mehr.", timeout: 20); show("riesig-konto-start-voll", user)
        XCTAssertTrue(user.isReachable(user.element(skip, in: .button)), "Nach dem Fehler ist „\(skip)“ nicht zu sehen")
        let skipped = user.element(skip, in: .button).frame
        XCTAssertGreaterThan(skipped.height, 90, "Unter dem Fehler bleibt für „\(skip)“ nur eine Zeile, es endet mit „…“")
        XCTAssertGreaterThanOrEqual(skipped.minY, user.element(button, in: .button).frame.maxY, "„\(skip)“ liegt unter dem Knopf von Apple")
        user = profile("neu", more: Self.largest)
        user.expectBelow(button); user.settle()
        signIn(user); user.expectBelow("Code eingeben"); show("riesig-konto-angemeldet", user)
        user.tap("Code eingeben"); user.expect("Er gilt für dein Konto"); show("riesig-konto-code", user, pages: 2)
        user = profile("frei", more: Self.largest)
        user.expectBelow("Konto löschen"); show("riesig-konto-ende", user)
        user.tap("Konto löschen"); answer("Konto löschen?", with: "Abbrechen", picture: "riesig-konto-loeschen", user)
    }
}
