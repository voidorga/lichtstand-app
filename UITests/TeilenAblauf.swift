import XCTest

/// Ein Training als Bild teilen: jedes Overlay in beiden Formaten, das fertige Bild, ohne Foto und direkt nach dem Training.
extension KraftTests {
    private static let photos = ["-meldung-steht", "-umbruch", "-bild-probe", "berge,see"]

    /// Alle vier Overlays als Story und als Beitrag. Puls und Kalorien stehen erst da, wenn jemand sie einschaltet.
    func testTeilenVorschau() {
        let user = Bediener("trainingTeilen", options: Self.photos)
        user.expect("Das steht auf dem Bild", timeout: 20); seeReady(user)
        seeSmall(user, "auf der Teilen-Seite")
        for letter in ["A", "B", "C", "D"] {
            choose(letter, user); user.photograph("teilen-story-\(letter)", in: self)
            XCTAssertTrue(preview(letter, user).label.hasSuffix("Lichtstand"), "Overlay \(letter) ohne Namen der App: \(preview(letter, user).label)")
        }
        choose("A", user)
        XCTAssertFalse(preview("A", user).label.contains("Puls"), "Der Puls ist vorgewählt")
        user.tap("Puls: aus"); user.expect("Puls: an"); user.tap("Kalorien: aus"); user.expect("Kalorien: an"); user.settle()
        XCTAssertTrue(preview("A", user).label.contains("Puls") && preview("A", user).label.contains("kcal"), "Eingeschaltetes fehlt auf dem Bild: \(preview("A", user).label)")
        user.photograph("teilen-puls-an", in: self)
        user.tap("Titel: an"); user.expect("Titel: aus"); user.settle(); user.photograph("teilen-ohne-titel", in: self)
        user.tap("Titel: aus"); user.expect("Titel: an")

        user.tap(user.app.buttons["Format"].firstMatch) { user.app.buttons["Beitrag 4:5"].firstMatch.waitForExistence(timeout: 8) }; user.settle()
        user.photograph("teilen-format", in: self)
        user.tap(user.app.buttons["Beitrag 4:5"].firstMatch) { (user.app.buttons["Format"].firstMatch.value as? String) == "Beitrag 4:5" }; user.settle()
        for letter in ["A", "B", "C", "D"] { choose(letter, user); user.photograph("teilen-beitrag-\(letter)", in: self) }
    }

    /// Das fertige Bild jedes Overlays, wie es in der Fotos-App ankommt und am Training bleibt.
    func testTeilenFertig() {
        let user = Bediener("trainingMitFotos", options: Self.photos)
        user.expect("Foto von", timeout: 20); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
        for letter in ["A", "B", "C", "D"] {
            choose(letter, user)
            user.tap("Bild sichern"); allowLibrary(user)
            XCTAssertTrue(user.element("Bild gesichert").waitForExistence(timeout: 20), "Overlay \(letter) wird nicht gesichert")
            if letter == "A" { user.settle(); user.photograph("teilen-gesichert", in: self) }
            Bediener.release(.meldung); _ = user.element("Bild gesichert").waitForNonExistence(timeout: 10); user.settle()
        }
        closeShare(user)
        let shared = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Geteiltes Bild von'"))
        XCTAssertTrue(shared.firstMatch.waitForExistence(timeout: 8), "Das geteilte Bild fehlt am Training")
        user.photograph("teilen-streifen", in: self); seeSmall(user, "am Streifen mit geteiltem Bild")
        user.tap(shared.firstMatch) { user.app.buttons["Nochmal teilen"].firstMatch.waitForExistence(timeout: 10) }; user.settle()
        // Das neueste steht zuerst: D, C, B, A.
        for letter in ["D", "C", "B", "A"] {
            user.photograph("teilen-fertig-\(letter)", in: self)
            if letter != "A" { user.app.swipeLeft(); user.settle() }
        }
        seeSmall(user, "am geteilten Bild")
        user.tap(user.app.buttons["Bild löschen"].firstMatch) { user.app.alerts["Bild löschen?"].waitForExistence(timeout: 8) }; user.settle()
        user.tap(user.app.alerts.buttons["Bild löschen"].firstMatch) { user.app.alerts.firstMatch.waitForNonExistence(timeout: 8) }; user.settle()
        user.tap(user.app.buttons["Nochmal teilen"].firstMatch.exists ? user.app.buttons["Nochmal teilen"].firstMatch : user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }
    }

    /// Ohne Foto ist der Grund durchsichtig. „Kopieren“ legt auch dieses Bild ans Training.
    func testTeilenOhneFoto() {
        let user = Bediener("trainingMitFotos", options: Self.photos + ["-ohne-fotos"])
        user.expect("Foto hinzufügen", timeout: 20); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
        XCTAssertFalse(user.app.buttons["Ohne Foto"].exists, "Ohne Foto gibt es nichts wegzulassen")
        for letter in ["A", "B", "C", "D"] { choose(letter, user); user.photograph("teilen-ohne-foto-\(letter)", in: self) }
        user.tap("Kopieren"); user.expect("Kopiert"); user.settle(); user.photograph("teilen-kopiert", in: self); Bediener.release(.meldung)
        user.tap(user.app.buttons["Foto dazunehmen"].firstMatch) { user.app.buttons["ausloeser"].firstMatch.waitForExistence(timeout: 10) }; user.settle()
        user.tap(user.app.buttons["ausloeser"].firstMatch) { user.app.buttons["Ohne Foto"].firstMatch.waitForExistence(timeout: 20) }; seeReady(user)
        user.photograph("teilen-foto-dazu", in: self)
        user.tap("Ohne Foto"); user.expect("Kopieren")
        closeShare(user)
        XCTAssertTrue(user.element("Geteiltes Bild von").waitForExistence(timeout: 8), "Das kopierte Bild fehlt am Training")
    }

