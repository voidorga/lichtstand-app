import XCTest

/// Fotos während eines Trainings. Die Kamera gibt es im Simulator nicht, die Fotos zeichnet die App selbst (`-bild-probe`).
extension KraftTests {
    private static let own = ["-eigene", "-zugriffgefragt", "-meldung-steht", "-bild-probe", "berge,see"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// Aufnehmen, verwerfen, behalten, ansehen und löschen, während ein Satz läuft. Der läuft danach noch.
    func testTrainingsfotos() {
        let user = beginWithPhotos()
        user.tap("Aufwärmsatz 1 starten"); user.expect("Aufwärmsatz 1 läuft"); user.settle()
        user.photograph("foto-knopf", in: self)
        openCamera(user)
        for name in ["Schließen", "Blitz", "Zoom 1-fach", "Fotos öffnen", "Kamera wechseln"] { XCTAssertTrue(user.app.buttons[name].firstMatch.exists, "„\(name)“ fehlt an der Kamera") }
        user.photograph("foto-kamera", in: self); seeSmall(user, "an der Kamera")

        user.tap(shutter(user)) { user.element("Behalten", in: .button).waitForExistence(timeout: 15) }
        user.expect("Kommt zu „Ganzkörper A“."); user.settle(); user.photograph("foto-vorschau", in: self); seeSmall(user, "in der Vorschau")
        user.tap("Nochmal"); XCTAssertTrue(shutter(user).waitForExistence(timeout: 8), "„Nochmal“ führt nicht zurück zur Kamera"); user.settle()
        take(user)
        user.expect("Foto gesichert"); user.expect("Aufwärmsatz 1 läuft"); user.settle()
        user.photograph("foto-gesichert", in: self)
        XCTAssertEqual(user.app.buttons["Foto aufnehmen"].firstMatch.value as? String, "1 Foto", "Verworfenes zählt mit, oder das Behaltene fehlt")
        Bediener.release(.meldung)
        XCTAssertTrue(user.element("Foto gesichert").waitForNonExistence(timeout: 10), "Der Hinweis bleibt stehen")
        user.tap("Satz abhaken"); user.expect("Pause läuft")

        openCamera(user); user.expect("Pause "); user.settle(); user.photograph("foto-kamera-pause", in: self)
        take(user); openPhotos(user); user.expect("2 von 10")
        // Das erste entstand im laufenden Satz, das zweite in der Pause danach.
        // Über die Kennung, denn „Kniebeuge“ steht auch auf der Trainingsseite dahinter.
        XCTAssertEqual(titles(user), ["Kniebeuge", "Pause, Kniebeuge"], "Unter den Fotos steht nicht, wann sie entstanden")
        user.photograph("fotos-training", pages: 2, in: self); seeSmall(user, "auf der Fotoseite")

        openShown(user); user.photograph("foto-gross", in: self); seeSmall(user, "am großen Foto")
        removeShown(user)
        XCTAssertTrue(user.app.buttons["Foto löschen"].firstMatch.isThere(within: 8), "Nach dem Löschen fehlt das andere Foto"); user.settle()
        removeShown(user)
        user.expect("0 von 10"); user.settle(); user.photograph("fotos-leer", in: self)
    }

    /// Kein Platz, kein lesbares Foto, keine Kamera und zehn Fotos: Es steht da, was los ist, und nichts geht verloren.
    func testTrainingsfotosFehler() {
        var user = beginWithPhotos(["-foto-voll"])
        openCamera(user)
        user.tap(shutter(user)) { user.element("Behalten", in: .button).waitForExistence(timeout: 15) }
        user.tap("Behalten"); user.expect("noch Platz ist"); user.settle(); user.photograph("foto-kein-platz", in: self)
        XCTAssertTrue(user.element("Behalten", in: .button).exists, "Nach dem Fehler ist das Foto weg")

        user = beginWithPhotos(["-kamera-verboten"], samples: "kaputt,berge")
        user.tap(user.app.buttons["Foto aufnehmen"].firstMatch) { user.element("Kein Zugriff auf die Kamera").waitForExistence(timeout: 10) }
        user.expect("Einstellungen öffnen"); user.settle(); user.photograph("foto-gesperrt", in: self); seeSmall(user, "ohne Kamera")
        user.tap("Aus Fotos wählen"); user.expect("ließ sich nicht lesen"); user.settle(); user.photograph("foto-kaputt", in: self)
        user.tap("Aus Fotos wählen"); user.expect("Behalten", timeout: 15); user.tap("Behalten"); user.expect("Foto gesichert"); Bediener.release(.meldung)

        openPhotos(user)
        for number in 2...10 { user.tap("Auswählen"); user.expect("\(number) von 10", timeout: 15); user.settle() }
        XCTAssertFalse(user.app.buttons["Auswählen"].exists || user.app.buttons["Aufnehmen"].exists, "Es passt noch ein elftes Foto")
        user.photograph("fotos-voll", pages: 3, in: self)
        user.tap(closeButton("Fotos", user)) { user.element("10 von 10").waitForNonExistence(timeout: 8) }; user.settle()
        user.tap(user.app.buttons["Foto aufnehmen"].firstMatch) { user.element("10 von 10").waitForExistence(timeout: 8) }
        XCTAssertFalse(shutter(user).exists, "Mit zehn Fotos geht trotzdem die Kamera auf")
    }

    /// „Sichern“ legt ein Foto in die Fotos-App und fragt nur nach dem Hinzufügen. Verboten heißt: Es steht da, wo man es erlaubt.
    func testTrainingsfotoInFotosSichern() {
        var user = beginWithPhotos(["-fotos-verboten"])
        openCamera(user); take(user); openPhotos(user)
        openShown(user); user.tap(user.app.buttons["Sichern"].firstMatch)
        XCTAssertTrue(user.app.alerts["Kein Zugriff auf Fotos"].waitForExistence(timeout: 10)); user.settle(); user.photograph("foto-sichern-verboten", in: self)
        user.tap(user.app.alerts.buttons["Abbrechen"].firstMatch) { user.app.alerts.firstMatch.waitForNonExistence(timeout: 8) }

        user = beginWithPhotos()
        openCamera(user); take(user); Bediener.release(.meldung); openPhotos(user)
        user.tap("Auswählen"); user.expect("2 von 10", timeout: 15); user.settle()
        openShown(user); user.tap(user.app.buttons["Sichern"].firstMatch)
        // Beim ersten Mal fragt iOS. Dann antwortet der Test wie ein Mensch.
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard"), done = user.element("Bild gesichert")
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Hinzufügen erlauben', 'OK', 'Allow'}")).firstMatch, end = Date().addingTimeInterval(60)
        while Date() < end, !done.exists { if allow.exists { allow.tap() }; Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertTrue(done.exists, "Das Foto kommt nicht in die Fotos-App"); user.photograph("foto-in-fotos", in: self)

        // Eines löschen: Mit nur noch einem Foto verschwindet der Streifen, der Hinweis kommt nicht noch einmal.
        Bediener.release(.meldung); XCTAssertTrue(done.waitForNonExistence(timeout: 10), "„Bild gesichert“ bleibt stehen"); user.settle()
        removeShown(user)
        XCTAssertTrue(user.app.buttons["Foto löschen"].firstMatch.isThere(within: 8), "Nach dem Löschen fehlt das andere Foto"); user.settle()
        XCTAssertFalse(done.exists, "Nach dem Löschen steht wieder „Bild gesichert“ da")
        closeShown(user)
        XCTAssertFalse(done.exists, "Auf der Fotoseite steht „Bild gesichert“ noch einmal da")
    }

    /// „Wiederholungen eintragen“ auf dem Sperrbildschirm, während Kamera oder Fotos über der Seite liegen: Das Feld öffnet sich, sobald sie zu sind.
    func testWiederholungenNachDerKamera() {
        let user = beginWithPhotos(), keyboard = user.app.keyboards.firstMatch
        user.tap("Aufwärmsatz 1 starten"); user.expect("Aufwärmsatz 1 läuft"); user.settle()
        openCamera(user)
        Bediener.call("lichtstand.wiederholungen.getippt"); user.settle()
        XCTAssertTrue(shutter(user).exists && !keyboard.exists, "Der Tipp unterbricht die Kamera")
        user.tap(user.app.buttons["Schließen"].firstMatch) { shutter(user).waitForNonExistence(timeout: 8) }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "Nach der Kamera öffnet sich das Feld nicht"); user.settle(); user.photograph("foto-feld-danach", in: self)
        user.tap(user.app.buttons["Weiter"].firstMatch) { keyboard.waitForNonExistence(timeout: 8) }; user.settle()

        openPhotos(user); user.tap("Auswählen"); user.expect("1 von 10", timeout: 15); user.settle()
        openShown(user)
        Bediener.call("lichtstand.wiederholungen.getippt"); user.settle()
        closeShown(user)
        XCTAssertTrue(user.element("1 von 10").exists && !keyboard.exists, "Das Feld öffnet sich unter der Fotoseite")
        user.tap(closeButton("Fotos", user)) { user.element("1 von 10").waitForNonExistence(timeout: 8) }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "Nach den Fotos öffnet sich das Feld nicht")
    }

