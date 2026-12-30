import XCTest

/// Das eigene Profilbild. Die Fotos zeichnet die App selbst (`-bild-probe`).
extension AblaufTests {
    private static let own = ["-eigene", "-zugriffgefragt"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private func openProfile(_ options: [String]) -> Bediener {
        let user = Bediener("einstellungen", options: Self.own + options)
        user.tap("Profil"); XCTAssertTrue(user.app.navigationBars["Profil"].waitForExistence(timeout: 10), "Das Profil öffnet sich nicht")
        return user
    }

    /// Von der Einrichtung bis zum Profil, in der ganzen App.
    private func openProfileInApp(_ user: Bediener) {
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.tap("Einstellungen"); user.tap("Profil"); XCTAssertTrue(user.app.navigationBars["Profil"].waitForExistence(timeout: 10), "Das Profil öffnet sich nicht")
    }

    private func backToSettings(_ user: Bediener) {
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
    }

    private func crop(_ user: Bediener) -> XCUIElement { user.app.descendants(matching: .any)["ausschnitt"].firstMatch }
    /// Vergrößerung und Lage, wie VoiceOver sie vorliest.
    private func place(_ user: Bediener) -> String { (crop(user).value as? String ?? "").replacingOccurrences(of: "\u{a0}", with: " ") }
    private func isClosed(_ user: Bediener) -> Bool { user.sheetTitle("Profilbild").waitForNonExistence(timeout: 15) }

    /// Hinzufügen, mit den Fingern zuschneiden, ändern und entfernen, jeweils auch nach einem Neustart. Mit Beispieldaten ist es nicht zu sehen.
    func testProfilbild() {
        var user = openProfile(["-frisch", "-bild-probe", "berge,see"])
        user.expect("Bild hinzufügen"); user.settle(); user.photograph("profilbild-ohne", in: self)
        user.tap("Bild hinzufügen"); user.expect("Foto auswählen"); user.settle()
        XCTAssertFalse(user.element("Bild entfernen", in: .button).exists, "Ohne Bild gibt es nichts zu entfernen")
        user.photograph("profilbild-blatt-ohne", in: self)

        user.tap("Foto auswählen"); XCTAssertTrue(crop(user).waitForExistence(timeout: 20), "Der Ausschnitt fehlt"); user.settle()
        XCTAssertFalse(user.app.buttons["Vergrößern"].exists || user.app.buttons["Nach oben schieben"].exists, "Zugeschnitten wird nur mit den Fingern")
        XCTAssertEqual(place(user), "1,0-fach vergrößert, 50 % von links", "Ein queres Foto füllt den Kreis in der Höhe genau")
        user.photograph("profilbild-ausschnitt", in: self)
        // Zwei Finger vergrößern, danach ist auch oben und unten Spielraum.
        crop(user).pinch(withScale: 2, velocity: 2); user.settle()
        XCTAssertFalse(place(user).hasPrefix("1,0-fach"), "Zwei Finger vergrößern nicht: \(place(user))"); XCTAssertTrue(place(user).contains("von oben"), place(user))
        // Mit einem Finger ganz nach rechts: Danach ist links kein Foto mehr übrig.
        let start = crop(user).coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)), end = crop(user).coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        for _ in 0..<6 where !place(user).contains(" 0 % von links") { start.press(forDuration: 0.05, thenDragTo: end) }
        user.settle(); XCTAssertTrue(place(user).contains(" 0 % von links"), "Das Foto lässt sich nicht mit dem Finger schieben: \(place(user))"); XCTAssertTrue(crop(user).exists, "Beim Schieben ging das Blatt zu")
        user.photograph("profilbild-geschoben", in: self)
        user.tap("Sichern"); XCTAssertTrue(isClosed(user), "Das Blatt ist nach dem Sichern noch offen")
        user.expect("Bild ändern"); user.settle(); user.photograph("profilbild-profil", in: self)
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        user.settle(); user.photograph("profilbild-karte", in: self)

