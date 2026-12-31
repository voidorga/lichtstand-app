import XCTest

/// Trainingspläne: jede Seite in jedem Zustand, dazu die Wege, die einen Plan ändern.
@MainActor
final class PlaeneTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let screens = ["plan", "zeitplan", "planRuhewochen", "planPausiert", "planGeschafft", "plaeneAlle", "plaeneLeer", "vorDemStart"]

    override func setUp() { continueAfterFailure = true }

    func testSeiten() { showScreens(Self.screens, pages: 3) }
    func testGrosseSchrift() { showScreens(Self.screens, pages: 6, prefix: "gross-", options: Self.large) }

    /// Alles hinter „Plan ändern“: jedes Blatt und jede Rückfrage, dann wirklich pausieren, fortsetzen und verschieben.
    func testPausierenUndVerschieben() {
        let user = open()
        menu(user, "Plan löschen"); user.expect("Plan löschen?"); picture(user, "plan-loeschen"); user.tap(user.app.alerts.buttons["Abbrechen"])
        menu(user, "Plan beenden"); user.expect("Lieber pausieren"); picture(user, "plan-beenden"); user.tap(user.app.alerts.buttons["Abbrechen"])
        menu(user, "Plan wechseln"); user.expect("Neuen Plan erstellen"); picture(user, "plan-wechseln"); user.tap("Schließen"); user.settle()
        menu(user, "Pausieren"); user.expect("Pausiert: Woche 3 wartet auf dich"); picture(user, "plan-angehalten")
        user.tap("Fortsetzen"); user.expect("Woche 3: ")
        // Eine Woche später heißt: Diese Woche ist frei, und die dritte bleibt die dritte.
        menu(user, "Startdatum ändern"); user.expect("Eine Woche später"); picture(user, "plan-startdatum")
        user.tap("Plan verschieben"); user.expect("Ruhewoche: Woche 3 ab"); picture(user, "plan-verschoben")
        user.tap("Trainingszeitplan"); user.expectBelow("Woche 8, ")
        XCTAssertFalse(user.element("Woche 9, ").exists, "Nach dem Verschieben heißen die Wochen anders")
    }

    /// Eine geplante Einheit: auslassen, doch machen, und von derselben Seite beginnt das Training.
    func testAuslassenUndStarten() {
        let user = open()
        user.tap("Trainingszeitplan"); user.settle()
        user.tap("Woche 8, "); user.settle()
        openUnit(user); user.expect("Trainingsroutine"); picture(user, "einheit-vor-dem-start")
        user.tap("Gerät")
        // iOS darf den Untertitel als Teil des Namens oder als Wert des Eintrags melden.
        let hint = user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Ohne Puls", "Ohne Puls")).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 8) || user.element("Ohne Puls").exists, "Der Untertitel im Gerätemenü fehlt")
        picture(user, "einheit-geraet", inMenu: true); user.tap("Nur iPhone"); user.settle()
        user.tap(user.app.navigationBars.buttons["Mehr"]); user.expect("Andere Routine nehmen"); picture(user, "einheit-menue", inMenu: true)
        user.tap(user.app.buttons["Auslassen"].firstMatch); user.expect("Ganzkörper A doch machen"); picture(user, "einheit-ausgelassen")
        user.tap("Ganzkörper A doch machen"); XCTAssertTrue(user.element("Ganzkörper A doch machen").waitForNonExistence(timeout: 8), "Die Einheit bleibt ausgelassen")
        openUnit(user); user.tap(user.app.buttons["Starten"].firstMatch)
        user.expect("Training ändern"); user.settle(); picture(user, "einheit-gestartet")
    }

    /// Verpasst in der letzten Woche: Heute ist schon gewählt, und ein Tipp genügt.
    func testVerpasstesVerschieben() {
        let user = Bediener("einheitVerpasst")
        user.expect("Ausgelassen"); user.settle()
        user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Tag verschieben"].firstMatch); user.settle()
        let move = user.app.buttons["Verschieben"].firstMatch
        XCTAssertTrue(move.exists && move.isEnabled, "Heute lässt sich nicht gleich nehmen"); picture(user, "einheit-verpasst")
        user.tap(move); XCTAssertTrue(user.element("Ausgelassen").waitForNonExistence(timeout: 8), "Die Einheit liegt nicht auf heute")
    }

    /// Ohne Plan führt der Knopf zu den Vorlagen, und die gestartete steht danach in der Liste.
    func testErsterPlan() {
        let user = Bediener("training", options: ["-frisch", "-eigene", "-zugriffgefragt"])
        user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Pläne"])
        user.expect("Noch kein Plan"); picture(user, "plaene-ohne")
        user.tap(user.app.buttons["Plan erstellen"].firstMatch); user.expect("Selbst bauen"); picture(user, "plaene-wege", inMenu: true)
        user.tap("Vorlage nehmen"); user.expect("Vorlagen"); user.settle()
        user.tap("Wochen. "); user.tap("Plan starten")
        user.expect("Läuft gerade"); picture(user, "plaene-gestartet")
        Bediener("heute", options: ["-frisch", "-eigene"]).settle()
    }

    // MARK: Wege

    private func open() -> Bediener {
        let user = Bediener("training")
        user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Pläne"])
        user.expect("Läuft gerade"); user.settle(); user.photograph("plaene-liste", in: self)
        user.tap("Kraft, Ausdauer, Fußball"); user.expect("Woche 3: "); user.settle()
        return user
    }
    private func menu(_ user: Bediener, _ item: String) { user.tap(user.app.navigationBars.buttons["Plan ändern"]); user.tap(item) }
    private func picture(_ user: Bediener, _ name: String, inMenu: Bool = false) {
        user.settle(); user.photograph(name, in: self)
        let small = user.smallTargets(inMenu: inMenu)
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe in \(name): \(small.joined(separator: ", "))")
    }
    /// Die Krafteinheit in der offenen Woche. Ihr Name steht auch auf den Knöpfen daneben, gemeint ist die Zeile mit der Dauer.
    private func openUnit(_ user: Bediener) {
        let row = user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Ganzkörper A", "1h")).firstMatch
        XCTAssertTrue(user.scroll(to: row), "Die Einheit fehlt in der offenen Woche"); user.tap(row); user.settle()
    }
}