    /// Ein behaltenes Foto übersteht den Neustart mitten im Training und geht mit „Alle eigenen Daten löschen“.
    func testTrainingsfotoNeustartUndLoeschen() {
        var user = Bediener("training", options: ["-frisch"] + Self.own)
        user.startTraining(nil); user.expect("Womit fängst du an?"); user.settle()
        openCamera(user); take(user); user.expect("Foto gesichert")

        user = Bediener("training", options: Self.own)
        let bar = user.app.buttons["training-klein"].firstMatch
        XCTAssertTrue(bar.isThere(within: 40), "Das Training ist nach dem Neustart weg")
        user.tap(bar) { user.element("Training ändern").waitForExistence(timeout: 10) }; user.settle()
        openPhotos(user); user.expect("1 von 10"); user.expect("Foto von"); user.settle(); user.photograph("foto-nach-dem-neustart", in: self)

        var probe = Bediener("fotomappe", options: Self.own)
        XCTAssertTrue(probe.element("Bilder/Training 20").waitForExistence(timeout: 30), "Im Export fehlt das Foto: \(probe.element("Export:").label)")

        user = Bediener("training", options: Self.own)
        user.open(tab: "Übersicht"); user.tap("Einstellungen")
        user.tap("Alle eigenen Daten löschen"); user.expect("Trainings mit Fotos"); user.tap(user.app.alerts.buttons["Löschen"].firstMatch)
        XCTAssertTrue(user.app.alerts.firstMatch.waitForNonExistence(timeout: 8)); user.settle()
        probe = Bediener("fotomappe", options: Self.own)
        XCTAssertTrue(probe.app.staticTexts["Export: ohne Bilder"].waitForExistence(timeout: 30), "Nach dem Löschen liegt noch ein Bild da: \(probe.element("Export:").label)")
    }

