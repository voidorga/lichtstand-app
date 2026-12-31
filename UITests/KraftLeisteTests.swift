import XCTest

/// Das Training als Blatt und als kleine Leiste über den Bereichen. Eine Pause endet hier nur auf Zuruf (`-meldung-steht`), keine Prüfung hängt an Sekunden.
@MainActor
final class KraftLeisteTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let own = ["-eigene", "-zugriffgefragt", "-meldung-steht"]
    override func setUp() { continueAfterFailure = false }

    /// In jedem Zustand steht dort, was dran ist. Play und „Weiter trainieren“ öffnen die Seite, der Haken lässt sie klein.
    func testZustaende() {
        let user = begin()
        shrink(user)
        see(user, "Als Nächstes Kniebeuge, Aufwärmsatz 1", step: "Aufwärmsatz 1 starten", "kraftleiste-bereit")
        // Neben der Leiste bleibt vom Gespräch nur die Kugel, und jeder Bereich zeigt beides.
        XCTAssertLessThan(orb(user).frame.width, 80, "Die Frageleiste steht noch ganz da")
        XCTAssertLessThan(orb(user).frame.maxX, bar(user).frame.minX, "Die Kugel steht nicht links von der Leiste")
        user.open(tab: "Übersicht"); XCTAssertTrue(bar(user).waitForExistence(timeout: 8), "In einem anderen Bereich fehlt das Training")
        user.settle(); user.photograph("kraftleiste-uebersicht", in: self)

        press(user); grown(user); user.expect("Aufwärmsatz 1 läuft")
        shrink(user)
        see(user, "Kniebeuge, Aufwärmsatz 1 läuft", step: "Aufwärmsatz 1 abhaken", "kraftleiste-satz")
        press(user)
        see(user, "Pause, danach Kniebeuge, Aufwärmsatz 2", step: "Aufwärmsatz 2 starten", "kraftleiste-pause")
        XCTAssertFalse(user.element("Training ändern").exists, "Der Haken in der Leiste öffnet das Training")
        Bediener.release(.meldung)
        see(user, "Als Nächstes Kniebeuge, Aufwärmsatz 2", step: "Aufwärmsatz 2 starten", "kraftleiste-pause-vorbei")

        open(user)
        user.tap("Training ändern"); user.tap("Training pausieren"); user.expect("Weiter trainieren"); user.settle()
        shrink(user)
        see(user, "Ganzkörper A, pausiert", step: "Weiter trainieren", "kraftleiste-angehalten")
        let still = bar(user).value as? String
        user.settle(); user.settle()
        XCTAssertEqual(bar(user).value as? String, still, "Die Uhr läuft weiter, obwohl das Training angehalten ist")
        press(user); grown(user)
        XCTAssertTrue(user.element("Dauer, pausiert").waitForNonExistence(timeout: 8), "Das Training steht noch still")
    }

    /// Ohne Übung und mit lauter erledigten Sätzen gibt es nichts zu starten, dann fehlt der Knopf.
    func testLeerUndAllesErledigt() {
        let user = begin(nil)
        shrink(user)
        see(user, "Freies Training. Dauer", step: nil, "kraftleiste-leer")
        open(user)
        guard let recent = user.front(user.app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ AND label != %@", " hinzufügen", "Übung hinzufügen"))) else { return XCTFail("„Zuletzt benutzt“ ist leer") }
        user.tap(recent) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
        for _ in 0..<12 where !user.app.buttons["Zum Abschluss"].exists { user.tap("Nächsten Satz starten"); user.expect("Satz abhaken"); user.tap("Satz abhaken"); user.settle() }
        user.expect("Zum Abschluss")
        shrink(user)
        see(user, "Alle Sätze erledigt", step: nil, "kraftleiste-erledigt")
        open(user); user.tap("Zum Abschluss"); user.expect("Training sichern")
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        // Dahinter liegt die Trainingsseite, auch dort steht „Fertig“.
        guard let done = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Fertig"))) else { return XCTFail("„Fertig“ fehlt im Abschluss") }
        user.tap(done) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.element("Training ändern").waitForNonExistence(timeout: 10), "Nach dem Sichern bleibt das Training offen")
        gone(user, "nach dem Sichern"); user.settle(); user.photograph("kraftleiste-gesichert", in: self)
    }

    /// Der zweite Tipp eines Doppeltipps zählt nirgends.
    func testDoppeltipp() {
        let user = begin()
        shrink(user)
        step(user).doubleTap(); Thread.sleep(forTimeInterval: 3)
        grown(user); user.expect("Aufwärmsatz 1 läuft")
        shrink(user)
        step(user).doubleTap(); Thread.sleep(forTimeInterval: 3)
        says(user, "Pause, danach Kniebeuge, Aufwärmsatz 2")
        bar(user).doubleTap(); Thread.sleep(forTimeInterval: 3)
        grown(user); user.expect("Pause läuft"); user.expect("Aufwärmsatz 2 starten")
        user.settle(); user.photograph("kraftleiste-doppeltipp", in: self)
    }

    /// Kugel, Plus und jedes Blatt gehen auch neben dem Training, danach steht es noch da.
    func testAndereBlaetter() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.expect("Aufwärmsatz 1 läuft")
        shrink(user)
        user.tap(orb(user)) { user.app.descendants(matching: .any)["eingabe"].firstMatch.waitForExistence(timeout: 10) }
        user.settle(); user.photograph("kraftleiste-assistent", in: self)
        user.tap("Schließen")
        XCTAssertTrue(user.app.descendants(matching: .any)["eingabe"].firstMatch.waitForNonExistence(timeout: 10)); user.settle()
        says(user, "Kniebeuge, Aufwärmsatz 1 läuft")
        user.open(tab: "Eintragen"); user.settle(); user.photograph("kraftleiste-plus", in: self)
        user.tap("250 ml"); user.expect("250 ml Wasser eingetragen"); user.settle(); user.photograph("kraftleiste-meldung", in: self)
        Bediener.release(.meldung)
        says(user, "Kniebeuge, Aufwärmsatz 1 läuft")
        // Mitten im Training getippt: Die Mitteilung zu einer Änderung geht vor, auch über einem Blatt des Trainings.
        open(user)
        user.tap("Training ändern"); user.tap("Reihenfolge ändern")
        XCTAssertTrue(user.sheetTitle("Reihenfolge").waitForExistence(timeout: 8)); user.settle()
        interrupt(user, picture: "kraftleiste-mitteilung")
        says(user, "Kniebeuge, Aufwärmsatz 1 läuft")
        open(user); user.expect("Aufwärmsatz 1 läuft")

        // Mitten im Schreiben: Der angefangene Rückblick steht danach wieder da. Erst das X verwirft ihn.
        user.tap("Rückblick hinzufügen"); XCTAssertTrue(user.sheetTitle("Rückblick").waitForExistence(timeout: 10)); user.settle()
        user.type("Lief rund", into: reflection(user)); user.settle()
        interrupt(user)
        open(user); user.tap("Rückblick hinzufügen")
        XCTAssertTrue(user.sheetTitle("Rückblick").waitForExistence(timeout: 10)); user.settle()
        XCTAssertEqual(reflection(user).value as? String, "Lief rund", "Der angefangene Rückblick ist weg"); user.photograph("kraftleiste-entwurf", in: self)
        user.tap(user.app.buttons["Abbrechen"].firstMatch) { user.sheetTitle("Rückblick").waitForNonExistence(timeout: 8) }
        user.settle(); user.tap("Rückblick hinzufügen")
        XCTAssertTrue(user.sheetTitle("Rückblick").waitForExistence(timeout: 10)); user.settle()
        XCTAssertNotEqual(reflection(user).value as? String, "Lief rund", "Ein verworfener Rückblick kommt zurück")
        user.tap(user.app.buttons["Abbrechen"].firstMatch) { user.sheetTitle("Rückblick").waitForNonExistence(timeout: 8) }
    }

    /// Mitten im Eintragen kommt eine Mitteilung: Die eigene Übung und die gewählte Anstrengung stehen danach wieder da. Die Übung vergisst erst „Verwerfen“, die Anstrengung bleibt auch nach „Zurück“.
    func testEntwuerfe() {
        let user = begin(), name = user.app.textFields["Name der Übung"].firstMatch
        openOwnExercise(user)
        user.type("Handtuchrudern xy", into: name); user.settle()
        interrupt(user)
        open(user); openOwnExercise(user)
        XCTAssertEqual(name.value as? String, "Handtuchrudern xy", "Die angefangene Übung ist weg"); user.photograph("kraftleiste-entwurf-uebung", in: self)
        user.tap(close(user)) { user.app.buttons["Verwerfen"].firstMatch.waitForExistence(timeout: 8) }
        user.tap(user.app.buttons["Verwerfen"].firstMatch) { user.sheetTitle("Eigene Übung").waitForNonExistence(timeout: 8) }
        user.settle(); user.tap("Eigene Übung anlegen")
        XCTAssertTrue(user.sheetTitle("Eigene Übung").waitForExistence(timeout: 10)); user.settle()
        XCTAssertNotEqual(name.value as? String, "Handtuchrudern xy", "Eine verworfene Übung kommt zurück")
        user.tap(close(user)) { user.sheetTitle("Eigene Übung").waitForNonExistence(timeout: 8) }
        user.settle(); user.tap("Abbrechen"); XCTAssertTrue(user.sheetTitle("Übungen").waitForNonExistence(timeout: 8)); grown(user)

        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        let dial = user.app.descendants(matching: .any)["anstrengung"].firstMatch
        end(user); XCTAssertEqual(dial.value as? String, "6 von 10, Fordernd")
        user.tap(dial, at: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.897, dy: 0.393))) {
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH '8 von 10'"), object: dial)], timeout: 8) == .completed
        }
        user.settle()
        interrupt(user)
        open(user); end(user); XCTAssertEqual(dial.value as? String, "8 von 10, Sehr hart", "Die gewählte Anstrengung ist weg")
        user.photograph("kraftleiste-entwurf-anstrengung", in: self)
        user.tap("Zurück zum Training"); XCTAssertTrue(dial.waitForNonExistence(timeout: 8)); user.settle()
        end(user); XCTAssertEqual(dial.value as? String, "8 von 10, Sehr hart", "„Zurück zum Training“ vergisst die gewählte Anstrengung")
    }

    /// Läuft schon ein Training, öffnet jeder Start dieses, und kein zweites beginnt.
    func testZweiterStart() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.expect("Aufwärmsatz 1 läuft")
        shrink(user)
        // Von der Seite der Routine aus und über das Menü hinter dem Plus.
        user.tap(user.app.buttons["Starten"].firstMatch); grown(user)
        user.expect("Aufwärmsatz 1 läuft"); shrink(user)
        user.open(tab: "Eintragen"); user.settle(); user.photograph("kraftleiste-plus-laeuft", in: self)
        XCTAssertFalse(user.app.buttons["Krafttraining leer starten"].exists, "Neben dem laufenden Training lässt sich ein zweites starten")
        user.tap("Ganzkörper A läuft, öffnen"); grown(user)
        user.expect("Aufwärmsatz 1 läuft")
        XCTAssertFalse(user.element("Womit fängst du an?").exists, "Ein zweites Training hat begonnen")
        user.settle(); user.photograph("kraftleiste-zweiter-start", in: self)
    }

    /// Fehlen die Wiederholungen, bleibt der Satz offen, und das Training geht mit dem Feld dafür auf.
    func testWiederholungenFehlen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.expect("Aufwärmsatz 1 läuft")
        let reps = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN {49, 52}", "Aufwärmsatz 1, Wiederholungen")).firstMatch
        user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3), into: reps, at: reps.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        user.tap(user.app.buttons["Weiter"].firstMatch) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 8) }
        shrink(user)
        user.feel("Haken in der kleinen Leiste ohne Wiederholungen") { press(user) }
        grown(user)
        user.expect("Trag zuerst die Wiederholungen ein.")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 10), "Das fehlende Feld öffnet sich nicht")
        user.settle(); user.photograph("kraftleiste-wiederholungen-fehlen", in: self)
        // Dasselbe an der großen Leiste: Sie weicht im selben Moment der Tastatur, die Warnung spielt trotzdem, und nur einmal.
        user.tap(user.app.buttons["Weiter"].firstMatch) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 8) }
        user.settle()
        user.feel("Haken ohne Wiederholungen") { user.tap("Satz abhaken") }
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 10), "Das fehlende Feld öffnet sich an der großen Leiste nicht")
    }

    /// Über einem Blatt ging auf der Planseite kein Menü auf. In der Übungsauswahl über dem Training muss das Blatt zum Filtern aufgehen und wirken.
    func testAuswahlImBlatt() {
        let user = begin()
        user.tap("Training ändern"); user.tap("Übung hinzufügen")
        XCTAssertTrue(user.sheetTitle("Übungen").waitForExistence(timeout: 10)); user.settle()
        user.tap("Muskel")
        XCTAssertTrue(user.sheetTitle("Filter").waitForExistence(timeout: 8), "Der Filter geht nicht auf"); user.settle()
        user.photograph("kraftleiste-auswahl-filter", in: self)
        user.tap(user.app.buttons["Waden"]); user.tap(user.app.buttons["Kurzhanteln"]); user.settle()
        user.tap(user.app.buttons["7 Übungen zeigen"]) { user.sheetTitle("Filter").waitForNonExistence(timeout: 8) }
        XCTAssertTrue(user.sheetTitle("Übungen").exists, "Nach dem Filtern ist die Auswahl zu"); user.settle()
        user.photograph("kraftleiste-auswahl-gefiltert", in: self)
        user.tap("Abbrechen"); XCTAssertTrue(user.sheetTitle("Übungen").waitForNonExistence(timeout: 8)); grown(user)
    }

    /// Nach einem Neustart steht das Training als Leiste da. „Alle eigenen Daten löschen“ nimmt es mit, auch nach dem nächsten Start.
    func testNeustartUndLoeschen() {
        var user = beginOwn()
        user = Bediener("training", options: Self.own)
        says(user, "Freies Training. Dauer", timeout: 40)
        XCTAssertFalse(user.element("Training ändern").exists, "Nach dem Neustart liegt das Training über der App")
        user.settle(); user.photograph("kraftleiste-neustart", in: self)
        // Beim Löschen läuft noch eine Pause. Endet sie danach, sichert das Training ein letztes Mal, genau das brächte es zurück.
        open(user); user.tap("Übung hinzufügen")
        let search = user.exerciseSearch
        XCTAssertTrue(search.isThere(within: 15)); user.type("Unterarmstütz", into: search)
        user.tap(user.app.buttons["Unterarmstütz auswählen"].firstMatch); user.tap(user.app.buttons["1 Übung hinzufügen"].firstMatch) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        shrink(user); says(user, "Pause, danach Unterarmstütz")

        user.open(tab: "Übersicht"); user.tap("Einstellungen")
        user.tap("Alle eigenen Daten löschen"); user.expect("Alle eigenen Daten löschen?"); user.tap(user.app.alerts.buttons["Löschen"])
        XCTAssertTrue(user.app.alerts.firstMatch.waitForNonExistence(timeout: 8)); gone(user, "nach dem Löschen")
        Bediener.release(.meldung)
        user.settle(); user.settle(); user.photograph("kraftleiste-geloescht", in: self)
        // Hier zeigt die App die Einrichtung, dort fehlt die Leiste immer. Erst der Neustart zeigt die Bereiche wieder und damit, was in den Daten steht.
        user = Bediener("training", options: Self.own)
        XCTAssertTrue(orb(user).waitForExistence(timeout: 40)); user.settle()
        gone(user, "nach dem Löschen und einem Neustart"); XCTAssertGreaterThan(orb(user).frame.width, 150, "Die Frageleiste ist nicht wieder ganz da")
    }

    /// Ein Training gehört zu seinen Daten. Wer beim Update noch den früheren Schalter für erfundene Daten an hatte, findet sein eigenes laufendes Training wieder und kein fremdes.
    func testDatenwechsel() {
        beginOwn()
        let user = Bediener("training", options: Self.own + ["-alter-demo-modus"])
        says(user, "Freies Training. Dauer", timeout: 40)
        XCTAssertFalse(user.element("Ganzkörper A").exists, "Nach dem Update stehen erfundene Routinen da")
        user.settle(); user.photograph("kraftleiste-eigene-daten", in: self)
        open(user); user.expect("Womit fängst du an?")
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"], discard = user.app.alerts["Training verwerfen?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Training verwerfen"]) { discard.waitForExistence(timeout: 8) }
        user.settle(); user.tap(discard.buttons["Verwerfen"]) { user.element("Training ändern").waitForNonExistence(timeout: 10) }
        gone(user, "nach dem Verwerfen")
    }

    /// In größter Schrift passen Name, Zeit und Knopf nebeneinander.
    func testGrosseSchrift() {
        let user = begin(options: Self.large)
        shrink(user)
        see(user, "Als Nächstes Kniebeuge, Aufwärmsatz 1", step: "Aufwärmsatz 1 starten", "riesig-kraftleiste-bereit")
        press(user); grown(user); user.expect("Aufwärmsatz 1 läuft"); shrink(user)
        see(user, "Kniebeuge, Aufwärmsatz 1 läuft", step: "Aufwärmsatz 1 abhaken", "riesig-kraftleiste-satz")
        press(user)
        see(user, "Pause, danach Kniebeuge, Aufwärmsatz 2", step: "Aufwärmsatz 2 starten", "riesig-kraftleiste-pause")
        open(user)
        user.tap("Training ändern"); user.tap("Training pausieren"); user.expect("Weiter trainieren"); user.settle(); shrink(user)
        see(user, "Ganzkörper A, pausiert", step: "Weiter trainieren", "riesig-kraftleiste-angehalten")
    }

    // MARK: Hilfen

    private func begin(_ routine: String? = "Ganzkörper A", options: [String] = []) -> Bediener {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch"] + options)
        user.startTraining(routine)
        user.expect("Training ändern"); user.settle()
        return user
    }
    /// Ein freies Training in leeren eigenen Daten, schon verkleinert.
    @discardableResult private func beginOwn() -> Bediener {
        let user = Bediener("training", options: ["-frisch"] + Self.own)
        user.startTraining(nil); user.expect("Womit fängst du an?"); user.settle()
        shrink(user); user.open(tab: "Übersicht"); user.settle()
        return user
    }

    private func bar(_ user: Bediener) -> XCUIElement { user.app.buttons["training-klein"].firstMatch }
    private func step(_ user: Bediener) -> XCUIElement { user.app.buttons["training-klein-schritt"].firstMatch }
    private func orb(_ user: Bediener) -> XCUIElement { user.app.buttons["Frag Lichtstand etwas"].firstMatch }

    private func shrink(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Training verkleinern", file: file, line: line)
        XCTAssertTrue(bar(user).waitForExistence(timeout: 10), "Das Training ist nicht als Leiste da", file: file, line: line)
        XCTAssertTrue(user.element("Training ändern").waitForNonExistence(timeout: 10), "Das Training liegt noch über der App", file: file, line: line)
        user.settle()
        // Gegenprobe zu `grown`: Offen da ist sie zu bedienen.
        XCTAssertTrue(user.isReachable(bar(user)), "Die kleine Leiste ist nicht zu bedienen", file: file, line: line)
    }
    private func open(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(bar(user), file: file, line: line) { user.element("Training ändern").waitForExistence(timeout: 10) }
        grown(user, file: file, line: line)
    }
    private func grown(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.expect("Training ändern", timeout: 10, file: file, line: line)
        // Im Baum steht sie weiter, das Blatt liegt darüber und sperrt sie.
        user.settle()
        let end = Date(timeIntervalSinceNow: 8)
        while user.isReachable(bar(user)) || user.isReachable(step(user)), Date() < end { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertFalse(user.isReachable(bar(user)) || user.isReachable(step(user)), "Die kleine Leiste ist unter dem offenen Training noch zu bedienen", file: file, line: line)
    }
    private func press(_ user: Bediener) { user.tap(step(user)) }
    /// Jemand tippt die Mitteilung zu einer Änderung an und schließt deren Blatt wieder. Vom Training bleibt die Leiste.
    private func interrupt(_ user: Bediener, picture: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        Bediener.call("lichtstand.aenderung.getippt")
        XCTAssertTrue(user.sheetTitle("Änderungen").waitForExistence(timeout: 15), "Über dem Training kommt das Blatt der Mitteilung nicht", file: file, line: line)
        XCTAssertTrue(user.element("Training ändern").waitForNonExistence(timeout: 8), "Unter dem Blatt liegt das Training noch offen", file: file, line: line)
        user.settle()
        if let picture { user.photograph(picture, in: self) }
        user.tap("Schließen")
        XCTAssertTrue(user.sheetTitle("Änderungen").waitForNonExistence(timeout: 8), "Das Blatt der Mitteilung bleibt offen", file: file, line: line)
        user.settle()
    }
    /// Aus dem laufenden Training in die Auswahl und dort zu „Eigene Übung“.
    private func openOwnExercise(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Training ändern", file: file, line: line); user.tap("Übung hinzufügen", file: file, line: line)
        XCTAssertTrue(user.sheetTitle("Übungen").waitForExistence(timeout: 10), file: file, line: line); user.settle()
        user.tap("Eigene Übung anlegen", file: file, line: line)
        XCTAssertTrue(user.sheetTitle("Eigene Übung").waitForExistence(timeout: 10), file: file, line: line); user.settle()
    }
    /// Das X von „Eigene Übung“, dahinter hat die Auswahl auch eines.
    private func close(_ user: Bediener) -> XCUIElement { user.app.navigationBars["Eigene Übung"].buttons["Abbrechen"].firstMatch }
    /// „Fertig“ mit offenen Sätzen, bis zur Frage nach der Anstrengung.
    private func end(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Fertig", file: file, line: line)
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8), "Die Rückfrage fehlt", file: file, line: line); user.settle()
        user.tap(question.buttons["Beenden und sichern"], file: file, line: line) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }
        user.settle()
    }
    private func reflection(_ user: Bediener) -> XCUIElement {
        user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN {49, 52}", "Rückblick")).firstMatch
    }

    private func says(_ user: Bediener, _ text: String, timeout: TimeInterval = 15, file: StaticString = #filePath, line: UInt = #line) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", text), object: bar(user))
        XCTAssertEqual(XCTWaiter().wait(for: [shown], timeout: timeout), .completed, "Die Leiste sagt nicht „\(text)“, sondern „\(bar(user).exists ? bar(user).value as? String ?? "" : "nichts")“", file: file, line: line)
    }
    private func see(_ user: Bediener, _ text: String, step name: String?, _ picture: String, file: StaticString = #filePath, line: UInt = #line) {
        says(user, text, file: file, line: line)
        if let name { XCTAssertEqual(step(user).label, name, "Der Knopf passt nicht zum Zustand", file: file, line: line) }
        else { XCTAssertFalse(step(user).exists, "Ein Knopf steht da, der nichts startet", file: file, line: line) }
        user.settle(); user.photograph(picture, in: self)
        for target in [orb(user), bar(user)] + (name == nil ? [] : [step(user)]) {
            XCTAssertTrue(target.frame.width >= 43.5 && target.frame.height >= 43.5, "„\(target.label)“ ist zu klein: \(target.frame)", file: file, line: line)
        }
    }
    private func gone(_ user: Bediener, _ when: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(bar(user).waitForNonExistence(timeout: 10), "Das Training steht noch da, \(when)", file: file, line: line)
    }
}