    /// „Teilen“ öffnet das Blatt von iOS. Wer es schließt, hat nichts geteilt, und am Training steht nichts.
    func testTeilenBlatt() {
        let user = Bediener("trainingMitFotos", options: Self.photos)
        user.expect("Foto von", timeout: 20); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
        let sheet = user.app.otherElements["ActivityListView"].firstMatch
        user.tap(user.app.descendants(matching: .any)["leiste-unten"].buttons["Teilen"].firstMatch) { sheet.waitForExistence(timeout: 20) }; user.settle()
        user.photograph("teilen-blatt", in: self)
        let close = user.app.buttons.matching(NSPredicate(format: "identifier == 'header.closeButton'")).firstMatch
        user.tap(close) { sheet.waitForNonExistence(timeout: 10) }; user.settle()
        closeShare(user)
        XCTAssertFalse(user.element("Geteiltes Bild von").exists, "Abgebrochen und trotzdem am Training")
    }

    /// Größte Schrift und ein langer Name mit zehn Übungen: Auf dem Bild ändert die Schrift nichts, darunter ist alles zu erreichen.
    func testTeilenGross() {
        let long = Bediener("trainingTeilen", options: Self.photos + ["-langer-name"])
        long.expect("Das steht auf dem Bild", timeout: 20); seeReady(long)
        for letter in ["A", "B", "C", "D"] { choose(letter, long); long.photograph("teilen-lang-\(letter)", in: self) }
        long.tap(long.app.buttons["Format"].firstMatch) { long.app.buttons["Beitrag 4:5"].firstMatch.waitForExistence(timeout: 8) }; long.settle()
        long.tap(long.app.buttons["Beitrag 4:5"].firstMatch) { long.app.buttons["Beitrag 4:5"].firstMatch.waitForNonExistence(timeout: 8) }; long.settle()
        for letter in ["C", "D"] { choose(letter, long); long.photograph("teilen-lang-beitrag-\(letter)", in: self) }

        let user = Bediener("trainingTeilen", options: Self.photos + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.expect("Das steht auf dem Bild", timeout: 20); seeReady(user)
        user.photograph("riesig-teilen", pages: 3, in: self); seeSmall(user, "auf der Teilen-Seite in größter Schrift")
    }

    /// Nach dem Training: Karte im Abschluss, Kamera mit dem Text darüber, danach gleich die Teilen-Seite.
    func testAbschlussfoto() {
        let user = Bediener("training", options: Self.photos)
        user.tap("Ganzkörper A starten"); user.expect("Training ändern"); user.settle()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }; user.settle()
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        user.photograph("abschluss-fotokarte", in: self); seeSmall(user, "an der Fotokarte")

        user.tap("Abschlussfoto"); XCTAssertTrue(user.app.buttons["ausloeser"].firstMatch.waitForExistence(timeout: 10)); user.settle()
        user.photograph("abschluss-kamera", in: self); seeSmall(user, "an der Kamera für das Abschlussfoto")
        user.tap(user.app.buttons["ausloeser"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 20) }; seeReady(user)
        user.photograph("abschluss-teilen", in: self)

        // Die Kamera führt auch zu den vorhandenen Fotos, ein Tipp nimmt eines davon.
        user.tap(user.app.buttons["Neues Foto"].firstMatch) { user.app.buttons["Fotos öffnen"].firstMatch.waitForExistence(timeout: 10) }; user.settle()
        user.tap("Fotos öffnen"); user.expect("1 von 10"); user.settle()
        user.tap(user.element("Foto von", in: .button)) { user.app.buttons["ausloeser"].firstMatch.waitForNonExistence(timeout: 10) }
        user.expect("Das steht auf dem Bild"); seeReady(user)
        closeShare(user)
        user.expect("Training ansehen"); user.expect("Foto von"); user.photograph("abschluss-fotokarte-danach", in: self)
    }

    // MARK: Hilfen

    private func preview(_ letter: String, _ user: Bediener) -> XCUIElement { user.app.descendants(matching: .any)["teilbild-\(letter)"].firstMatch }
    private func choose(_ letter: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let dot = user.app.buttons["Overlay \(letter)"].firstMatch
        if !dot.isSelected { user.tap(dot, file: file, line: line) { dot.isSelected } }
        XCTAssertTrue(preview(letter, user).waitForExistence(timeout: 8), "Overlay \(letter) ist nicht zu sehen", file: file, line: line); user.settle()
    }
    /// Das Foto ist gelesen, vorher sind die Knöpfe gesperrt.
    private func seeReady(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let save = user.app.buttons["Bild sichern"].firstMatch
        XCTAssertTrue(save.wait(for: \.isEnabled, toEqual: true, timeout: 20), "Die Knöpfe bleiben gesperrt", file: file, line: line); user.settle()
    }
    private func closeShare(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.navigationBars["Teilen"].buttons["Schließen"].firstMatch, file: file, line: line) { user.element("Das steht auf dem Bild").waitForNonExistence(timeout: 10) }; user.settle()
    }
    /// Beim ersten Mal fragt iOS. Dann antwortet der Test wie ein Mensch.
    private func allowLibrary(_ user: Bediener) {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard"), done = user.element("Bild gesichert"), end = Date().addingTimeInterval(60)
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Hinzufügen erlauben', 'OK', 'Allow'}")).firstMatch
        while Date() < end, !done.exists { if allow.exists { allow.tap() }; Thread.sleep(forTimeInterval: 0.5) }
    }
    private func seeSmall(_ user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }
}
