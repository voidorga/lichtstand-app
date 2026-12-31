import XCTest

/// Routinen und Übungen: Liste, Editor, Suche, Filter, Übungsseite und die Wege dazwischen.
@MainActor
final class UebungenTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    override func setUp() { continueAfterFailure = false }

    // MARK: Suche

    func testListeSucheFilterUndDetail() {
        let user = Bediener("katalog")
        user.expect("Zuletzt benutzt"); user.settle(); see(small: user, "in der Übungsliste")
        user.photograph("uebungen-liste", pages: 2, in: self)
        search(user, "bench press")
        user.expect("Bankdrücken"); user.settle()
        XCTAssertFalse(user.element("Klimmzug", in: .button).exists, "Die Suche filtert nicht")
        user.photograph("uebungen-suche-englisch", in: self)
        user.tap("Suche löschen")
        search(user, "kh curl")
        user.expect("Bizepscurl mit Kurzhanteln"); user.settle()
        XCTAssertFalse(user.element("Bizepscurl mit Langhantel", in: .button).exists, "Das Kürzel filtert nicht")
        user.photograph("uebungen-suche-kuerzel", in: self)
        user.tap("Suche löschen")
        search(user, "trap bar")
        user.tap("Kreuzheben mit der Trap Bar")
        user.expect("Noch nicht trainiert"); user.settle(); see(small: user, "auf einer Übung ohne Verlauf")
        user.photograph("uebung-leer", in: self)
        user.tap("Anleitung ansehen"); user.expect("In der Stange stehen"); user.settle()
        user.photograph("uebung-anleitung-ohne-verlauf", in: self)
    }

    func testFilterUndKeinTreffer() {
        let user = Bediener("katalog")
        user.expect("Zuletzt benutzt")
        user.tap("Muskel"); XCTAssertTrue(user.sheetTitle("Filter").waitForExistence(timeout: 8)); user.settle()
        XCTAssertGreaterThanOrEqual(count(user), 700)
        user.photograph("uebungen-filter-leer", in: self)
        user.tap(user.app.buttons["Waden"]); user.tap(user.app.buttons["Kurzhanteln"]); user.settle()
        XCTAssertEqual(count(user), 7); see(small: user, "im Filter")
        user.tap(user.app.buttons["Langhantel"]); user.settle()
        XCTAssertGreaterThan(count(user), 7, "Ein zweites Gerät grenzt ein, statt dazuzukommen")
        user.photograph("uebungen-filter-gewaehlt", in: self)
        user.tap(user.app.buttons["Langhantel"]); user.tap("7 Übungen zeigen")
        user.expect("Auch beteiligt"); user.settle()
        XCTAssertEqual(user.app.buttons["Muskel"].value as? String, "Waden")
        user.photograph("uebungen-gefiltert", in: self)
        search(user, "xyzq")
        user.expect("Nichts gefunden"); user.settle()
        XCTAssertFalse(user.element("Auch beteiligt").exists, "Leerer Abschnitt mit Überschrift")
        user.photograph("uebungen-kein-treffer", in: self)
        user.tap("Filter entfernen"); user.settle()
        XCTAssertEqual(user.app.buttons["Muskel"].value as? String, "Alle")
        user.tap("Eigene Übung anlegen"); XCTAssertTrue(user.sheetTitle("Eigene Übung").waitForExistence(timeout: 8))
        XCTAssertEqual(user.app.textFields["Name der Übung"].value as? String, "xyzq", "Der gesuchte Name geht nicht mit")
    }

    // MARK: Übung

    func testUebungsseite() {
        let user = Bediener("uebung")
        user.expect("Bester Satz"); user.settle(); see(small: user, "beim Fortschritt")
        user.photograph("uebung-fortschritt", pages: 2, in: self)
        user.tap(user.app.buttons["Bewegt"]); user.expect("Bewegt im Training"); user.settle()
        user.photograph("uebung-bewegt", in: self)
        user.tap("Zeitraum"); user.tap("4 Wochen"); user.settle()
        XCTAssertEqual(user.app.buttons["Zeitraum"].value as? String, "4 Wochen")
        user.tap(user.app.buttons["Verlauf"]); user.settle(); see(small: user, "beim Verlauf")
        user.photograph("uebung-verlauf", pages: 2, in: self)
        user.tap(user.app.buttons["Anleitung"]); user.expect("Hauptmuskel"); user.settle()
        user.photograph("uebung-anleitung", in: self)
        user.tap("Zur Routine hinzufügen"); user.expect("Neue Routine"); user.settle(); user.photograph("uebung-in-routine", in: self)
        user.tap("Neue Routine"); XCTAssertTrue(user.sheetTitle("Neue Routine").waitForExistence(timeout: 10))
        user.expect("Satz hinzufügen")
    }

    func testEigeneUebung() {
        let user = Bediener("routineBearbeiten")
        user.tap("Übung hinzufügen"); search(user, "Handtuchrudern xy")
        user.expect("Nichts gefunden"); user.tap("Eigene Übung anlegen")
        XCTAssertTrue(user.sheetTitle("Eigene Übung").waitForExistence(timeout: 8)); user.settle(); see(small: user, "beim Anlegen einer Übung")
        user.tap("Sichern und hinzufügen"); user.expect("Wähle einen Hauptmuskel."); user.settle()
        user.photograph("eigene-uebung-fehlt", in: self)
        user.tap("Hauptmuskel hinzufügen"); user.tap("Latissimus")
        user.tap("Helfenden Muskel hinzufügen"); user.tap("Bizeps")
        user.tap("Nur Wdh."); user.settle(); user.photograph("eigene-uebung", in: self)
        user.tap("Sichern und hinzufügen"); user.expect("1 Übung hinzufügen"); user.tap("1 Übung hinzufügen")
        let row = user.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Handtuchrudern xy")).firstMatch
        XCTAssertTrue(user.scroll(to: row), "Die eigene Übung fehlt in der Routine"); user.settle()
        user.photograph("eigene-uebung-in-routine", in: self)
    }

    func testLangerName() {
        let user = Bediener("katalog")
        search(user, "gestreckten beinen multipresse")
        user.tap("Kreuzheben mit gestreckten Beinen an der Multipresse")
        user.tap(user.app.buttons["Anleitung"]); user.expect("Näher an die Stange"); user.settle()
        user.photograph("uebungen-detail-langer-name", in: self)
    }

    // MARK: Routinen

    func testNeueUebungInRoutine() {
        let user = Bediener("routinen")
        user.tap("Optionen für Ganzkörper A"); user.tap("Bearbeiten")
        user.tap("Übung hinzufügen")
        search(user, "trap bar")
        user.tap("Kreuzheben mit der Trap Bar auswählen")
        let add = user.app.buttons["1 Übung hinzufügen"]
        XCTAssertTrue(add.waitForExistence(timeout: 8) && add.isHittable, "„hinzufügen“ fehlt während der Suche")
        XCTAssertLessThanOrEqual(add.frame.maxY, user.app.keyboards.firstMatch.frame.minY + 1, "Die Tastatur verdeckt „hinzufügen“")
        user.photograph("uebungen-auswahl", in: self)
        user.tap(add); user.settle()
        user.tap("Sichern")
        user.tap("Optionen für Ganzkörper A"); user.tap("Bearbeiten")
        let row = user.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Kreuzheben mit der Trap Bar")).firstMatch
        XCTAssertTrue(user.scroll(to: row), "Die Übung fehlt in der gespeicherten Routine")
        user.settle(); user.photograph("uebungen-routine", in: self)
    }

    /// Kategorie, Anheften, Duplizieren und Löschen aus dem Menü der Liste.
    func testRoutinenOrdnen() {
        let user = Bediener("routinen")
        user.expect("Ganzkörper A"); user.settle(); see(small: user, "in der Liste der Routinen")
        user.photograph("routinen-liste", in: self)
        user.tap("Optionen für Ganzkörper A"); user.expect("Kategorie ändern"); user.settle(); user.photograph("routinen-menue", in: self)
        user.tap("Kategorie ändern"); XCTAssertTrue(user.sheetTitle("Kategorie").isThere(within: 8))
        user.tap("Neue Kategorie"); user.type("Zu Hause", into: user.app.textFields["Name der Kategorie"])
        user.settle(); see(small: user, "bei der Kategorie"); user.photograph("routinen-kategorie", in: self)
        user.tap("Übernehmen"); XCTAssertTrue(user.sheetTitle("Kategorie").waitForNonExistence(timeout: 8))
        user.tap("Optionen für Ganzkörper B"); user.tap("Anheften"); user.expect("Angeheftet"); user.settle()
        user.photograph("routinen-abschnitte", in: self)
        user.tap(user.app.buttons["Zu Hause"]); user.settle()
        XCTAssertTrue(user.app.buttons["Ganzkörper A"].exists); XCTAssertFalse(user.app.buttons["Ganzkörper B"].exists, "Die Kategorie grenzt nicht ein")
        user.photograph("routinen-gefiltert", in: self)
        user.tap("Optionen für Ganzkörper A"); user.tap("Duplizieren"); user.expect("Ganzkörper A (Kopie)")
        user.tap("Optionen für Ganzkörper A (Kopie)"); user.tap("Routine löschen")
        let alert = user.app.alerts["Routine löschen?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 8)); user.settle(); user.photograph("routinen-loeschen", in: self)
        user.tap(alert.buttons["Routine löschen"]) { alert.waitForNonExistence(timeout: 8) }
        XCTAssertTrue(user.app.buttons["Ganzkörper A (Kopie)"].waitForNonExistence(timeout: 8), "Die gelöschte Routine steht noch da")
    }

    /// Menü einer Übung, Notiz, Reihenfolge und der Umschalter zwischen Wiederholungen und Dauer.
    func testRoutineBearbeiten() {
        let user = Bediener("routineBearbeiten")
        user.expect("Satz hinzufügen"); user.settle(); see(small: user, "im Editor")
        user.photograph("routine", pages: 3, in: self)
        for _ in 0..<4 { user.app.swipeDown(velocity: .fast) }
        let menu = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Optionen für")).firstMatch
        user.tap(menu); user.expect("Übung tauschen"); user.settle(); user.photograph("routine-uebung-menue", in: self)
        user.tap("Reihenfolge ändern"); XCTAssertTrue(user.sheetTitle("Reihenfolge").waitForExistence(timeout: 8)); user.settle()
        user.photograph("routine-reihenfolge", in: self); user.tap("Fertig")
        XCTAssertTrue(user.sheetTitle("Reihenfolge").waitForNonExistence(timeout: 8))
        let amount = user.app.textFields.matching(NSPredicate(format: "label ENDSWITH %@", "Wiederholungen")).firstMatch
        XCTAssertTrue(user.scroll(to: amount)); user.tap(amount); user.expect("Weiter"); user.settle(); see(small: user, "über der Tastatur")
        user.photograph("routine-tastatur", in: self)
        user.tap(user.app.buttons["Dauer"]); user.settle()
        XCTAssertTrue(user.app.textFields.matching(NSPredicate(format: "label ENDSWITH %@", "Sekunden")).firstMatch.exists, "Der Umschalter wirkt nicht")
        user.photograph("routine-tastatur-dauer", in: self)
        user.tap(user.app.buttons["Wiederholungen"]); user.tap(user.app.buttons["Weiter"].firstMatch) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 8) }
        user.tap("Namen ändern"); XCTAssertTrue(user.app.textFields["Name der Routine"].waitForExistence(timeout: 8)); user.settle()
        user.photograph("routine-umbenennen", in: self)
    }

    /// Ohne Routine und in einer neuen steht, was zu tun ist.
    func testLeer() {
        let user = Bediener("routinen", options: ["-eigene", "-frisch"])
        user.expect("Noch keine Routine"); user.settle(); see(small: user, "ohne Routine"); user.photograph("routinen-keine", in: self)
        user.tap("Routine anlegen"); user.expect("Noch keine Übungen"); user.settle()
        XCTAssertFalse(user.app.buttons["Sichern"].isEnabled, "Eine leere Routine lässt sich sichern")
        user.photograph("routine-neu", in: self)
        XCTAssertFalse(user.app.buttons["Notiz hinzufügen"].exists, "In einer leeren Routine gibt es noch nichts zu notieren")
        user.tap("Abbrechen"); user.expect("Noch keine Routine")
    }

    /// Das Training öffnet nur die Seite Fitness, deshalb geht es hier den ganzen Weg über ihr Menü.
    func testStartAusDerListe() {
        let empty = Bediener("training", options: ["-eigene", "-frisch"])
        openRoutines(empty); empty.tap("Ohne Routine starten"); empty.expect("Training ändern", timeout: 15)
        let user = Bediener("training")
        openRoutines(user); user.settle(); user.tap(user.app.buttons["Ganzkörper A starten"])
        // Erst steht da, was dran ist, der Knopf unten beginnt es.
        user.expect("Trainingsroutine", timeout: 15); user.settle(); see(small: user, "vor dem Start einer Routine")
        XCTAssertFalse(user.element("Training ändern").exists, "Das Training beginnt schon in der Liste")
        user.photograph("routinen-vor-dem-start", pages: 2, in: self)
        user.tap(user.app.buttons["Starten"].firstMatch); user.expect("Training ändern", timeout: 15); user.settle()
        user.photograph("routinen-gestartet", in: self)
    }

    // MARK: Gerät

    /// Mit einer gekoppelten Uhr stehen drei Geräte zur Wahl, vorgegeben sind beide. Ihr Puls steht dann in der Leiste.
    func testGeraet() {
        let user = beforeStart("-uhr-da"), device = user.element("Gerät", in: .button)
        XCTAssertEqual(device.value as? String, "iPhone und Apple Watch")
        see(small: user, "bei der Wahl des Geräts"); user.photograph("geraet", in: self)
        user.tap("Gerät")
        for name in ["iPhone und Apple Watch", "Nur iPhone", "Nur Apple Watch"] { XCTAssertTrue(choice(name, user).waitForExistence(timeout: 8), "„\(name)“ fehlt im Menü") }
        user.settle(); user.photograph("geraet-menue", in: self)
        choose("Nur iPhone", user)
        user.settle(); user.photograph("geraet-iphone", in: self)
        user.tap("Gerät"); choose("iPhone und Apple Watch", user)
        user.tap(user.app.buttons["Starten"].firstMatch); user.expect("Training ändern", timeout: 15); user.settle()
        XCTAssertTrue(pulse(user).contains("Puls 131"), "Der Puls der Uhr fehlt in der Leiste: \(pulse(user))")
        user.photograph("geraet-mit-puls", in: self)
    }

    /// „Nur Apple Watch“: Auf dem iPhone läuft es klein mit, ohne die Seite zu öffnen.
    func testNurAufDerUhr() {
        let user = beforeStart("-uhr-da")
        user.tap("Gerät"); choose("Nur Apple Watch", user)
        user.tap(user.app.buttons["Starten"].firstMatch)
        XCTAssertTrue(user.app.buttons["training-klein"].firstMatch.waitForExistence(timeout: 15), "Das Training läuft auf dem iPhone nicht mit")
        user.settle()
        XCTAssertFalse(user.element("Training ändern").exists, "Die Trainingsseite öffnet sich, obwohl nur die Uhr gewählt ist")
        user.photograph("geraet-nur-uhr", in: self)
    }

    /// Meldet sich die Uhr nicht, geht das Training hier weiter, die App sagt es, und nirgends steht ein Puls.
    func testUhrAntwortetNicht() {
        let user = beforeStart("-uhr-stumm")
        user.tap(user.app.buttons["Starten"].firstMatch)
        let notice = user.app.alerts.containing(NSPredicate(format: "label BEGINSWITH %@", "Die Apple Watch antwortet nicht.")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 20), "Die App sagt nicht, dass die Uhr fehlt")
        user.settle(); user.photograph("geraet-uhr-stumm", in: self)
        user.tap(notice.buttons.firstMatch); XCTAssertTrue(notice.waitForNonExistence(timeout: 8))
        user.expect("Training ändern", timeout: 15); user.settle()
        XCTAssertFalse(pulse(user).contains("Puls"), "Ohne Uhr steht ein Puls da: \(pulse(user))")
    }

    private func beforeStart(_ watch: String) -> Bediener {
        let user = Bediener("training", options: ["-umbruch", watch])
        openRoutines(user); user.settle(); user.tap(user.app.buttons["Ganzkörper A starten"])
        user.expect("Trainingsroutine", timeout: 15); user.settle()
        return user
    }
    private func pulse(_ user: Bediener) -> String { user.app.buttons["trainingsleiste"].firstMatch.value as? String ?? "" }
    /// Ein Eintrag im Menü. Sein Name beginnt mit dem Gerät, dahinter steht der zweite Text.
    private func choice(_ name: String, _ user: Bediener) -> XCUIElement { user.app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ AND elementType != 48", name)).firstMatch }
    private func choose(_ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let item = choice(name, user), device = user.element("Gerät", in: .button)
        XCTAssertTrue(item.waitForExistence(timeout: 8), "„\(name)“ fehlt im Menü", file: file, line: line)
        user.tap(item)
        let chosen = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", name), object: device)
        XCTAssertEqual(XCTWaiter().wait(for: [chosen], timeout: 8), .completed, "„\(name)“ ist nicht gewählt", file: file, line: line)
    }

    // MARK: Größte Schrift

    func testGrosseSchrift() {
        showScreens(["katalog", "uebungen", "routinen", "routineBearbeiten", "eigeneUebung", "uebung"], pages: 2, prefix: "gross-", options: Self.large)
        let user = Bediener("uebungen", options: Self.large)
        user.expect("Zuletzt benutzt"); user.settle()
        user.tap(user.app.buttons["Kniebeuge auswählen"])
        user.expect("1 Übung hinzufügen"); user.settle()
        user.photograph("gross-auswahl-gewaehlt", in: self)
        user.tap("Muskel"); XCTAssertTrue(user.sheetTitle("Filter").waitForExistence(timeout: 8)); user.settle()
        see(small: user, "im Filter in größter Schrift"); user.photograph("gross-filter", pages: 2, in: self)
        // „Abbrechen“ gibt es auch auf der Seite dahinter.
        user.tap("Übungen zeigen"); XCTAssertTrue(user.sheetTitle("Filter").waitForNonExistence(timeout: 8)); user.settle()
        user.tap(user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Kniebeuge, Langhantel")).firstMatch)
        user.expect("Bester Satz"); user.settle()
        user.tap(user.app.buttons["Verlauf"]); user.settle(); user.photograph("gross-verlauf", in: self)
        user.tap(user.app.buttons["Anleitung"]); user.settle(); user.photograph("gross-anleitung", pages: 2, in: self)
    }

    // MARK: Hilfen

    private func openRoutines(_ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"].firstMatch); user.tap(user.app.buttons["Routinen"].firstMatch)
        XCTAssertTrue(user.app.navigationBars["Routinen"].waitForExistence(timeout: 10), "Die Liste der Routinen öffnet nicht")
    }

    /// So viele Übungen nennt der Knopf im Filter.
    private func count(_ user: Bediener) -> Int {
        let button = user.app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "zeigen")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8), "Der Knopf im Filter fehlt")
        return Int(button.label.prefix { $0.isNumber }) ?? -1
    }

    private func search(_ user: Bediener, _ text: String) {
        let field = user.exerciseSearch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        user.tap(field); field.typeText(text)
    }

    private func see(small user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }
}