    /// Die App endet mitten im Löschen eines Trainings. Der nächste Start bringt es zu Ende: Das Training bleibt weg, und seine Fotos gehen mit.
    /// Gelöscht wird von der Startseite aus: Dort steht es vorher genau einmal, sonst prüfte die 0 danach nichts.
    func testLoeschenNachAbbruch() {
        var user = Bediener("training", options: ["-frisch", "-loeschen-haelt"] + Self.own)
        user.startTraining(nil); user.expect("Womit fängst du an?"); user.settle()
        openCamera(user); take(user); user.expect("Foto gesichert"); Bediener.release(.meldung)
        user.tap("Übung hinzufügen")
        let search = user.exerciseSearch
        XCTAssertTrue(search.isThere(within: 15)); user.type("Unterarmstütz", into: search)
        user.tap(user.app.buttons["Unterarmstütz auswählen"].firstMatch); user.tap(user.app.buttons["1 Übung hinzufügen"].firstMatch) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"], removal = user.app.alerts["Training löschen?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }; user.settle()
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        guard let done = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Fertig"))) else { return XCTFail("„Fertig“ fehlt im Abschluss") }
        user.tap(done) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        XCTAssertEqual(user.entries("Freies Training"), 1, "Das Training steht vor dem Löschen nicht genau einmal da")
        let options = user.app.buttons["Optionen für das Training"].firstMatch
        guard let row = user.front(user.trainings("Freies Training")) else { return XCTFail("Das Training ist auf der Startseite nicht zu erreichen") }
        user.tap(row) { options.waitForExistence(timeout: 8) }; user.settle()
        user.tap(options) { user.app.buttons["Training löschen"].firstMatch.waitForExistence(timeout: 8) }; user.settle()
        user.tap(user.app.buttons["Training löschen"].firstMatch) { removal.waitForExistence(timeout: 8) }; user.settle()
        user.tap(removal.buttons["Training löschen"]) { options.waitForNonExistence(timeout: 10) }

