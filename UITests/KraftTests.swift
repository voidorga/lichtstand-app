import XCTest

/// Das laufende Krafttraining, Schritt für Schritt bedient. Eine Pause endet hier nur auf Zuruf (`-meldung-steht`), keine Prüfung hängt an Sekunden.
@MainActor
final class KraftTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    override func setUp() { continueAfterFailure = false }

    /// Öffnet „Ganzkörper A“: zwei Aufwärmsätze und drei Arbeitssätze Kniebeuge zuerst, am Ende eine Halteübung.
    private func begin(_ start: String = "Ganzkörper A starten", options: [String] = []) -> Bediener {
        let user = Bediener("training", options: ["-meldung-steht", "-umbruch"] + options)
        user.tap(start)
        user.expect("Mehr zum Training"); user.settle()
        return user
    }

    /// Immer erst Play, dann Haken, in der Zeile und in der Leiste. Danach läuft die Pause, bis sie endet oder jemand sie überspringt.
    func testErstPlayDannHaken() {
        let user = begin()
        XCTAssertFalse(user.element("abhaken", in: .button).exists, "Ein Satz lässt sich ohne Play abhaken")
        user.photograph("kraft-bereit", pages: 2, in: self)
        user.app.swipeDown(velocity: .fast); user.settle()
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

    func testPauseAendern() {
        let user = begin()
        user.tap("Pause nach Aufwärmsatz 1")
        user.settle(); user.photograph("kraft-pause-menue", in: self)
        user.tap("1:00 Min. Pause")
        XCTAssertTrue(waitFor(user.element("Pause nach Aufwärmsatz 1", in: .button), value: "1 Minute"), "Die eigene Pause steht nicht in der Zeile")

        // Der Uhr-Knopf schaltet die Pause der ganzen Übung aus, auch die eben geänderte.
        let rests = count("Pause nach Aufwärmsatz 1", user)
        user.tap("Pause bei Kniebeuge")
        user.tap("Keine Pause")
        XCTAssertTrue(waitFor(user.element("Pause bei Kniebeuge", in: .button), value: "Aus"), "Die Uhr bleibt an")
        // Die übrigen Übungen behalten ihre Pause.
        XCTAssertEqual(count("Pause nach Aufwärmsatz 1", user), rests - 1, "Die ausgeschaltete Pause steht noch da")
        user.settle(); user.photograph("kraft-ohne-pause", in: self)
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Als Nächstes Kniebeuge")
        XCTAssertFalse(user.element("Pause läuft").exists, "Trotz ausgeschalteter Uhr läuft eine Pause")
    }

    /// Eine laufende Pause lässt sich über ihr Menü überspringen, die Leiste rollt zurück zum Satz.
    func testPauseUeberspringen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Pause läuft")
        for _ in 0..<3 { user.app.swipeUp(velocity: .fast) }
        XCTAssertFalse(user.isReachable(user.element("Pause läuft", in: .button)), "Die Seite rollt nicht")
        let bar = user.app.buttons["trainingsleiste"].firstMatch
        user.tap(bar) { XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == 1"), object: user.element("Aufwärmsatz 2 starten", in: .button))], timeout: 15) == .completed }
        user.settle()
        if !user.isReachable(user.element("Pause läuft", in: .button)) { user.drag(from: 0.4, to: 0.55); user.settle() }
        user.tap("Pause läuft")
        user.tap("Pause überspringen")
        XCTAssertTrue(user.element("Pause läuft").waitForNonExistence(timeout: 8), "Die Pause läuft weiter")
    }

    func testRueckblickUndNotizen() {
        let user = begin()
        write("Es lief rund", in: "Rückblick", button: "Rückblick hinzufügen", sheet: "Rückblick", picture: "kraft-rueckblick", user)
        write("Bank 3", in: "Notiz zu diesem Training", button: "Notiz zum Training hinzufügen", sheet: "Notiz zum Training", picture: "kraft-notiz", user)
        write("Gurt an", in: "Notiz zu dieser Übung", button: "Notiz zu Kniebeuge hinzufügen", sheet: "Kniebeuge", picture: "kraft-notiz-uebung", user)
        for text in ["Es lief rund", "Bank 3", "Gurt an"] {
            XCTAssertTrue(user.app.buttons.matching(NSPredicate(format: "value == %@", text)).firstMatch.waitForExistence(timeout: 8), "„\(text)“ steht nicht auf der Seite")
        }
        user.settle(); user.photograph("kraft-notizen", in: self); see(small: user, "mit Notizen")
        // Nach dem Verkleinern und Weitermachen ist alles noch da.
        user.tap("Mehr zum Training"); user.tap("Training verkleinern")
        user.expect("Läuft gerade"); user.settle(); user.photograph("kraft-weitermachen", in: self)
        user.tap("Weitermachen")
        XCTAssertTrue(user.app.buttons.matching(NSPredicate(format: "value == %@", "Es lief rund")).firstMatch.waitForExistence(timeout: 8), "Der Rückblick ist nach dem Weitermachen weg")
    }

    func testSatzarten() {
        let user = begin()
        user.tap("Satz 1, Arbeitssatz")
        user.settle(); user.photograph("kraft-satzarten", in: self)
        user.tap("Abkühlsatz")
        user.expect("Abkühlsatz 1 starten")
        user.settle(); user.photograph("kraft-abkuehlen", in: self)
    }

    /// Zwei Übungen werden zum Supersatz, drei zum Zirkel. Nach dem ersten Satz geht es ohne Pause bei der nächsten weiter.
    func testSupersatzUndZirkel() {
        let user = begin()
        let link = user.app.buttons.matching(NSPredicate(format: "label == %@", "Mit der nächsten Übung verbinden"))
        guard let first = user.front(link) else { return XCTFail("Die Kette zwischen den Übungen fehlt") }
        user.settle(); user.photograph("kraft-kette", in: self)
        user.tap(first) { user.element("Verbindung mit der nächsten Übung lösen").waitForExistence(timeout: 8) }
        user.expect("Supersatz")
        user.settle(); user.photograph("kraft-supersatz", in: self)
        guard let second = user.front(link) else { return XCTFail("Hinter der zweiten Übung fehlt die Kette") }
        user.tap(second) { user.element("Zirkel").waitForExistence(timeout: 8) }
        user.settle(); user.photograph("kraft-zirkel", in: self)
        for _ in 0..<4 { user.app.swipeDown(velocity: .fast) }
        user.settle()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken")
        user.expect("Ohne Pause weiter: Bankdrücken")
        XCTAssertFalse(user.element("Pause läuft").exists, "Mitten im Zirkel läuft eine Pause")
        user.settle(); user.photograph("kraft-partner", in: self)
    }

    func testPausierenUndUeberspringen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        user.tap("Mehr zum Training"); user.settle(); user.photograph("kraft-menue", in: self)
        user.tap("Training pausieren")
        user.expect("Training pausiert")
        let still = user.element("Dauer, pausiert"), value = still.value as? String
        user.settle(); user.settle()
        XCTAssertEqual(still.value as? String, value, "Die Uhr läuft weiter, obwohl das Training angehalten ist")
        user.photograph("kraft-pausiert", in: self)
        user.tap("Training fortsetzen")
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
        user.type("62,5", into: weight)
        user.photograph("kraft-tastatur", in: self)
        XCTAssertFalse(user.app.buttons["trainingsleiste"].exists, "Die Leiste nimmt beim Tippen Platz weg")
        closeKeyboard(user)
        XCTAssertEqual(weight.value as? String, "62,5")
        user.tap("Satz abhaken")
        XCTAssertTrue(user.app.buttons["Satz 1 wieder öffnen"].firstMatch.waitForExistence(timeout: 8), "Der Satz ist nicht abgehakt")
        XCTAssertEqual(field("Satz 2, Gewicht in Kilogramm", user).value as? String, "62,5", "Der nächste gleiche Satz ist nicht ausgefüllt")

        user.tap("Nächsten Satz starten"); user.expect("Satz 2 läuft")
        let reps = field("Satz 2, Wiederholungen", user)
        user.type(XCUIKeyboardKey.delete.rawValue, into: reps)
        closeKeyboard(user)
        user.tap("Satz abhaken")
        user.expect("Trag zuerst die Wiederholungen ein.")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForExistence(timeout: 8), "Das fehlende Feld öffnet sich nicht")
        user.settle(); user.photograph("kraft-wiederholungen-fehlen", in: self)
    }

    func testEinstellungen() {
        let user = begin()
        user.tap("Mehr zum Training"); user.tap("Einstellungen")
        XCTAssertTrue(user.sheetTitle("Einstellungen").waitForExistence(timeout: 8))
        user.settle(); user.photograph("kraft-einstellungen", in: self); see(small: user, "in den Einstellungen")
        for name in ["Sätze automatisch ausfüllen", "Ton am Ende der Pause"] {
            let control = user.element(name, in: .switch)
            XCTAssertEqual(control.value as? String, "1", "\(name) ist am Anfang aus")
            user.toggle(name)
            XCTAssertTrue(waitFor(control, value: "0"), "\(name) lässt sich nicht ausschalten")
        }
        user.tap("Standard-Pause"); user.tap("1:30 Min. Pause")
        XCTAssertTrue(waitFor(user.element("Standard-Pause", in: .button), value: "1:30 Min. Pause"))
    }

    /// Tauschen, entfernen mit Rückfrage und verwerfen.
    func testTauschenEntfernenVerwerfen() {
        let user = begin()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft")
        user.tap("Optionen für Kniebeuge"); user.tap("Übung entfernen")
        let alert = user.app.alerts["Übung entfernen?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 8), "Erledigte Sätze verschwinden ohne Rückfrage")
        user.settle(); user.photograph("kraft-entfernen", in: self)
        user.tap(alert.buttons["Abbrechen"]) { alert.waitForNonExistence(timeout: 8) }
        user.tap("Optionen für Kniebeuge"); user.tap("Übung tauschen")
        XCTAssertTrue(user.sheetTitle("Übung tauschen").waitForExistence(timeout: 10)); user.settle()
        user.tap("Abbrechen"); XCTAssertTrue(user.sheetTitle("Übung tauschen").waitForNonExistence(timeout: 8))
        user.tap("Mehr zum Training"); user.tap("Training verwerfen")
        let discard = user.app.alerts["Training verwerfen?"]
        XCTAssertTrue(discard.waitForExistence(timeout: 8)); user.settle()
        user.photograph("kraft-verwerfen", in: self)
        user.tap(discard.buttons["Verwerfen"]) { user.element("Mehr zum Training").waitForNonExistence(timeout: 10) }
        XCTAssertFalse(user.element("Läuft gerade").exists, "Das verworfene Training steht noch da")
    }

    func testFreiesTraining() {
        let user = begin("Freies Training")
        user.expect("Noch keine Übung")
        XCTAssertFalse(user.app.buttons["trainingsleiste"].exists, "Ohne Sätze steht eine Leiste da, die nichts startet")
        user.photograph("kraft-leer", in: self); see(small: user, "ohne Übung")
        user.tap("Fertig")
        user.expect("Noch kein Satz abgehakt")
    }

    /// In größter Schrift bleibt alles erreichbar, in jedem Zustand.
    func testGrosseSchrift() {
        let user = begin(options: Self.large)
        user.photograph("riesig-kraft-bereit", pages: 5, in: self)
        for _ in 0..<5 { user.app.swipeDown(velocity: .fast) }
        user.settle(); see(small: user, "in größter Schrift")
        user.tap("Nächsten Satz starten"); user.expect("Satz abhaken"); user.settle()
        user.photograph("riesig-kraft-satz", in: self)
        user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.photograph("riesig-kraft-pause", pages: 2, in: self); see(small: user, "in größter Schrift in der Pause")
        user.tap("Mehr zum Training"); user.tap("Einstellungen"); user.settle()
        user.photograph("riesig-kraft-einstellungen", pages: 2, in: self)
    }

    // MARK: Hilfen

    private func see(small user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }

    private func waitFor(_ target: XCUIElement, value: String) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: target)], timeout: 15) == .completed
    }

    private func count(_ name: String, _ user: Bediener) -> Int { user.app.buttons.matching(NSPredicate(format: "label == %@", name)).count }

    /// „Fertig“ steht auch oben auf der Seite, gemeint ist das über der Tastatur.
    private func closeKeyboard(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        guard let done = user.app.buttons.matching(identifier: "Fertig").allElementsBoundByIndex.max(by: { $0.frame.midY < $1.frame.midY }) else { return XCTFail("„Fertig“ fehlt über der Tastatur", file: file, line: line) }
        user.tap(done, file: file, line: line) { user.app.keyboards.firstMatch.waitForNonExistence(timeout: 8) }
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
        // Auch auf der Seite dahinter heißt ein Knopf „Fertig“.
        guard let done = user.front(user.app.buttons.matching(identifier: "Fertig")) else { return XCTFail("„Fertig“ fehlt im Blatt") }
        user.tap(done) { user.sheetTitle(sheet).waitForNonExistence(timeout: 8) }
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
