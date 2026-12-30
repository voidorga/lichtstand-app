import XCTest

/// Wege durch die Seite Biologie, gemeinsam für `LaborTests` und `DokumenteTests`.
@MainActor
class BiologieTestfall: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func openMenu(_ title: String, _ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap(title)
    }

    /// Rollt hin, füllt aus und schließt die Tastatur, sonst läge das nächste Feld darunter.
    func fill(_ text: String, _ identifier: String, _ user: Bediener) {
        let field = user.app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 8) || user.scroll(to: field), "Feld \(identifier) fehlt")
        XCTAssertTrue(user.reach(field), "Feld \(identifier) ist verdeckt")
        type(text, into: identifier, user); user.tap("Fertig"); user.settle()
    }

    func answerHealth(_ user: Bediener, allows: Bool) {
        if allows { user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-fragt-koerper", self)) }
        user.tapFirst(allows ? ["Allow", "Erlauben"] : ["Don’t Allow", "Don't Allow", "Nicht erlauben"], timeout: Bediener.healthDialog)
        // Nach dem Ablehnen sagt iOS noch, dass es später in Health geht.
        if !allows { user.tapFirst(["OK"], timeout: Bediener.healthDialog) }
    }

    func openDocuments(_ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Dokumente")
        XCTAssertTrue(user.app.navigationBars["Dokumente"].waitForExistence(timeout: 8))
    }

    func openSettings(_ user: Bediener) {
        for _ in 0..<2 { user.tap(user.app.navigationBars.buttons.firstMatch) }
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap("Einstellungen")
    }

    /// Neu installiert, ohne Beispieldaten, auf der Seite Biologie.
    func start(options: [String] = []) -> Bediener {
        let user = Bediener(options: options)
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.open(tab: "Biologie")
        return user
    }

    /// Zweiter Start ohne `-frisch`: liest die gesicherten Dateien.
    func restart(options: [String] = []) -> Bediener {
        let app = XCUIApplication()
        app.terminate()
        let user = Bediener(launching: ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + options)
        user.settle()
        return user
    }

    func openSheet(_ user: Bediener) {
        user.tap("Befund eintragen")
        XCTAssertTrue(user.app.navigationBars["Befund"].waitForExistence(timeout: 8))
    }

    func search(_ text: String, _ user: Bediener) {
        let field = user.app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        user.tap(field); field.typeText(text)
    }

    func clearSearch(_ user: Bediener) {
        let field = user.app.searchFields.firstMatch
        user.tap(field)
        let clear = field.buttons.firstMatch
        if clear.waitForExistence(timeout: 3) { user.tap(clear) }
    }

    func enter(_ id: String, _ value: String, search text: String, _ user: Bediener) {
        search(text, user)
        type(value, into: "labor-\(id)", user)
    }

    func type(_ text: String, into identifier: String, _ user: Bediener) {
        let field = user.app.textFields[identifier]
        XCTAssertTrue(field.waitForExistence(timeout: 8) || user.scroll(to: field), "Feld \(identifier) fehlt")
        if !field.isHittable { XCTAssertTrue(user.reach(field), "Feld \(identifier) ist verdeckt") }
        user.tap(field); field.typeText(text)
    }
}
