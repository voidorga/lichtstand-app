import XCTest

/// Das laufende Krafttraining, Schritt für Schritt bedient. Eine Pause endet hier nur auf Zuruf (`-meldung-steht`), keine Prüfung hängt an Sekunden.
@MainActor
final class KraftTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    override func setUp() { continueAfterFailure = false }

    /// Öffnet „Ganzkörper A“: zwei Aufwärmsätze und drei Arbeitssätze Kniebeuge zuerst, am Ende eine Halteübung.
    private func begin(_ routine: String? = "Ganzkörper A", options: [String] = []) -> Bediener {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch"] + options)
        user.startTraining(routine)
        user.expect("Training ändern"); user.settle()
        return user
    }

    /// Immer erst Play, dann Haken, in der Zeile und in der Leiste. Danach läuft die Pause, bis sie endet oder der nächste Satz beginnt.
    func testErstPlayDannHaken() {
        let user = begin()
        XCTAssertFalse(user.element("abhaken", in: .button).exists, "Ein Satz lässt sich ohne Play abhaken")
        user.photograph("kraft-bereit", pages: 2, in: self)
        rollUp(to: "Aufwärmsatz 1 starten", user)
        see(small: user, "bereit")

        user.tap("Aufwärmsatz 1 starten")
        user.expect("Aufwärmsatz 1 abhaken")
        user.expect("Aufwärmsatz 1 läuft")
        XCTAssertFalse(user.element("Pause läuft").exists, "Neben dem Satz läuft eine Pause")
        user.settle(); user.photograph("kraft-satz", in: self); see(small: user, "im Satz")

        user.tap("Satz abhaken")
        user.expect("Pause läuft"); user.expect("Aufwärmsatz 1 wieder öffnen")
        user.settle(); user.photograph("kraft-pause", in: self); see(small: user, "in der Pause")

        // Jeder Tipp ändert 15 Sekunden. Auch auf einem langsamen Rechner vergeht dazwischen keine Minute.
        let before = remaining(user)
        for _ in 0..<5 { user.tap("15 Sekunden länger") }
        XCTAssertGreaterThan(remaining(user), before, "+15 verlängert die Pause nicht")
        let longer = remaining(user)
        user.tap("15 Sekunden kürzer")
        XCTAssertLessThanOrEqual(remaining(user), longer - 15, "−15 verkürzt die Pause nicht")

        Bediener.release(.meldung)
        XCTAssertTrue(user.element("Pause läuft").waitForNonExistence(timeout: 10), "Die Pause bleibt nach ihrem Ende stehen")
        XCTAssertFalse(user.element("15 Sekunden länger").exists, "−15 und +15 stehen auch ohne Pause da")

        // Der nächste Satz beginnt, die Pause davor steht mit ihrer wirklichen Dauer da.
        user.tap("Nächsten Satz starten")
        user.expect("Aufwärmsatz 2 läuft"); user.settle()
        user.photograph("kraft-zweiter-satz", in: self)

        // Ein falscher Haken lässt sich zurücknehmen.
        user.tap("Aufwärmsatz 1 wieder öffnen")
        user.expect("Aufwärmsatz 1 starten")
    }

    /// Nach Play steht an derselben Stelle der Haken. Der zweite Tipp eines Doppeltipps zählt nicht, der nächste gewollte schon.
    func testDoppeltippZaehltEinmal() {
        let user = begin()
        func twice(_ name: String, then expected: String, file: StaticString = #filePath, line: UInt = #line) {
            let target = user.app.buttons[name].firstMatch
            XCTAssertTrue(target.isThere(within: 8), "„\(name)“ fehlt", file: file, line: line)
            target.doubleTap(); Thread.sleep(forTimeInterval: 3)
            XCTAssertTrue(user.element(expected).exists, "Nach dem Doppeltipp auf „\(name)“ fehlt „\(expected)“", file: file, line: line)
        }
        twice("Aufwärmsatz 1 starten", then: "Aufwärmsatz 1 läuft")
        twice("Aufwärmsatz 1 abhaken", then: "Aufwärmsatz 1 wieder öffnen")
        user.expect("Pause läuft")
        twice("Nächsten Satz starten", then: "Aufwärmsatz 2 läuft")
        twice("Satz abhaken", then: "Aufwärmsatz 2 wieder öffnen")
        user.expect("Pause läuft"); user.expect("Satz 1 starten")
        // Angehalten steht dort, wo danach die Leiste ist, „Weiter trainieren“.
        user.tap("Training ändern"); user.tap("Training pausieren"); user.expect("Weiter trainieren"); user.settle()
        twice("Weiter trainieren", then: "Pause läuft")
        user.photograph("kraft-doppeltipp", in: self)
    }

    /// An einem erledigten Satz lassen sich die Wiederholungen ändern, aber nicht mehr auf Dauer umschalten. Das träfe sonst still die offenen danach.
    func testErledigtenSatzNichtUmschalten() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        user.type("7", into: field("Aufwärmsatz 1, Wiederholungen", user)); user.settle()
        XCTAssertTrue(user.app.buttons["Weiter"].exists, "Die Leiste über der Tastatur fehlt")
        XCTAssertFalse(user.app.buttons["Dauer"].exists, "Ein erledigter Satz lässt sich auf Dauer umschalten")
        user.photograph("kraft-tastatur-erledigt", in: self); see(small: user, "über der Tastatur bei einem erledigten Satz")
        closeKeyboard(user)
        XCTAssertTrue(field("Aufwärmsatz 2, Wiederholungen", user).exists, "Der offene Satz danach zählt nach Zeit")
    }

    /// Die Pause endet, sobald danach nichts mehr offen ist. Sonst stünde Play da und täte nichts.
    func testLetzteOffeneSaetzeLoeschen() {
        let user = begin(nil)
        guard let recent = user.front(user.app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ AND label != %@", " hinzufügen", "Übung hinzufügen"))) else { return XCTFail("„Zuletzt benutzt“ ist leer") }
        user.tap(recent) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        // Nur Zeilen von Sätzen: Kacheln der Seite dahinter enden auch auf „ starten“, und der Knopf der verdeckten kleinen Leiste heißt wie die Zeile.
        let open = user.app.buttons.matching(NSPredicate(format: "label MATCHES %@ AND identifier != %@", "(Satz|.*satz) [0-9]+ starten", "training-klein-schritt"))
        for _ in 0..<8 where open.count > 0 {
            let before = open.count, name = String(open.firstMatch.label.dropLast(" starten".count))
            guard let number = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ", "))) else { return XCTFail("Die Nummer von „\(name)“ fehlt") }
            user.tap(number) { user.sheetTitle(name).waitForExistence(timeout: 8) }
            user.settle(); user.tap("Satz löschen")
            XCTAssertTrue(user.sheetTitle(name).waitForNonExistence(timeout: 8)); user.settle()
            XCTAssertEqual(open.count, before - 1, "„\(name)“ steht noch da")
        }
        XCTAssertFalse(user.element("Pause läuft").exists, "Die Pause läuft weiter, obwohl nichts mehr offen ist")
        user.expect("Alle Sätze erledigt"); user.photograph("kraft-nichts-mehr-offen", in: self)
        user.tap("Zum Abschluss"); user.expect("Training sichern")
    }

    func testPauseAendern() {
        let user = begin()
        user.tap("Pause nach Aufwärmsatz 1")
        XCTAssertTrue(user.sheetTitle("Pause nach Aufwärmsatz 1").waitForExistence(timeout: 8), "Das Blatt für die Pause fehlt")
        user.settle(); user.photograph("kraft-pausenblatt", in: self); see(small: user, "im Blatt für die Pause")
        choose("1 Minute", user)
        user.tap("15 Sekunden länger"); user.tap("15 Sekunden kürzer")
        apply("Pause nach Aufwärmsatz 1", user)
        XCTAssertTrue(waitFor(user.element("Pause nach Aufwärmsatz 1", in: .button), value: "1 Minute"), "Die eigene Pause steht nicht in der Zeile")

        // Für alle Sätze: Dann steht der Wert auch an der Uhr der Übung.
        user.tap("Pause nach Aufwärmsatz 1")
        XCTAssertTrue(user.sheetTitle("Pause nach Aufwärmsatz 1").waitForExistence(timeout: 8)); user.settle()
        user.toggle("Für alle Sätze übernehmen"); choose("2 Minuten", user)
        apply("Pause nach Aufwärmsatz 1", user)
        XCTAssertTrue(waitFor(user.element("Pause bei Kniebeuge", in: .button), value: "2 Minuten"), "Die Pause gilt nicht für die ganze Übung")

        // „Ohne Pause“ an der Uhr schaltet die Pause der ganzen Übung aus.
        let rests = count("Pause nach Aufwärmsatz 1", user)
        user.tap("Pause bei Kniebeuge")
        XCTAssertTrue(user.sheetTitle("Pause nach jedem Satz").waitForExistence(timeout: 8)); user.settle()
        user.tap("Ohne Pause")
        XCTAssertTrue(waitFor(user.element("Pause bei Kniebeuge", in: .button), value: "Aus"), "Die Uhr bleibt an")
        XCTAssertTrue(user.sheetTitle("Pause nach jedem Satz").waitForNonExistence(timeout: 8)); user.settle()
        // Die übrigen Übungen behalten ihre Pause.
        XCTAssertEqual(count("Pause nach Aufwärmsatz 1", user), rests - 1, "Die ausgeschaltete Pause steht noch da")
        user.photograph("kraft-ohne-pause", in: self)
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Als Nächstes Kniebeuge")
        XCTAssertFalse(user.element("Pause läuft").exists, "Trotz ausgeschalteter Uhr läuft eine Pause")
    }

    /// Ein Tipp auf die Leiste rollt zurück zum Satz. Der nächste Satz beendet die laufende Pause.
    func testLeisteZeigtDenSatz() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Pause läuft")
        for _ in 0..<3 { user.app.swipeUp(velocity: .fast) }
        XCTAssertFalse(user.isReachable(user.element("Pause läuft")), "Die Seite rollt nicht")
        let bar = user.app.buttons["trainingsleiste"].firstMatch
        user.tap(bar) { XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == 1"), object: user.element("Aufwärmsatz 2 starten", in: .button))], timeout: 15) == .completed }
        user.settle(); user.photograph("kraft-zum-satz", in: self)
        user.tap("Nächsten Satz starten")
        XCTAssertTrue(user.element("Pause läuft").waitForNonExistence(timeout: 8), "Neben dem nächsten Satz läuft die Pause weiter")
        user.expect("Aufwärmsatz 2 läuft")
    }

    /// Am Kopf lässt sich die Seite herunterziehen, wie jedes Blatt. Ein kurzer Zug federt zurück, nach einem langen steht das Training als kleine Leiste da.
    func testHerunterziehen() {
        let user = begin()
        user.drag(from: 0.115, to: 0.2, x: 0.3); user.settle()
        XCTAssertTrue(user.isReachable(user.element("Training ändern", in: .button)), "Ein kurzer Zug schließt das Training")
        user.photograph("kraft-zurueckgefedert", in: self)
        user.drag(from: 0.115, to: 0.6, x: 0.3)
        XCTAssertTrue(small(user).waitForExistence(timeout: 10), "Das Training ist nicht als Leiste da"); user.settle(); user.photograph("kraft-heruntergezogen", in: self)
        continueTraining(user)
    }

    /// Ein vor dem Verkleinern geändertes Gewicht füllt auch danach noch die folgenden gleichen Sätze.
    func testAusfuellenNachDemVerkleinern() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.tap("Nächsten Satz starten"); user.tap("Satz abhaken")
        user.type("162,5", into: field("Satz 1, Gewicht in Kilogramm", user))
        user.tap(user.app.buttons["Weiter"]) { user.app.buttons["Dauer"].waitForExistence(timeout: 8) }
        closeKeyboard(user)
        user.tap("Training verkleinern"); continueTraining(user)
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken")
        XCTAssertTrue(waitFor(field("Satz 2, Gewicht in Kilogramm", user), value: "162,5"), "Der nächste gleiche Satz ist nach dem Weitermachen nicht ausgefüllt")
    }

    func testRueckblickUndNotizen() {
        let user = begin()
        write("Es lief rund", in: "Rückblick", button: "Rückblick hinzufügen", sheet: "Rückblick", picture: "kraft-rueckblick", user)
        write("Bank 3", in: "Notiz zum Training", button: "Notiz zum Training hinzufügen", sheet: "Notiz", picture: "kraft-notiz", user)
        write("Gurt an", in: "Notiz zur Übung", button: "Notiz zu Kniebeuge hinzufügen", sheet: "Notiz", picture: "kraft-notiz-uebung", user)
        for text in ["Es lief rund", "Bank 3", "Gurt an"] {
            XCTAssertTrue(user.app.buttons.matching(NSPredicate(format: "value == %@", text)).firstMatch.waitForExistence(timeout: 8), "„\(text)“ steht nicht auf der Seite")
        }
        user.settle(); user.photograph("kraft-notizen", in: self); see(small: user, "mit Notizen")
        // Nach dem Verkleinern und Weitermachen ist alles noch da.
        user.tap("Training verkleinern"); continueTraining(user)
        XCTAssertTrue(user.app.buttons.matching(NSPredicate(format: "value == %@", "Es lief rund")).firstMatch.waitForExistence(timeout: 8), "Der Rückblick ist nach dem Weitermachen weg")
    }

    func testSatzarten() {
        let user = begin()
        user.tap("Satz 1, Arbeitssatz")
        XCTAssertTrue(user.sheetTitle("Satz 1").waitForExistence(timeout: 8), "Das Blatt für die Satzart fehlt")
        user.settle(); user.photograph("kraft-satzarten", in: self); see(small: user, "bei den Satzarten")
        user.tap("Abkühlen")
        user.expect("Abkühlsatz 1 starten")
        XCTAssertTrue(user.sheetTitle("Satz 1").waitForNonExistence(timeout: 8)); user.settle()
        user.photograph("kraft-abkuehlen", in: self)
        let before = count("Satz 2, Arbeitssatz", user)
        user.tap("Satz 1, Arbeitssatz")
        XCTAssertTrue(user.sheetTitle("Satz 1").waitForExistence(timeout: 8)); user.settle()
        user.tap("Satz löschen")
        XCTAssertTrue(user.sheetTitle("Satz 1").waitForNonExistence(timeout: 8))
        XCTAssertEqual(count("Satz 2, Arbeitssatz", user), before - 1, "Der gelöschte Satz steht noch da")
    }

    /// Nach Zeit läuft die Vorgabe herunter, am Ende steht die gehaltene Zeit da.
    func testHalteuebung() {
        let user = begin()
        let starts = user.app.buttons.matching(NSPredicate(format: "label == %@", "Satz 1 starten"))
        guard let hold = starts.allElementsBoundByIndex.last, user.reach(hold) else { return XCTFail("Die Halteübung am Ende fehlt") }
        user.tap(hold) { user.element("Zählt herunter").waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-halten", in: self)
        user.tap("Satz abhaken")
        XCTAssertTrue(user.element("Zählt herunter").waitForNonExistence(timeout: 8), "Der Satz läuft weiter")
        user.settle(); user.photograph("kraft-gehalten", in: self)
    }

    /// Am Griff rechts verschieben. Gilt erst mit „Fertig“.
    func testReihenfolge() {
        let user = begin()
        user.tap("Training ändern"); user.tap("Reihenfolge ändern")
        XCTAssertTrue(user.sheetTitle("Reihenfolge").waitForExistence(timeout: 8)); user.settle()
        user.photograph("kraft-reihenfolge", in: self)
        let rows = ["Kniebeuge", "Vorgebeugtes Rudern"].map { user.app.cells.containing(NSPredicate(format: "label CONTAINS %@", $0)).firstMatch.frame }
        user.drag(from: rows[0].midY / user.app.frame.height, to: rows[1].midY / user.app.frame.height, x: 0.86, velocity: .slow)
        user.settle(); user.photograph("kraft-verschoben", in: self)
        guard let done = user.front(user.app.buttons.matching(identifier: "Fertig")) else { return XCTFail("„Fertig“ fehlt im Blatt") }
        user.tap(done) { user.sheetTitle("Reihenfolge").waitForNonExistence(timeout: 8) }
        user.settle()
        let places = ["Pause bei Bankdrücken", "Pause bei Kniebeuge"].map { user.element($0, in: .button).frame.minY }
        XCTAssertLessThan(places[0], places[1], "Die Kniebeuge steht noch vorn")
    }

    /// Zwei Übungen werden zum Supersatz, drei zum Zirkel. Nach dem ersten Satz geht es ohne Pause bei der nächsten weiter.
    func testSupersatzUndZirkel() {
        let user = begin()
        let link = user.app.buttons.matching(NSPredicate(format: "label == %@", "Zu Supersatz verbinden"))
        guard let first = user.front(link) else { return XCTFail("Die Kette zwischen den Übungen fehlt") }
        user.settle(); user.photograph("kraft-kette", in: self)
        user.tap(first) { user.element("Supersatz lösen").waitForExistence(timeout: 8) }
        user.expect("Supersatz · Runde 1 von 5")
        user.settle(); user.photograph("kraft-supersatz", in: self)
        guard let second = user.front(link) else { return XCTFail("Hinter der zweiten Übung fehlt die Kette") }
        user.tap(second) { user.element("Zirkel · Runde 1 von 5").waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-zirkel", in: self)
        rollUp(to: "Aufwärmsatz 1 starten", user)
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Ohne Pause weiter: Bankdrücken")
        XCTAssertFalse(user.element("Pause läuft").exists, "Mitten im Zirkel läuft eine Pause")
        user.settle(); user.photograph("kraft-partner", in: self)
    }

    func testPausierenUndUeberspringen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        user.tap("Training ändern"); user.settle(); user.photograph("kraft-menue", in: self)
        user.tap("Training pausieren")
        user.expect("Weiter trainieren"); user.expect("Training beenden"); user.expect("Pause angehalten")
        XCTAssertFalse(user.element("15 Sekunden länger").exists, "Angehalten lässt sich die Pause ändern")
        XCTAssertFalse(user.element("Aufwärmsatz 2 starten", in: .button).isEnabled, "Angehalten lässt sich ein Satz starten")
        let still = user.element("Dauer, pausiert"), value = still.value as? String
        user.settle(); user.settle()
        XCTAssertEqual(still.value as? String, value, "Die Uhr läuft weiter, obwohl das Training angehalten ist")
        user.photograph("kraft-pausiert", in: self)
        user.tap("Weiter trainieren")
        XCTAssertTrue(user.element("Dauer, pausiert").waitForNonExistence(timeout: 8))
        user.expect("Pause läuft")

        user.tap("Optionen für Kniebeuge"); user.settle(); user.photograph("kraft-uebung-menue", in: self)
        user.tap("Übung überspringen")
        user.expect("Bankdrücken, Aufwärmsatz 1")
    }

    /// Ein geänderter Satz füllt die folgenden gleichen. Fehlen die Wiederholungen, bleibt der Satz offen, und das Feld ist bereit.
    func testTippenUndAusfuellen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.tap("Nächsten Satz starten"); user.tap("Satz abhaken")
        user.tap("Nächsten Satz starten"); user.expect("Satz 1 läuft")
        let weight = field("Satz 1, Gewicht in Kilogramm", user)
        // Schwerer als je zuvor in den Beispieldaten.
        user.type("162,5", into: weight)
        user.settle(); user.photograph("kraft-tastatur", in: self); see(small: user, "über der Tastatur")
        XCTAssertFalse(user.app.buttons["trainingsleiste"].exists, "Die Leiste nimmt beim Tippen Platz weg")
        XCTAssertTrue(user.app.buttons["Scheiben berechnen"].exists, "An der Langhantel fehlt der Scheibenrechner")
        user.tap("2,5 mehr"); user.tap("2,5 weniger")
        // „Weiter“ führt zu den Wiederholungen, danach geht die Tastatur zu.
        user.tap(user.app.buttons["Weiter"]) { user.app.buttons["Dauer"].waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-tastatur-wiederholungen", in: self)
        closeKeyboard(user)
        XCTAssertEqual(weight.value as? String, "162,5")
        user.tap("Satz abhaken")
        XCTAssertTrue(user.app.buttons["Satz 1 wieder öffnen"].firstMatch.waitForExistence(timeout: 8), "Der Satz ist nicht abgehakt")
        user.photograph("kraft-ausgefuellt", in: self)
        XCTAssertTrue(waitFor(field("Satz 2, Gewicht in Kilogramm", user), value: "162,5"), "Der nächste gleiche Satz ist nicht ausgefüllt")

        user.tap("Nächsten Satz starten"); user.expect("Satz 2 läuft"); user.expect("Neuer Rekord")
        user.settle(); user.photograph("kraft-rekord", in: self)
        let reps = field("Satz 2, Wiederholungen", user)
        user.type(XCUIKeyboardKey.delete.rawValue, into: reps)
        closeKeyboard(user)
        user.tap("Satz abhaken")
        user.expect("Trag zuerst die Wiederholungen ein.")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 8), "Das fehlende Feld öffnet sich nicht")
        user.settle(); user.photograph("kraft-wiederholungen-fehlen", in: self)

        // Von Wiederholungen zu Dauer und zurück.
        user.tap(user.app.buttons["Dauer"]) { field("Satz 2, Sekunden", user).waitForExistence(timeout: 8) }
        XCTAssertEqual(field("Satz 2, Sekunden", user).value as? String, "30")
        user.settle(); user.photograph("kraft-dauer", in: self)
        user.tap(user.app.buttons["Wiederholungen"]) { field("Satz 2, Wiederholungen", user).waitForExistence(timeout: 8) }
        closeKeyboard(user)
    }

    /// Den Schalter für den Puls gibt es nur mit einer Quelle, hier der gedachten.
    func testEinstellungen() {
        let user = begin(options: ["-puls"])
        user.tap("Training ändern"); user.tap("Einstellungen")
        XCTAssertTrue(user.sheetTitle("Einstellungen").waitForExistence(timeout: 8))
        user.settle(); user.photograph("kraft-einstellungen", in: self); see(small: user, "in den Einstellungen")
        for name in ["Sätze automatisch ausfüllen", "Ton am Pausenende", "Puls auf dem Sperrbildschirm"] {
            let control = user.element(name, in: .switch)
            XCTAssertEqual(control.value as? String, "1", "\(name) ist am Anfang aus")
            user.toggle(name, turnsOff: true)
        }
        user.tap("Standard-Pause")
        XCTAssertTrue(user.sheetTitle("Standard-Pause").waitForExistence(timeout: 8)); user.settle()
        choose("1 Minute, 30 Sekunden", user); apply("Standard-Pause", user)
        XCTAssertTrue(waitFor(user.element("Standard-Pause", in: .button), value: "1 Minute, 30 Sekunden"))
    }

    /// Dynamic Island: Haken, −15, +15 und Play wirken ohne die App auf dasselbe Training, und nach dem Verwerfen ist sie weg.
    /// Den Sperrbildschirm kann ein Bedientest nicht öffnen, dort stehen dieselben Ansichten (`testLiveAktivitaet`).
    func testInsel() {
        let user = begin(options: ["-puls"])
        // Das kleine iPhone hat keine Insel.
        guard user.app.frame.height > 800 else { return }
        user.tap("Aufwärmsatz 1 starten"); user.expect("Satz abhaken"); user.settle()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func picture(_ name: String) {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name; shot.lifetime = .keepAlways; add(shot)
        }
        func openIsland() { system.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.035)).press(forDuration: 1.5) }
        func press(_ name: String, until next: String) {
            let button = system.buttons[name].firstMatch
            guard button.isThere(within: 10) else { picture("insel-fehlt"); return XCTFail("„\(name)“ fehlt in der Insel") }
            user.tapOutside(button)
            // Das Bild sagt, ob die Insel zu ist, noch lädt oder etwas anderes zeigt.
            guard system.buttons[next].firstMatch.waitForExistence(timeout: 20) else { picture("insel-danach"); return XCTFail("Nach „\(name)“ steht „\(next)“ nicht in der Insel") }
            guard name != next else { return }
            // iOS blendet über und kennt solange beide Knöpfe. Das Bild danach zeigte sonst noch den alten Zustand (Lauf 52962334306).
            guard button.waitForNonExistence(timeout: 30) else {
                picture("insel-alter-stand")
                return XCTFail("„\(next)“ ist da, aber „\(name)“ steht nach 30 Sekunden immer noch in der Insel. Die App hat den neuen Stand geschickt, iOS zeichnet noch")
            }
            user.settle()
        }
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(user.app.wait(for: .runningBackground, timeout: 10) || user.app.state == .runningBackgroundSuspended, "Die App liegt nicht im Hintergrund")
        user.settle(); picture("insel-kompakt-satz")
        openIsland()
        XCTAssertTrue(system.buttons["Fertig"].firstMatch.waitForExistence(timeout: 10), "Die Insel geht nicht auf"); picture("insel-satz")
        // Unter dem Knopf bleibt Rand: Die Insel beginnt höchstens 14 Punkt unter der Kante und endet nach 160.
        XCTAssertLessThanOrEqual(system.buttons["Fertig"].firstMatch.frame.maxY, 14 + 160 - 8, "Der Knopf wird unten abgeschnitten")
        press("Fertig", until: "15 Sekunden länger"); picture("insel-pause")

        // Das Ende der Pause, abgelesen in der App. Es liegt zwischen den beiden Zeitpunkten, egal wie lange das Ablesen dauert.
        func restEnd() -> ClosedRange<Date> {
            let before = Date(), left = TimeInterval(remaining(user))
            XCTAssertGreaterThan(left, 0, "Die Pause läuft nicht mehr")
            return before.addingTimeInterval(left - 1)...Date().addingTimeInterval(left + 1)
        }
        func shift(_ name: String, small: String? = nil) {
            XCUIDevice.shared.press(.home); user.settle()
            if let small {
                // Das Bild soll die gezeichnete Insel zeigen, nicht iOS beim Zeichnen. Nur Warten, geprüft wird mit dem Knopf und der Pause danach.
                let opened = Date(), isDrawn = system.activityIndicators.firstMatch.waitForNonExistence(timeout: 20)
                let seconds = String(format: "%.1f", Date().timeIntervalSince(opened))
                XCTContext.runActivity(named: "INSEL \(isDrawn ? "ohne Ladekringel" : "lädt noch") nach \(seconds) s") { _ in }
                XCTAssertFalse(system.buttons[name].firstMatch.exists, "Die Insel ist schon offen, das Bild zeigte nicht die kleine"); picture(small)
            }
            openIsland()
            press(name, until: name); user.settle()
            user.app.activate(); user.expect("Pause läuft"); user.settle()
        }
        user.app.activate(); user.expect("Pause läuft"); user.settle()
        // Reserve, damit die Pause auf einem langsamen Mac nicht mittendrin endet.
        for _ in 0..<8 { user.tap("15 Sekunden länger") }
        let first = restEnd()
        // Den ablaufenden Ring zeichnet nur iOS selbst, im Prüfbild der App steht an seiner Stelle ein Verbotszeichen.
        shift("15 Sekunden länger", small: "insel-kompakt-pause")
        let later = restEnd()
        XCTAssertGreaterThan(later.lowerBound, first.lowerBound.addingTimeInterval(7), "+15 in der Insel verlängert die Pause nicht")
        shift("15 Sekunden kürzer")
        XCTAssertLessThan(restEnd().upperBound, later.upperBound.addingTimeInterval(-7), "−15 in der Insel verkürzt die Pause nicht")

        XCUIDevice.shared.press(.home); user.settle(); openIsland()
        press("Satz starten", until: "Fertig"); picture("insel-zweiter-satz")

        user.app.activate()
        user.expect("Aufwärmsatz 2 läuft"); user.expect("Aufwärmsatz 1 wieder öffnen"); user.settle()
        // Einmal war „Training verwerfen“ hier verdeckt (Lauf 52962334306). Deshalb einzeln: Geht das Menü auf, bleibt es offen, während Uhr und Puls weiterlaufen, und liegt der Eintrag frei?
        let entry = user.element("Training verwerfen", in: .button), discard = user.app.alerts["Training verwerfen?"]
        user.tap(user.app.buttons["Training ändern"].firstMatch) { entry.waitForExistence(timeout: 10) }
        if entry.waitForNonExistence(timeout: 4) { picture("insel-menue-zu"); return XCTFail("Das offene Menü geht nach der Rückkehr aus der Insel von selbst zu") }
        guard user.isReachable(entry) else { picture("insel-menue-verdeckt"); return XCTFail("Das Menü ist offen, aber „Training verwerfen“ liegt nicht frei: \(entry.frame)") }
        user.tap(entry) { discard.waitForExistence(timeout: 8) }; user.settle()
        user.tap(discard.buttons["Verwerfen"]) { discard.waitForNonExistence(timeout: 8) }
        XCUIDevice.shared.press(.home); user.settle(); picture("insel-weg")
        openIsland()
        XCTAssertFalse(system.buttons["Fertig"].firstMatch.waitForExistence(timeout: 3), "Nach dem Verwerfen steht das Training noch in der Insel")
        user.app.activate()
    }

    /// Tauschen, entfernen mit Rückfrage und verwerfen.
    func testTauschenEntfernenVerwerfen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        // Von der ersten Rückfrage zur zweiten und wieder zurück, dann von der zweiten zum Abschluss.
        let question = user.app.alerts["Training beenden?"], discard = user.app.alerts["Training verwerfen?"]
        func askTwice() {
            user.tap("Fertig")
            XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
            user.tap(question.buttons["Training verwerfen"]) { discard.waitForExistence(timeout: 8) }
            XCTAssertFalse(question.exists, "Beide Rückfragen stehen da"); user.settle()
        }
        askTwice()
        user.tap(discard.buttons["Abbrechen"]) { discard.waitForNonExistence(timeout: 8) }
        user.expect("Pause läuft")
        askTwice()
        user.tap(discard.buttons["Lieber sichern"]) { user.element("Training sichern", in: .button).waitForExistence(timeout: 8) }
        user.settle(); user.tap("Zurück zum Training"); user.expect("Pause läuft"); user.settle()
        user.tap("Optionen für Kniebeuge"); user.tap("Übung entfernen")
        let alert = user.app.alerts["Übung entfernen?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 8), "Erledigte Sätze verschwinden ohne Rückfrage")
        user.settle(); user.photograph("kraft-entfernen", in: self)
        user.tap(alert.buttons["Abbrechen"]) { alert.waitForNonExistence(timeout: 8) }
        user.tap("Optionen für Kniebeuge"); user.tap("Übung tauschen")
        XCTAssertTrue(user.sheetTitle("Übung tauschen").waitForExistence(timeout: 10)); user.settle()
        user.tap("Abbrechen"); XCTAssertTrue(user.sheetTitle("Übung tauschen").waitForNonExistence(timeout: 8))
        user.tap("Training ändern"); user.tap("Training verwerfen")
        XCTAssertTrue(discard.waitForExistence(timeout: 8)); user.settle()
        user.photograph("kraft-verwerfen", in: self)
        XCTAssertTrue(discard.staticTexts["Dein erledigter Satz wird gelöscht. Das lässt sich nicht zurücknehmen."].exists && discard.buttons["Lieber sichern"].exists, "Die Rückfrage nennt nicht, was verloren geht")
        user.tap(discard.buttons["Verwerfen"]) { user.element("Training ändern").waitForNonExistence(timeout: 10) }
        XCTAssertTrue(small(user).waitForNonExistence(timeout: 8), "Das verworfene Training steht noch da")
    }

    func testFreiesTraining() {
        let user = begin(nil)
        user.expect("Womit fängst du an?")
        XCTAssertFalse(user.app.buttons["trainingsleiste"].exists, "Ohne Sätze steht eine Leiste da, die nichts startet")
        user.photograph("kraft-leer", in: self); see(small: user, "ohne Übung")
        // Ohne erledigten Satz gibt es nichts zu sichern.
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        XCTAssertFalse(question.buttons["Beenden und sichern"].exists, "Ein leeres Training lässt sich sichern")
        user.tap(question.buttons["Abbrechen"]) { question.waitForNonExistence(timeout: 8) }
        // Eine zuletzt benutzte Übung kommt mit einem Tipp dazu, mit den Werten vom letzten Mal.
        guard let recent = user.front(user.app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ AND label != %@", " hinzufügen", "Übung hinzufügen"))) else { return XCTFail("„Zuletzt benutzt“ ist leer") }
        user.tap(recent) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
        user.expect("Letztes Mal"); user.settle(); user.photograph("kraft-erste-uebung", in: self)
    }

    /// In größter Schrift bleibt alles erreichbar, in jedem Zustand.
    func testGrosseSchrift() {
        let user = begin(options: Self.large)
        user.photograph("riesig-kraft-bereit", pages: 5, in: self)
        rollUp(to: "Aufwärmsatz 1 starten", user)
        see(small: user, "in größter Schrift")
        user.tap("Nächsten Satz starten"); user.expect("Satz abhaken"); user.settle()
        user.photograph("riesig-kraft-satz", in: self)
        user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.photograph("riesig-kraft-pause", pages: 2, in: self); see(small: user, "in größter Schrift in der Pause")
        user.tap("Training ändern"); user.tap("Einstellungen"); user.settle()
        user.photograph("riesig-kraft-einstellungen", pages: 2, in: self)
        XCTAssertFalse(user.element("Puls auf dem Sperrbildschirm", in: .switch).exists, "Der Schalter steht ohne Quelle da und täte nichts")
        user.tap("Standard-Pause"); XCTAssertTrue(user.sheetTitle("Standard-Pause").waitForExistence(timeout: 8)); user.settle()
        user.photograph("riesig-kraft-pausenblatt", pages: 2, in: self)
    }

    func testGrosseSchriftBlaetter() {
        let user = begin(options: Self.large)
        // Genau dieser Name, „Aufwärmsatz 1 starten“ ist der Knopf daneben.
        user.tap(user.app.buttons["Aufwärmsatz 1"].firstMatch); XCTAssertTrue(user.sheetTitle("Aufwärmsatz 1").waitForExistence(timeout: 8)); user.settle()
        user.photograph("riesig-kraft-satzarten", pages: 2, in: self)
        guard let close = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("Das X fehlt") }
        user.tap(close) { user.sheetTitle("Aufwärmsatz 1").waitForNonExistence(timeout: 8) }
        user.settle()
        user.tap("Training ändern"); user.tap("Reihenfolge ändern"); XCTAssertTrue(user.sheetTitle("Reihenfolge").waitForExistence(timeout: 8)); user.settle()
        user.photograph("riesig-kraft-reihenfolge", pages: 2, in: self)
        guard let done = user.front(user.app.buttons.matching(identifier: "Fertig")) else { return XCTFail("„Fertig“ fehlt im Blatt") }
        user.tap(done) { user.sheetTitle("Reihenfolge").waitForNonExistence(timeout: 8) }
        user.settle()
        user.tap("Training ändern"); user.tap("Training pausieren"); user.expect("Weiter trainieren"); user.settle()
        user.photograph("riesig-kraft-pausiert", in: self); see(small: user, "angehalten in größter Schrift")
    }

    /// Anstrengung wählen, sichern, Ergebnis ansehen. Ein Doppeltipp sichert einmal und trifft danach nicht „Fertig“.
    func testAbschluss() {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch", "-konfetti-steht"]), before = user.entries("Ganzkörper A")
        user.startTraining("Ganzkörper A"); user.expect("Training ändern"); user.settle()
        liftRecord(user); end(user)
        let dial = user.app.descendants(matching: .any)["anstrengung"].firstMatch
        XCTAssertEqual(dial.value as? String, "6 von 10, Fordernd")
        user.photograph("kraft-anstrengung", in: self); see(small: user, "bei der Anstrengung")
        user.tap(dial, at: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.897, dy: 0.393))) { waitFor(dial, value: "8 von 10, Sehr hart") }
        user.settle(); user.photograph("kraft-anstrengung-8", in: self)
        // Zurück geht es ins laufende Training.
        user.tap("Zurück zum Training"); user.expect("Training ändern"); user.settle(); end(user)

        let save = user.app.buttons["Training sichern"].firstMatch
        XCTAssertTrue(save.isThere(within: 8)); save.doubleTap(); Thread.sleep(forTimeInterval: 3)
        user.expect("Training ansehen"); user.expect("Konfetti fliegt"); user.expect("Belastung")
        user.photograph("kraft-abschluss", in: self); see(small: user, "im Abschluss")
        XCTAssertEqual(user.element("Gesamtdauer").exists, true)
        // Nur diese sechs Angaben: Im Baum steht auch die Seite dahinter, und dort ist eine 0 erlaubt.
        for name in ["Aktive Dauer", "Gesamtdauer", "Wiederholungen", "Gewicht gesamt", "Aktive Energie", "Energie gesamt"] {
            let figures = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name))
            XCTAssertTrue(figures.firstMatch.exists, "„\(name)“ fehlt")
            XCTAssertFalse(figures.matching(NSPredicate(format: "value IN {'0', '0 kg', '0 kcal', 'ca. 0 kcal', '0 Sek.', '0 min'}")).firstMatch.exists, "Ohne Angabe steht „\(name)“ als 0 da")
        }
        user.expectBelow("Neuer Rekord, Kniebeuge"); user.photograph("kraft-abschluss-unten", pages: 2, in: self)

        let back = user.app.navigationBars.buttons["Schließen"].firstMatch
        user.tap(user.app.buttons["Training ansehen"].firstMatch) { back.waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-training-ansehen", in: self)
        user.tap(back) { back.waitForNonExistence(timeout: 8) }
        user.settle(); leave(user)
        XCTAssertTrue(user.element("Training ansehen").waitForNonExistence(timeout: 10) && user.element("Training ändern").waitForNonExistence(timeout: 10), "„Fertig“ führt nicht zurück in die App")
        XCTAssertFalse(small(user).exists, "Das gesicherte Training läuft weiter")
        XCTAssertEqual(user.entries("Ganzkörper A"), before + 1, "Der Doppeltipp hat das Training nicht genau einmal gesichert")
    }

    /// Die Routine ändert sich nur nach einem Tipp und nur in dem, was eingeschaltet ist. Auch unter „Training ansehen“ gelöscht ist das Training weg.
    func testRoutineAnpassen() {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch"]), before = user.entries("Ganzkörper A")
        user.startTraining("Ganzkörper A"); user.expect("Training ändern"); user.settle()
        liftRecord(user); end(user)
        user.tap("Training sichern"); user.expect("Routine anpassen"); user.settle()
        openAdapt(user)
        user.photograph("kraft-routine-anpassen", in: self); see(small: user, "beim Anpassen der Routine")
        let choice = user.element("Kniebeuge übernehmen", in: .switch)
        XCTAssertEqual(choice.value as? String, "1", "Das neue Gewicht ist nicht vorgewählt")
        user.toggle("Kniebeuge übernehmen", turnsOff: true)
        XCTAssertFalse(adaptButton(user)?.isEnabled ?? true, "Ohne Auswahl lässt sich die Routine anpassen")
        user.tap("So lassen"); XCTAssertTrue(user.sheetTitle("Routine anpassen").waitForNonExistence(timeout: 8)); user.settle()
        // Nichts geändert, also steht der Unterschied noch da.
        openAdapt(user)
        guard let apply = adaptButton(user) else { return XCTFail("Der Knopf im Blatt fehlt") }
        user.tap(apply) { user.sheetTitle("Routine anpassen").waitForNonExistence(timeout: 8) }
        XCTAssertTrue(user.app.buttons["Routine anpassen"].firstMatch.waitForNonExistence(timeout: 8), "Nach dem Anpassen steht der Knopf noch da")
        user.settle(); user.photograph("kraft-routine-angepasst", in: self)

        user.tap(user.app.buttons["Training ansehen"].firstMatch) { user.app.buttons["Optionen für das Training"].firstMatch.waitForExistence(timeout: 8) }
        user.settle()
        user.tap(user.app.buttons["Optionen für das Training"].firstMatch) { onTop("Training löschen", user) != nil }
        guard let delete = onTop("Training löschen", user) else { return XCTFail("„Training löschen“ fehlt im Menü") }
        let question = user.app.alerts["Training löschen?"]
        user.tap(delete) { question.waitForExistence(timeout: 8) }
        user.settle()
        user.tap(question.buttons["Training löschen"]) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        user.settle()
        XCTAssertEqual(user.entries("Ganzkörper A"), before, "Das gelöschte Training steht noch in der Liste")
    }

    /// Ohne Routine wird daraus eine neue. Löschen nimmt das gesicherte Training wieder weg.
    func testAbschlussOhneRoutine() {
        let user = begin(nil)
        func addRecent() -> Bool {
            guard let recent = user.front(user.app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ AND label != %@", " hinzufügen", "Übung hinzufügen"))) else { XCTFail("„Zuletzt benutzt“ ist leer"); return false }
            user.tap(recent) { user.app.buttons["trainingsleiste"].firstMatch.waitForExistence(timeout: 8) }
            return true
        }
        guard addRecent() else { return }
        // Zwei Aufwärmsätze zuerst: Erst mit dem dritten gibt es etwas, woraus eine Routine wird.
        for _ in 0..<3 { user.tap("Nächsten Satz starten"); user.tap("Satz abhaken") }
        user.expect("Pause läuft"); end(user)
        user.tap(user.app.buttons["Überspringen"].firstMatch) { user.element("Als Routine sichern", in: .button).waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-abschluss-frei", in: self)
        user.tap("Als Routine sichern"); XCTAssertTrue(user.sheetTitle("Routine").waitForExistence(timeout: 8)); user.settle()
        user.photograph("kraft-als-routine", in: self)
        user.tap(user.app.buttons["Sichern"].firstMatch) { user.sheetTitle("Routine").waitForNonExistence(timeout: 8) }
        XCTAssertTrue(user.element("Als Routine sichern", in: .button).waitForNonExistence(timeout: 8), "Das Training lässt sich zweimal als Routine sichern"); user.settle()

        let question = user.app.alerts["Training löschen?"]
        user.tap(user.app.buttons["Training löschen"].firstMatch) { question.waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-abschluss-loeschen", in: self)
        user.tap(question.buttons["Abbrechen"]) { question.waitForNonExistence(timeout: 8) }
        user.expect("Training ansehen"); user.settle()
        user.tap(user.app.buttons["Training löschen"].firstMatch) { question.waitForExistence(timeout: 8) }
        user.settle()
        user.tap(question.buttons["Training löschen"]) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        XCTAssertFalse(small(user).exists, "Das gelöschte Training läuft weiter"); user.settle()
        XCTAssertEqual(user.entries("Freies Training"), 0, "Das gelöschte Training steht noch in der Liste")

        // Gegenprobe: Ein gesichertes ohne Routine zählt hier wirklich mit. Vor dem Löschen geht das nicht, vom Abschluss führt kein Weg zur Liste und wieder zurück.
        user.startTraining(nil); user.expect("Training ändern"); user.settle()
        guard addRecent() else { return }
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); end(user)
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle(); leave(user)
        XCTAssertEqual(user.entries("Freies Training"), 1, "Ein gesichertes Training ohne Routine steht nicht in der Liste")
    }

    func testAbschlussGross() {
        let user = begin(options: Self.large + ["-konfetti-steht"])
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); end(user)
        user.photograph("riesig-kraft-anstrengung", pages: 2, in: self); see(small: user, "bei der Anstrengung in größter Schrift")
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        openAdapt(user); user.photograph("riesig-kraft-routine-anpassen", pages: 2, in: self); see(small: user, "beim Anpassen in größter Schrift")
        user.tap("So lassen"); XCTAssertTrue(user.sheetTitle("Routine anpassen").waitForNonExistence(timeout: 8)); user.settle()
        user.photograph("riesig-kraft-abschluss", pages: 5, from: 0.5, in: self); see(small: user, "im Abschluss in größter Schrift")
    }

    // MARK: Hilfen

    /// Das weggezogene Training über den Bereichen.
    private func small(_ user: Bediener) -> XCUIElement { user.app.buttons["training-klein"].firstMatch }
    private func continueTraining(_ user: Bediener) {
        XCTAssertTrue(small(user).waitForExistence(timeout: 10), "Das Training ist nicht als Leiste da"); user.settle()
        user.tap(small(user)) { user.element("Training ändern").waitForExistence(timeout: 10) }
        user.settle()
    }
    /// Zurück zum Anfang der Seite. Ganz oben zöge ein weiterer Wisch das Blatt weg, deshalb nur so weit wie nötig.
    private func rollUp(to name: String, _ user: Bediener) {
        XCTAssertTrue(user.reach(user.element(name, in: .button)), "„\(name)“ ist nicht zu erreichen"); user.settle()
    }
    /// Kniebeuge, erster Arbeitssatz schwerer als je zuvor in den Beispieldaten.
    private func liftRecord(_ user: Bediener) {
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.tap("Nächsten Satz starten"); user.tap("Satz abhaken")
        user.type("162,5", into: field("Satz 1, Gewicht in Kilogramm", user))
        user.tap(user.app.buttons["Weiter"]) { user.app.buttons["Dauer"].waitForExistence(timeout: 8) }
        closeKeyboard(user)
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken"); user.expect("Neuer Rekord")
    }
    /// „Fertig“ mit offenen Sätzen, bis zur Frage nach der Anstrengung.
    private func end(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Fertig", file: file, line: line)
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8), "Die Rückfrage fehlt", file: file, line: line); user.settle()
        user.tap(question.buttons["Beenden und sichern"], file: file, line: line) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }
        user.settle()
    }
    private func openAdapt(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.buttons["Routine anpassen"].firstMatch, file: file, line: line) { user.sheetTitle("Routine anpassen").waitForExistence(timeout: 8) }
        user.settle()
    }
    /// Der Knopf im Blatt, dahinter steht im Abschluss einer mit demselben Namen.
    private func adaptButton(_ user: Bediener) -> XCUIElement? {
        user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Routine anpassen")))
    }
    /// Der große Knopf im Abschluss. Dahinter liegt die Trainingsseite, auch dort steht „Fertig“.
    private func leave(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        guard let done = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Fertig"))) else { return XCTFail("„Fertig“ fehlt im Abschluss", file: file, line: line) }
        user.tap(done, file: file, line: line) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        user.settle()
    }
    /// Wie `front`, aber ohne zu rollen: Ein Wisch schlösse das Menü. Der Papierkorb im Abschluss dahinter heißt genauso.
    private func onTop(_ name: String, _ user: Bediener) -> XCUIElement? {
        let matches = user.app.buttons.matching(NSPredicate(format: "label == %@", name)), start = Date()
        repeat {
            if let found = matches.allElementsBoundByIndex.first(where: { user.isReachable($0) }) { return found }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date().timeIntervalSince(start) < 8
        return nil
    }

    private func see(small user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }

    private func waitFor(_ target: XCUIElement, value: String) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: target)], timeout: 15) == .completed
    }

    private func count(_ name: String, _ user: Bediener) -> Int { user.app.buttons.matching(NSPredicate(format: "label == %@", name)).count }

    /// Hinter den Wiederholungen schließt „Weiter“ die Tastatur.
    private func closeKeyboard(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.buttons["Weiter"].firstMatch, file: file, line: line) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 8) }
    }

    /// Im Blatt für eine Pause: eine der festen Zeiten antippen, bis sie groß dasteht.
    private func choose(_ time: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let shown = user.app.staticTexts["pausenzeit"].firstMatch
        user.tap(user.app.buttons[time].firstMatch, file: file, line: line) { XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", time), object: shown)], timeout: 8) == .completed }
    }
    private func apply(_ sheet: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap("Übernehmen", file: file, line: line)
        XCTAssertTrue(user.sheetTitle(sheet).waitForNonExistence(timeout: 8), "„\(sheet)“ bleibt offen", file: file, line: line); user.settle()
    }

    /// Felder über mehrere Zeilen sind für XCTest Textansichten.
    private func field(_ name: String, _ user: Bediener) -> XCUIElement {
        user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN {49, 52}", name)).firstMatch
    }

    private func write(_ text: String, in name: String, button: String, sheet: String, picture: String, _ user: Bediener) {
        user.tap(button)
        XCTAssertTrue(user.sheetTitle(sheet).isThere(within: 10), "„\(sheet)“ geht nicht auf")
        user.type(text, into: field(name, user)); user.settle()
        user.photograph(picture, in: self)
        user.tap(user.app.buttons["Sichern"].firstMatch) { user.sheetTitle(sheet).waitForNonExistence(timeout: 8) }
        user.settle()
    }

    /// Restzeit aus der Leiste, vorgelesen als „Noch 2 Minuten, 58 Sekunden“.
    private func remaining(_ user: Bediener) -> Int {
        let spoken = user.app.buttons["trainingsleiste"].firstMatch.value as? String ?? ""
        let numbers = spoken.split(separator: " ").map(String.init)
        var seconds = 0
        for (index, word) in numbers.enumerated() where index > 0 {
            guard let amount = Int(numbers[index - 1]) else { continue }
            if word.hasPrefix("Minute") { seconds += amount * 60 } else if word.hasPrefix("Sekunde") { seconds += amount }
        }
        return seconds
    }
}