        user = Bediener("heute", options: Self.own); user.settle(); user.photograph("profilbild-knopf", in: self)
        user = openProfile(["-bild-probe", "see"]); user.expect("Bild ändern"); user.tap("Bild ändern"); user.expect("Bild entfernen"); user.settle(); user.photograph("profilbild-blatt-mit", in: self)
        user.tap("Foto auswählen"); XCTAssertTrue(crop(user).isThere(within: 20)); user.tap("Anderes Foto"); user.expect("Bild entfernen")
        user.tap("Foto auswählen"); XCTAssertTrue(crop(user).isThere(within: 20)); user.tap("Sichern"); XCTAssertTrue(isClosed(user), "Das Ändern ging nicht")
        user.settle(); user.photograph("profilbild-geaendert", in: self)

        let demo = Bediener("einstellungen"); demo.tap("Profil"); demo.expect("Im Demo-Modus gehört dieses Profil"); demo.settle(); demo.photograph("profilbild-demo", in: self)
        XCTAssertFalse(demo.element("Bild ändern").exists || demo.element("Bild hinzufügen").exists, "Mit Beispieldaten lässt sich das eigene Bild ändern")

        user = openProfile([]); user.tap("Bild ändern"); user.tap("Bild entfernen"); user.expect("Bild entfernen?"); user.settle(); user.photograph("profilbild-entfernen", in: self)
        user.tap(user.app.alerts.buttons["Abbrechen"].firstMatch); user.settle(); user.tap("Bild entfernen"); user.tap(user.app.alerts.buttons["Entfernen"].firstMatch)
        XCTAssertTrue(isClosed(user)); user.expect("Bild hinzufügen")
        user = openProfile([]); user.expect("Bild hinzufügen"); user.settle(); user.photograph("profilbild-entfernt", in: self)
    }

    /// Kein lesbares Foto, sehr breites und gedrehtes Foto, kein Platz, keine Kamera. Beim Scheitern bleibt das alte Bild.
    func testProfilbildFehler() {
        var user = openProfile(["-frisch", "-kamera-verboten", "-bild-probe", "kaputt,breit,gedreht"])
        user.tap("Bild hinzufügen"); user.tap("Foto aufnehmen"); user.expect("darf die Kamera nicht benutzen"); user.expect("Einstellungen öffnen"); user.settle(); user.photograph("profilbild-ohne-kamera", in: self)
        user.tap("Foto auswählen"); user.expect("ließ sich nicht lesen"); user.settle(); user.photograph("profilbild-kaputt", in: self)
        user.tap("Foto auswählen"); XCTAssertTrue(crop(user).waitForExistence(timeout: 20)); user.settle(); user.photograph("profilbild-breit", in: self)
        user.tap("Anderes Foto"); user.tap("Foto auswählen"); XCTAssertTrue(crop(user).waitForExistence(timeout: 20)); user.settle()
        XCTAssertTrue(place(user).contains("von oben"), "Das gedrehte Foto liegt quer: \(place(user))"); user.photograph("profilbild-gedreht", in: self)
        user.tap("Sichern"); XCTAssertTrue(isClosed(user))

        user = openProfile(["-foto-voll", "-bild-probe", "see"])
        user.tap("Bild ändern"); user.tap("Foto auswählen"); XCTAssertTrue(crop(user).isThere(within: 20)); user.tap("Sichern")
        user.expect("noch Platz ist"); XCTAssertTrue(crop(user).exists, "Nach dem Fehler ist der Ausschnitt weg"); user.settle(); user.photograph("profilbild-kein-platz", in: self)
        user = openProfile([]); user.expect("Bild ändern"); user.settle(); user.photograph("profilbild-altes-bleibt", in: self)
    }

    /// „Alle eigenen Daten löschen“ nimmt das Bild mit, auch von der Platte. In der ganzen App: Dort steht nach dem Löschen wieder „Los geht“.
    func testProfilbildLoeschen() {
        var user = Bediener(options: ["-bild-probe", "berge"])
        openProfileInApp(user)
        user.tap("Bild hinzufügen"); user.tap("Foto auswählen"); XCTAssertTrue(crop(user).isThere(within: 20)); user.tap("Sichern"); XCTAssertTrue(isClosed(user)); user.expect("Bild ändern")
        // Derselbe Ordner, den „Daten sichern“ gleich anbietet, hier geschrieben und aufgelistet.
        let probe = Bediener("fotomappe", options: Self.own), files = "Export: Bilder, Bilder/Profilbild.jpg, Dokumente, Dokumente/Befund.pdf, Lichtstand.json"
        XCTAssertTrue(probe.app.staticTexts[files].waitForExistence(timeout: 30), probe.element("Export:").label)

        user = Bediener(keepsData: true); user.tap("Einstellungen")
        user.tap("Daten sichern"); user.expect("Daten als JSON sichern"); user.settle(); user.photograph("profilbild-export", in: self)
        user.tap("Daten als JSON sichern"); user.tapFirst(["Sichern", "Speichern", "Save"], picture: (name: "profilbild-export-ordner", test: self)); user.expect("Deine Daten sind gesichert.", timeout: 20)
        user.tap(user.app.navigationBars["Daten sichern"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        user.tap("Alle eigenen Daten löschen"); user.expect("Profilbild,"); user.settle(); user.photograph("profilbild-alles-loeschen", in: self)
        user.tap(user.app.alerts.buttons["Löschen"].firstMatch); user.expect("Los geht", timeout: 20)
        user = Bediener(keepsData: true); openProfileInApp(user); user.expect("Bild hinzufügen")
    }

    /// Größte Schrift: Alles ist zu erreichen und groß genug.
    /// Danach Bild, Name und Ziel zusammen, im Profil und auf der Karte in den Einstellungen, in normaler und größter Schrift.
    func testProfilbildGross() {
        var user = openProfile(["-frisch", "-umbruch", "-bild-probe", "berge"] + Self.largest)
        user.tap("Bild hinzufügen"); user.expect("Foto auswählen"); user.settle(); user.photograph("riesig-profilbild-blatt", pages: 4, in: self)
        user = openProfile(["-umbruch", "-bild-probe", "berge"] + Self.largest)
        user.tap("Bild hinzufügen"); user.tap("Foto auswählen"); XCTAssertTrue(crop(user).waitForExistence(timeout: 20)); user.settle()
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        user.photograph("riesig-profilbild-ausschnitt", pages: 3, in: self)
        user.tap("Sichern"); XCTAssertTrue(isClosed(user)); user.settle(); user.photograph("riesig-profilbild-profil", in: self)

        user = openProfile(["-umbruch"]); openGoal("Worauf arbeitest du hin?", user); user.type("Einen Halbmarathon laufen", into: goalField(user)); save(user)
        typeName("Alex", user); backToSettings(user)
        user.expect("Profil, Alex, Einen Halbmarathon laufen"); user.settle(); user.photograph("bild-und-ziel-einstellungen", in: self)
        user.tap("Profil"); user.expect("Bild ändern"); user.settle()
        let places = [user.app.staticTexts["Alex"].firstMatch, user.element("Bild ändern", in: .button), user.element("Mein Ziel, ", in: .button), user.element("Über dich")].map(\.frame.minY)
        XCTAssertEqual(places, places.sorted(), "Auf dem Profil stehen Name, Bild, Ziel und Angaben nicht in dieser Reihenfolge")
        user.photograph("bild-und-ziel-profil", pages: 3, in: self)

        user = openProfile(["-umbruch"] + Self.largest); user.expect("Bild ändern"); user.settle(); user.photograph("riesig-bild-und-ziel-profil", pages: 4, in: self)
        backToSettings(user); user.settle(); user.photograph("riesig-bild-und-ziel-einstellungen", pages: 2, in: self)
    }

    /// Echte Fotos verkleinern und schneiden, Ort weg, Gerätesicherung umschalten.
    func testFotomappe() {
        let probe = Bediener("fotomappe")
        XCTAssertTrue(probe.app.staticTexts["Fotomappe: in Ordnung"].waitForExistence(timeout: 60), probe.element("Fotomappe:").label)
    }
}