        // Bis hierher ist nur die Liste leer. Der Neustart beendet die App, bevor sie die Fotos löscht.
        user = Bediener("training", options: Self.own)
        XCTAssertEqual(user.entries("Freies Training"), 0, "Das gelöschte Training ist nach dem Neustart wieder da")
        let probe = Bediener("fotomappe", options: Self.own)
        XCTAssertTrue(probe.app.staticTexts["Export: ohne Bilder"].waitForExistence(timeout: 30), "Vom gelöschten Training liegt noch ein Foto da: \(probe.element("Export:").label)")
    }

    /// Am beendeten Training steht der Streifen, und mit dem Training verschwinden seine Fotos.
    func testTrainingsfotosImDetail() {
        let user = beginWithPhotos()
        openCamera(user); take(user); Bediener.release(.meldung)
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }; user.settle()
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        let removal = user.app.alerts["Training löschen?"]
        user.tap(user.app.buttons["Training löschen"].firstMatch) { removal.waitForExistence(timeout: 8) }
        user.expect("Sätze, Werte und das Foto verschwinden."); user.settle(); user.photograph("foto-abschluss-loeschen", in: self)
        user.tap(removal.buttons["Abbrechen"]) { removal.waitForNonExistence(timeout: 8) }; user.settle()
        user.tap(user.app.buttons["Training ansehen"].firstMatch) { user.app.buttons["Optionen für das Training"].firstMatch.waitForExistence(timeout: 8) }
        user.settle(); user.expect("Foto von"); user.photograph("foto-streifen", in: self); seeSmall(user, "am Fotostreifen")
        user.tap("Foto hinzufügen"); user.expect("1 von 10"); user.tap("Auswählen"); user.expect("2 von 10", timeout: 15); user.settle()
        user.tap(closeButton("Fotos", user)) { user.element("2 von 10").waitForNonExistence(timeout: 8) }; user.settle()
        user.photograph("foto-streifen-zwei", in: self)

        user.tap(user.app.buttons["Optionen für das Training"].firstMatch) { user.app.buttons["Training löschen"].firstMatch.waitForExistence(timeout: 8) }; user.settle()
        XCTAssertTrue(user.app.buttons["Fotos hinzufügen"].firstMatch.exists, "Im Menü des Trainings fehlt „Fotos hinzufügen“"); user.photograph("foto-training-menue", in: self)
        user.tap(user.app.buttons["Training löschen"].firstMatch) { removal.waitForExistence(timeout: 8) }
        user.expect("Sätze, Werte und die zwei Fotos verschwinden."); user.settle(); user.photograph("foto-training-loeschen", in: self)
        user.tap(removal.buttons["Training löschen"]) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
    }

    /// „Trainings mit Fotos ansehen“ zeigt den Verlauf nur mit diesen, und von dort geht das Training auf.
    func testTrainingsfotosVerlauf() {
        let user = beginWithPhotos()
        openCamera(user); take(user); Bediener.release(.meldung)
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }; user.settle()
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        guard let done = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Fertig"))) else { return XCTFail("„Fertig“ fehlt im Abschluss") }
        user.tap(done) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }; user.settle()

        // Im nächsten Training führen die Einstellungen zu den Fotos des letzten.
        user.startTraining("Ganzkörper A"); user.expect("Training ändern"); user.settle()
        openPhotoSettings(user); user.expect("1 Foto aus 1 Training"); user.settle(); user.photograph("trainingsfotos-verlauf-zeile", in: self)
        let title = user.app.staticTexts["Trainings mit Fotos"].firstMatch
        user.tap(user.element("Trainings mit Fotos ansehen", in: .button)) { title.waitForExistence(timeout: 10) }; user.settle(); user.photograph("trainingsfotos-verlauf", in: self)
        let rows = user.trainings("Ganzkörper A").matching(NSPredicate(format: "label BEGINSWITH 'Heute'"))
        XCTAssertFalse(user.app.buttons["Training nachtragen"].exists && user.isReachable(user.app.buttons["Training nachtragen"].firstMatch), "Im Blatt steht „Training nachtragen“")
        guard let row = user.front(rows) else { return XCTFail("Das Training mit dem Foto fehlt") }
        user.tap(row) { user.app.buttons["Optionen für das Training"].firstMatch.waitForExistence(timeout: 8) }
        user.settle(); user.expect("Foto von"); user.photograph("trainingsfotos-verlauf-training", in: self)
    }

    /// Sicherung aus, an, und alle auf einmal löschen.
    func testTrainingsfotosEinstellungen() {
        let user = beginWithPhotos()
        openCamera(user); take(user); Bediener.release(.meldung)
        openPhotoSettings(user)
        let backup = user.element("In der iPhone-Sicherung", in: .switch)
        XCTAssertEqual(backup.value as? String, "0", "Trainingsfotos sind von Anfang an in der Sicherung")
        user.expect("1 Foto aus 1 Training"); user.settle(); user.photograph("trainingsfotos-einstellungen", in: self); seeSmall(user, "bei den Trainingsfotos")
        user.toggle("In der iPhone-Sicherung", turnsOn: true); user.expect("Kommt mit auf ein neues iPhone."); user.settle(); user.photograph("trainingsfotos-sicherung-an", in: self)
        user.tap("Alle Trainingsfotos löschen")
        let question = user.app.alerts["Alle Fotos löschen?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle(); user.photograph("trainingsfotos-loeschen", in: self)
        user.tap(question.buttons["1 Foto löschen"]) { question.waitForNonExistence(timeout: 8) }
        user.expect("Noch keine Fotos"); user.settle(); user.photograph("trainingsfotos-geloescht", in: self)
        XCTAssertEqual(backup.value as? String, "1", "Mit den Fotos ging auch die Wahl zur Sicherung")
    }

    /// Ein ausgewähltes Foto lädt noch aus iCloud, die Person schließt die Seite und löscht alle Trainingsfotos: Es kommt danach nicht doch noch dazu.
    func testAuswahlNachDemLoeschen() {
        let user = beginWithPhotos(["-auswahl-haelt"]), hint = user.app.alerts["Hinweis"]
        openCamera(user); take(user); Bediener.release(.meldung)
        openPhotos(user); user.tap("Auswählen"); user.expect("Wird gelesen"); user.settle()
        user.tap(closeButton("Fotos", user)) { user.element("1 von 10").waitForNonExistence(timeout: 8) }; user.settle()
        openPhotoSettings(user); user.expect("1 Foto aus 1 Training")
        user.tap("Alle Trainingsfotos löschen")
        let question = user.app.alerts["Alle Fotos löschen?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["1 Foto löschen"]) { question.waitForNonExistence(timeout: 8) }
        user.expect("Noch keine Fotos"); user.settle()

        Bediener.release(.bild)
        XCTAssertTrue(hint.waitForExistence(timeout: 15), "Nichts sagt, dass das ausgewählte Foto fehlt")
        user.expect("weil du inzwischen alle Trainingsfotos gelöscht hast"); user.settle(); user.photograph("fotos-auswahl-geloescht", in: self)
        user.tap(hint.buttons["Verstanden"]) { hint.waitForNonExistence(timeout: 8) }; user.settle()
        user.expect("Noch keine Fotos")
        XCTAssertFalse(user.element("aus 1 Training").exists, "Nach dem Löschen liegt wieder ein Foto da")
    }

    /// In größter Schrift ist auf jeder Seite alles zu erreichen und groß genug.
    func testTrainingsfotosGross() {
        let user = beginWithPhotos(Self.largest)
        user.photograph("riesig-foto-knopf", in: self)
        openCamera(user); user.photograph("riesig-foto-kamera", in: self); seeSmall(user, "an der Kamera in größter Schrift")
        user.tap(shutter(user)) { user.element("Behalten", in: .button).waitForExistence(timeout: 15) }; user.settle()
        user.photograph("riesig-foto-vorschau", in: self); seeSmall(user, "in der Vorschau in größter Schrift")
        user.tap("Behalten"); user.expect("Foto gesichert"); user.settle(); user.photograph("riesig-foto-gesichert", in: self); Bediener.release(.meldung)
        openPhotos(user); user.photograph("riesig-fotos-training", pages: 4, in: self)
        user.tap(closeButton("Fotos", user)) { user.element("1 von 10").waitForNonExistence(timeout: 8) }; user.settle()
        openPhotoSettings(user); user.photograph("riesig-trainingsfotos-einstellungen", pages: 3, in: self); seeSmall(user, "bei den Trainingsfotos in größter Schrift")

        let blocked = beginWithPhotos(["-kamera-verboten"] + Self.largest)
        blocked.tap(blocked.app.buttons["Foto aufnehmen"].firstMatch) { blocked.element("Kein Zugriff auf die Kamera").waitForExistence(timeout: 10) }
        blocked.settle(); blocked.photograph("riesig-foto-gesperrt", in: self); seeSmall(blocked, "ohne Kamera in größter Schrift")
    }

    // MARK: Hilfen

    private func beginWithPhotos(_ options: [String] = [], samples: String = "berge,see") -> Bediener {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch", "-bild-probe", samples] + options)
        user.startTraining("Ganzkörper A"); user.expect("Training ändern"); user.settle()
        return user
    }
    /// Was unter den Fotos auf der Fotoseite steht, der Reihe nach.
    private func titles(_ user: Bediener) -> [String] {
        let found = user.app.staticTexts.matching(identifier: "foto-titel")
        XCTAssertTrue(found.firstMatch.waitForExistence(timeout: 8), "Unter den Fotos steht nichts")
        return found.allElementsBoundByIndex.map(\.label)
    }
    private func shutter(_ user: Bediener) -> XCUIElement { user.app.buttons["ausloeser"].firstMatch }
    private func closeButton(_ page: String, _ user: Bediener) -> XCUIElement { user.app.navigationBars[page].buttons["Schließen"].firstMatch }
    private func openCamera(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.buttons["Foto aufnehmen"].firstMatch, file: file, line: line) { shutter(user).waitForExistence(timeout: 10) }
        user.settle()
    }
    /// Aufnehmen und behalten. Danach ist die Kamera zu.
    private func take(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(shutter(user), file: file, line: line) { user.element("Behalten", in: .button).waitForExistence(timeout: 15) }
        user.settle()
        user.tap(user.element("Behalten", in: .button), file: file, line: line) { user.element("Behalten", in: .button).waitForNonExistence(timeout: 15) }
        user.settle()
    }
    private func openPhotos(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Training ändern", file: file, line: line); user.tap("Fotos ansehen", file: file, line: line)
        user.expect(" von 10", file: file, line: line); user.settle()
    }
    private func openPhotoSettings(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Training ändern", file: file, line: line); user.tap("Einstellungen", file: file, line: line); user.expect("Standard-Pause", file: file, line: line)
        user.tap("Trainingsfotos", file: file, line: line)
        XCTAssertTrue(user.sheetTitle("Trainingsfotos").waitForExistence(timeout: 8), file: file, line: line); user.settle()
    }
    /// Das erste Foto der Fotoseite ganz groß.
    private func openShown(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.element("Foto von", in: .button), file: file, line: line) { user.app.buttons["Sichern"].firstMatch.waitForExistence(timeout: 10) }
        user.settle()
    }
    /// Zurück auf die Fotoseite.
    private func closeShown(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        guard let close = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("„Schließen“ fehlt am großen Foto", file: file, line: line) }
        user.tap(close, file: file, line: line) { user.app.buttons["Sichern"].firstMatch.waitForNonExistence(timeout: 8) }
        user.expect(" von 10", file: file, line: line); user.settle()
    }
    private func removeShown(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let question = user.app.alerts["Foto löschen?"]
        user.tap(user.app.buttons["Foto löschen"].firstMatch, file: file, line: line) { question.waitForExistence(timeout: 8) }
        user.settle()
        user.tap(question.buttons["Foto löschen"], file: file, line: line) { question.waitForNonExistence(timeout: 8) }
        user.settle()
    }
    private func seeSmall(_ user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }
}
