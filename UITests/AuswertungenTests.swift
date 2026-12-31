import XCTest

/// Auswertungen im Bereich Fitness: Trainingsbelastung, Muskeln, Ausdauer und Krafttraining, mit und ohne Werte.
@MainActor
final class AuswertungenTests: XCTestCase {
    private static let screens = ["trainingsbelastung", "trainingsbelastungCardio", "muskeln", "muskelnSaetze", "ausdauer", "krafttraining"]
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    override func setUp() { continueAfterFailure = true }

    func testSeiten() { showScreens(Self.screens + ["kraftMaximum"], pages: 3, prefix: "auswertung-", options: ["-umbruch"]) }

    func testGrosseSchrift() { showScreens(Self.screens, pages: 5, prefix: "auswertung-gross-", options: ["-umbruch"] + Self.large) }
    func testGroessteSchrift() { showScreens(["trainingsbelastung", "muskeln", "krafttraining"], pages: 4, prefix: "auswertung-riesig-", options: ["-umbruch"] + Self.largest) }

    /// Ohne eigene Daten steht nirgends ein geratener Wert, und jeder Knopf ist da.
    func testLeer() {
        let texts = ["trainingsbelastung": ["Noch keine Belastung", "Training starten", "Früheres Training nachtragen"], "muskeln": ["Noch keine Muskeln trainiert", "Training starten", "Früheres Training nachtragen"],
                     "ausdauer": ["Noch keine Ausdauer", "Zugriff prüfen", "Ausdauer nachtragen"], "krafttraining": ["Noch kein Krafttraining", "Training starten", "Früheres Training nachtragen"]]
        for screen in ["trainingsbelastung", "muskeln", "ausdauer", "krafttraining"] {
            for (name, size) in [("", []), ("-gross", Self.large)] {
                let user = Bediener(screen, options: ["-frisch", "-eigene", "-zugriffgefragt", "-umbruch"] + size)
                for text in texts[screen] ?? [] { user.expectBelow(text) }
                user.app.swipeDown(velocity: .fast); user.settle()
                XCTAssertTrue(user.smallTargets().isEmpty, "Zu kleine Knöpfe auf \(screen)\(name)")
                user.photograph("auswertung-leer-\(screen)\(name)", pages: name.isEmpty ? 1 : 3, in: self)
            }
        }
    }

    /// Jede Seite ist von der Hauptseite aus zu erreichen, und zurück geht es auch.
    func testWege() {
        let user = Bediener("training"); user.settle()
        for (card, title) in [("Muskulär", "Trainingsbelastung"), ("Gesamtdauer aller Aktivitäten", "Ausdauer"), ("Sätze gesamt", "Muskeln"), ("Gewicht gesamt", "Krafttraining")] {
            user.tap(card)
            let bar = user.app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "„\(card)“ öffnet „\(title)“ nicht")
            user.settle()
            if title == "Trainingsbelastung" { seeStand(user) }
            user.tap(bar.buttons.firstMatch) { bar.waitForNonExistence(timeout: 10) }
            user.settle()
        }
    }

    /// Unter der Belastung steht der Trainingsstand. Sein Diagramm ist für VoiceOver einzeln da, und die Verteilung der Intensität führt zur Ausdauer.
    private func seeStand(_ user: Bediener) {
        let chart = "Fitness und Ermüdung der letzten 90 Tage"
        user.expectBelow(chart); XCTAssertFalse(user.element(chart, in: .button).exists, "„\(chart)“ steckt in einem Knopf")
        user.photograph("auswertung-trainingsstand", in: self)
        user.tap("Ausdauer nach Intensität")
        let bar = user.app.navigationBars["Ausdauer"]
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "Die Verteilung öffnet „Ausdauer“ nicht")
        user.tap(bar.buttons.firstMatch) { bar.waitForNonExistence(timeout: 10) }
        user.settle()
    }

    // MARK: Startseite, Verlauf und Kalender

    /// Die Startseite mit Beispieldaten, ganz leer und in großer Schrift, dazu die Seiten und Blätter dahinter.
    func testStartseite() {
        for (name, options, pages) in [("voll", [], 4), ("leer", ["-frisch", "-eigene", "-zugriffgefragt"], 3), ("gross", Self.large, 6)] as [(String, [String], Int)] {
            let user = Bediener("training", options: ["-umbruch"] + options)
            user.expect("Trainingspläne"); user.settle()
            XCTAssertTrue(user.smallTargets().isEmpty, "Zu kleine Knöpfe auf der Startseite \(name): \(user.smallTargets())")
            user.photograph("fitness-start-\(name)", pages: pages, in: self)
        }
        let pages = ["trainings", "trainingskalender", "trainingKraft", "trainingsdetail", "trainingBearbeiten", "fitnessBearbeiten", "nachtragen"]
        showScreens(pages, pages: 3, prefix: "fitness-", options: ["-umbruch"])
        showScreens(pages, pages: 5, prefix: "fitness-gross-", options: ["-umbruch"] + Self.large)
        showScreens(["trainings"], pages: 1, prefix: "fitness-leer-", options: ["-umbruch", "-frisch", "-eigene", "-zugriffgefragt"])
    }

    /// Nachgetragen steht ein Training auf der Startseite und im Verlauf, lässt sich umbenennen und verschwindet ganz.
    func testNachtragenAendernLoeschen() {
        let user = Bediener("training", options: ["-frisch", "-eigene", "-zugriffgefragt", "-umbruch"]), bar = user.app.navigationBars
        user.tap(bar.buttons["Mehr"]); user.tap(user.app.buttons["Alle Trainings"].firstMatch); user.expect("Noch kein Training"); user.settle()
        user.tap(bar.buttons["Training nachtragen"]); XCTAssertTrue(user.sheetTitle("Nachtragen").waitForExistence(timeout: 8)); user.settle()
        user.tap(user.app.buttons["Ausdauer"].firstMatch); user.settle()
        let save = user.app.buttons["Training sichern"].firstMatch
        XCTAssertFalse(save.isEnabled, "Ohne Anstrengung lässt es sich sichern")
        user.tap("Anstrengung 6 von 10"); user.settle(); user.photograph("fitness-nachtragen-gewaehlt", in: self)
        user.tap(save) { user.sheetTitle("Nachtragen").waitForNonExistence(timeout: 8) }
        user.expect("Diese Woche"); user.settle(); user.photograph("fitness-verlauf-eins", in: self)

        let row = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Heute'")).firstMatch, menu = user.app.buttons["Optionen für das Training"].firstMatch
        user.tap(row) { menu.waitForExistence(timeout: 8) }
        user.settle(); user.tap(menu); user.tap(user.app.buttons["Bearbeiten"].firstMatch); XCTAssertTrue(user.sheetTitle("Bearbeiten").waitForExistence(timeout: 8)); user.settle()
        user.tap(user.app.buttons["Name"].firstMatch); XCTAssertTrue(user.sheetTitle("Name").waitForExistence(timeout: 8)); user.settle()
        user.type("Runde am See", into: user.app.textFields["Name des Trainings"]); user.tap(user.button("Fertig")) { user.sheetTitle("Name").waitForNonExistence(timeout: 8) }
        user.settle(); user.tap("Änderungen sichern"); XCTAssertTrue(user.sheetTitle("Bearbeiten").waitForNonExistence(timeout: 8)); user.expect("Runde am See"); user.settle()

        let question = user.app.alerts["Training löschen?"]
        user.tap(menu); user.tap(user.app.buttons["Training löschen"].firstMatch) { question.waitForExistence(timeout: 8) }
        user.settle(); user.photograph("fitness-loeschen", in: self)
        user.tap(question.buttons["Training löschen"]) { question.waitForNonExistence(timeout: 8) }
        user.expect("Noch kein Training"); XCTAssertFalse(user.element("Runde am See").exists, "Das gelöschte Training steht noch da")
    }

    /// Ein eigenes Krafttraining aus Apple Health lässt sich umbenennen und löschen. Einen fremden Eintrag kann Lichtstand dort nicht ändern:
    /// Name, Tag und Zeit fehlen, die Anstrengung geht. Löschen lassen sich nur die Sätze, das Training bleibt.
    func testKraftAusHealth() {
        let user = Bediener("trainings", options: ["-umbruch"]), menu = user.app.buttons["Optionen für das Training"].firstMatch, back = user.app.navigationBars.buttons.firstMatch
        func open(_ name: String) { user.expectBelow(name); user.tap(name); XCTAssertTrue(menu.waitForExistence(timeout: 8), "„\(name)“ geht nicht auf"); user.settle() }
        func edit() { user.tap(menu); user.tap(user.app.buttons["Bearbeiten"].firstMatch); XCTAssertTrue(user.sheetTitle("Bearbeiten").waitForExistence(timeout: 8)); user.settle() }

        open("Ganzkörper B")
        user.tap(menu); XCTAssertTrue(user.app.buttons["Bearbeiten"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(user.app.buttons["Training löschen"].exists, "Der fremde Eintrag lässt sich scheinbar löschen")
        user.settle(); user.photograph("fitness-uhr-menue", in: self)
        user.tap(user.app.buttons["Bearbeiten"].firstMatch); XCTAssertTrue(user.sheetTitle("Bearbeiten").waitForExistence(timeout: 8)); user.settle()
        XCTAssertTrue(user.app.buttons["Anstrengung"].firstMatch.exists)
        for name in ["Name", "Tag", "Zeit"] { XCTAssertFalse(user.app.buttons[name].exists, "„\(name)“ steht beim fremden Eintrag da") }
        user.photograph("fitness-uhr-bearbeiten", in: self)
        user.tap(user.app.buttons["Abbrechen"].firstMatch) { user.sheetTitle("Bearbeiten").waitForNonExistence(timeout: 8) }
        user.settle()
        let sets = user.app.alerts["Sätze löschen?"], list = user.app.navigationBars.buttons["Kalender"]
        user.tap(menu); user.tap(user.app.buttons["Sätze löschen"].firstMatch) { sets.waitForExistence(timeout: 8) }
        user.expect("Der Eintrag in Apple Health bleibt."); user.settle(); user.photograph("fitness-uhr-saetze-loeschen", in: self)
        user.tap(sets.buttons["Sätze löschen"]) { sets.waitForNonExistence(timeout: 8) }
        XCTAssertTrue(menu.waitForNonExistence(timeout: 8), "Ohne Sätze gibt es an diesem Eintrag nichts mehr zu ändern")
        user.expect("Ganzkörper B"); XCTAssertFalse(list.exists, "Die Seite schließt sich, obwohl das Training bleibt")
        user.settle(); user.tap(back) { list.waitForExistence(timeout: 8) }
        user.settle()

        open("Ganzkörper A"); edit()
        user.tap(user.app.buttons["Name"].firstMatch); XCTAssertTrue(user.sheetTitle("Name").waitForExistence(timeout: 8)); user.settle()
        user.type(" am Abend", into: user.app.textFields["Name des Trainings"]); user.tap(user.button("Fertig")) { user.sheetTitle("Name").waitForNonExistence(timeout: 8) }
        user.settle(); user.tap("Änderungen sichern"); XCTAssertTrue(user.sheetTitle("Bearbeiten").waitForNonExistence(timeout: 8)); user.expect("am Abend"); user.settle()
        let question = user.app.alerts["Training löschen?"]
        user.tap(menu); user.tap(user.app.buttons["Training löschen"].firstMatch) { question.waitForExistence(timeout: 8) }
        user.settle(); user.tap(question.buttons["Training löschen"]) { question.waitForNonExistence(timeout: 8) }
        XCTAssertTrue(menu.waitForNonExistence(timeout: 8), "Die Seite des gelöschten Trainings steht noch da")
        XCTAssertFalse(user.element("am Abend").exists, "Das gelöschte Training steht noch da")
    }

    /// Der Kalender wählt den Tag der Startseite, zeigt Messwerte statt Zeichen und führt zurück.
    func testKalender() {
        let user = Bediener("training"), bar = user.app.navigationBars
        user.tap(bar.buttons["Kalender"]); user.expect("Heute, "); user.settle(); user.photograph("fitness-kalender", pages: 2, in: self)
        user.tap(bar.buttons["Nach Messwert"]); user.tap(user.app.buttons["Dauer"].firstMatch); user.settle(); user.photograph("fitness-kalender-dauer", in: self)
        user.tap(user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gestern, '")).firstMatch); user.settle()
        user.tap(bar.buttons["Schließen"]) { bar.buttons["Schließen"].waitForNonExistence(timeout: 8) }
        user.expect("Gestern"); XCTAssertFalse(user.element("Heutige Aktivität").exists, "Der Tag aus dem Kalender gilt auf der Startseite nicht")
    }

    /// Ein ausgeschalteter Bereich fehlt auf der Startseite, auch nach einem Neustart, und kommt wieder.
    func testFitnessBearbeiten() {
        let options = ["-eigene", "-zugriffgefragt"]
        var user = Bediener("training", options: ["-frisch"] + options)
        func edit() { user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Fitness bearbeiten"].firstMatch); XCTAssertTrue(user.sheetTitle("Fitness bearbeiten").waitForExistence(timeout: 8)); user.settle() }
        user.expect("Keine Routinen"); edit()
        // Rechts vom Schalter steht der Griff zum Umsortieren.
        user.toggle("Routinen", turnsOff: true, edge: 71); user.settle(); user.photograph("fitness-bearbeiten-aus", in: self)
        user.tap(user.button("Fertig")) { user.sheetTitle("Fitness bearbeiten").waitForNonExistence(timeout: 8) }
        XCTAssertTrue(user.element("Keine Routinen").waitForNonExistence(timeout: 8), "Der ausgeschaltete Bereich steht noch da")
        user = Bediener("training", options: options)
        user.expect("Trainingspläne"); user.settle(); XCTAssertFalse(user.element("Keine Routinen").exists, "Nach dem Neustart ist der Bereich wieder da")
        edit(); user.toggle("Routinen", turnsOn: true, edge: 71); user.settle(); user.tap(user.button("Fertig")); user.expect("Keine Routinen")
    }

    /// Umschalten wechselt Kurve, Körperbild und Balken. Die Namen für VoiceOver sagen, was zu sehen ist.
    func testUmschalten() {
        var user = Bediener("trainingsbelastung")
        user.expect("Belastung muskulär in den letzten 30 Tagen")
        user.tap("Cardio"); user.expect("Belastung Cardio in den letzten 30 Tagen"); user.expect("Zählt Dauer und Puls aller Trainings", timeout: 8)

        user = Bediener("muskeln")
        user.expect("Muskelerholung von vorn"); user.expect("Muskelerholung von hinten")
        user.tap("Sätze"); user.expect("Sätze je Muskel von vorn")

        user = Bediener("krafttraining")
        user.expect("Bewegtes Gewicht je Woche"); user.expect("je Woche, ab Montag")
        for (period, step) in [("7 Tage", "Tag"), ("Jahr", "Monat"), ("3 Monate", "Woche")] {
            user.tap(period); user.expect("Bewegtes Gewicht je \(step)"); user.settle()
            user.photograph("auswertung-kraft-\(step.lowercased())-\(period.prefix(1).lowercased())", in: self)
        }
        user.tap("Dauer"); user.expect("Dauer je Woche")
        user.tap("1RM"); user.expect("Geschätztes Maximum je Woche")

        user = Bediener("ausdauer")
        user.expect("Kilometer je Woche")
        user.tap("Jahr"); user.expect("Kilometer je Monat"); user.settle(); user.photograph("auswertung-ausdauer-jahr", in: self)
    }
}
