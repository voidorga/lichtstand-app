import XCTest

/// Bedient die wichtigsten Wege wie ein Nutzer.
@MainActor
final class AblaufTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testErsterStartOhneDaten() {
        let user = Bediener()
        user.tap("Los geht")
        user.photograph("ablauf-start-profil", in: self)
        user.tap("Weiter")
        user.photograph("ablauf-start-health", in: self)
        user.tap("Später")
        user.expect("Deine Ziele"); user.expect("115 g")
        user.photograph("ablauf-start-ziele", in: self)
        let weight = user.app.textFields["Gewicht in kg"].firstMatch
        XCTAssertTrue(weight.isThere(within: 10), "Ohne Apple Health fehlt das Feld für das Gewicht")
        user.type("80", into: weight); user.expect("128 g"); user.tap(user.button("Fertig")); user.settle()
        user.photograph("ablauf-start-ziele-gewicht", in: self)
        user.tap("Weiter")
        user.photograph("ablauf-start-ende", in: self)
        XCTAssertFalse(user.element("Beispiel").exists, "Die Einrichtung zeigt noch Beispielwerte")
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("leer-\(tab)", pages: 4, in: self)
        }
        let food = Bediener("ernaehrung", options: ["-eigene", "-zugriffgefragt"])
        food.expectBelow("128"); food.photograph("ablauf-start-ziele-danach", in: self)
    }

    /// Geht durch den echten Rechte-Dialog von iOS und lädt danach aus Apple Health.
    func testAppleHealthVerbinden() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Zugriff erlauben")
        // Der Dialog gehört iOS und folgt der Sprache des Geräts, nicht der App.
        user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-dialog", self))
        user.tapFirst(["Allow", "Erlauben"])
        Thread.sleep(forTimeInterval: 3)
        user.expect("Deine Ziele", timeout: 20)
        user.photograph("health-danach", in: self)
        user.tap("Weiter")
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("health-\(tab)", in: self)
        }
    }

    /// Der Mitteilungsdienst von iOS antwortet nie. Start und Bedienung warten nicht darauf.
    func testStartOhneMitteilungsdienst() {
        let user = Bediener("heute", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.expect("Erholung", timeout: 20)
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("250 ml Wasser eingetragen")
    }

    /// Dasselbe beim Training: Pause beginnen, verkürzen, mit dem nächsten Satz beenden und danach die Rückfrage öffnen.
    func testTrainingspauseOhneMitteilungsdienst() {
        let user = Bediener("training", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.startTraining("Ganzkörper A")
        user.tap("Nächsten Satz starten"); user.tap("Satz abhaken")
        user.expect("Pause läuft"); user.tap("15 Sekunden kürzer")
        user.tap("Nächsten Satz starten")
        XCTAssertTrue(user.element("Pause läuft").waitForNonExistence(timeout: 8), "Die Pause läuft weiter")
        user.expect("Aufwärmsatz 2 läuft")
        user.tap("Fertig")
        XCTAssertTrue(user.app.alerts["Training beenden?"].waitForExistence(timeout: 8), "„Fertig“ reagiert nicht"); user.settle()
        user.photograph("ablauf-kraft-ohne-mitteilungen", in: self)
    }

    func testWasserEintragenUndZuruecknehmen() {
        let user = Bediener("heute", options: ["-meldung-steht"])
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("250 ml Wasser eingetragen")
        user.photograph("ablauf-wasser", in: self)
        Bediener.release(.meldung)
        XCTAssertTrue(user.element("250 ml Wasser eingetragen").waitForNonExistence(timeout: 10), "Der Hinweis bleibt stehen")
        user.openEntry("Wasser")
        user.tap("Letzten Eintrag löschen")
        user.expect("250 ml Wasser gelöscht")
    }

    /// Das Menü hinter dem Plus: sechs Knöpfe und drei Kapseln, ohne Überschrift, über der abgedunkelten Seite. Die Leiste bleibt vorn, das Plus ist ein X.
    /// X, ein Tipp daneben, ein Bereich und Herunterziehen schließen es.
    func testPlusMenue() {
        // Ein Fehler soll die übrigen Wege zum Schließen nicht verdecken.
        continueAfterFailure = true
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        for (suffix, options) in [("", []), ("-gross", large)] {
            let user = Bediener("heute", options: options + ["-umbruch"])
            let first = user.app.buttons["Krafttraining leer starten"].firstMatch, settings = user.element("Einstellungen", in: .button)
            XCTAssertTrue(settings.waitForExistence(timeout: 20), "„Einstellungen“ fehlt\(suffix)")
            let ring = user.app.scrollViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Erholung'")).firstMatch
            XCTAssertTrue(ring.waitForExistence(timeout: 30), "Der Ring „Erholung“ fehlt\(suffix)")
            user.open(tab: "Eintragen")
            XCTAssertTrue(first.waitForExistence(timeout: 10), "Das Menü geht nicht auf\(suffix)"); user.settle()
            user.photograph("plus-menue\(suffix)", in: self)
            XCTAssertFalse(user.app.navigationBars["Eintragen"].exists, "Das Menü hat wieder eine Kopfleiste\(suffix)")
            for name in ["Krafttraining leer starten", "Wasser", "Koffein", "Mahlzeit", "Training", "Gewicht", "Stimmung", "250 ml Wasser eintragen", "500 ml Wasser eintragen", "Filterkaffee mit 90 mg Koffein eintragen"] {
                let button = user.app.buttons[name].firstMatch
                guard button.exists else { XCTFail("„\(name)“ fehlt\(suffix)"); continue }
                XCTAssertGreaterThanOrEqual(min(button.frame.width, button.frame.height), 43.5, "„\(name)“ ist zu klein\(suffix)")
                // In normaler Schrift ist alles auf einen Blick da, in großer rollt es auf dem kleinen iPhone.
                if suffix.isEmpty { XCTAssertTrue(user.isReachable(button), "„\(name)“ ist nicht zu sehen") }
            }
            let bar = user.app.tabBars, close = bar.buttons["Schließen"], plus = bar.buttons["Eintragen"]
            XCTAssertTrue(user.isReachable(close), "Das Plus ist kein X\(suffix)"); XCTAssertFalse(plus.exists, "Neben dem X steht noch das Plus\(suffix)")
            XCTAssertTrue(user.isReachable(bar.buttons["Biologie"]), "Die Leiste ist verdeckt\(suffix)")
            XCTAssertFalse(settings.exists, "VoiceOver erreicht die Kopfleiste hinter dem Menü\(suffix)")
            XCTAssertFalse(ring.exists, "VoiceOver erreicht die Seite hinter dem Menü\(suffix)")
            // Das Glas beginnt 24 Punkt über dem ersten Knopf. Sitzt das Menü zu hoch, ragt es auf dem kleinen iPhone unter die Uhrzeit, auf dem großen klafft unten eine Lücke.
            XCTAssertGreaterThanOrEqual(first.frame.minY - 24, 24, "Das Menü ragt unter die Uhrzeit\(suffix): \(first.frame)")
            let coffee = user.app.buttons["Filterkaffee mit 90 mg Koffein eintragen"].firstMatch, gap = close.frame.minY - coffee.frame.maxY
            XCTAssertLessThan(gap, 25, "Das Menü sitzt zu hoch über der Leiste\(suffix): \(coffee.frame)")
            if suffix.isEmpty {
                XCTAssertGreaterThanOrEqual(gap, 0, "Die Kapseln liegen unter der Leiste")
                user.tap(close) { first.waitForNonExistence(timeout: 8) }
                XCTAssertTrue(plus.waitForExistence(timeout: 5), "Aus dem X wird kein Plus"); user.settle()
                XCTAssertTrue(settings.exists, "Nach dem Schließen fehlt VoiceOver die Seite")
                user.open(tab: "Eintragen"); user.settle()
                user.tap(bar.buttons["Journal"]) { first.waitForNonExistence(timeout: 8) }
                XCTAssertTrue(bar.buttons["Journal"].isSelected, "Der Bereich wechselt nicht"); user.settle()
                let insights = user.element("Einblicke", in: .button)
                XCTAssertTrue(insights.waitForExistence(timeout: 5), "Im Journal fehlt „Einblicke“")
                user.open(tab: "Eintragen"); user.settle(); user.photograph("plus-menue-journal", in: self)
                XCTAssertFalse(insights.exists, "VoiceOver erreicht die Kopfleiste des Journals hinter dem Menü")
                user.tap(bar.buttons["Journal"]) { first.waitForNonExistence(timeout: 8) }
                user.open(tab: "Übersicht")
                XCTAssertTrue(settings.waitForExistence(timeout: 5), "Nach dem Bereichswechsel fehlt VoiceOver die Übersicht")
                user.open(tab: "Eintragen"); user.settle()
                XCTAssertGreaterThan(first.frame.minY, user.app.frame.height * 0.45, "Das Menü füllt mehr als die halbe Seite")
                user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
                XCTAssertTrue(first.waitForNonExistence(timeout: 8), "Ein Tipp daneben schließt das Menü nicht")
                user.open(tab: "Eintragen"); XCTAssertTrue(first.waitForExistence(timeout: 10), "Das Menü geht kein zweites Mal auf"); user.settle()
            }
            // Ist das Menü gerollt, geht der erste Wisch erst an seinen Anfang.
            for _ in 0..<3 where first.exists {
                first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)), withVelocity: .fast, thenHoldForDuration: 0)
                _ = first.waitForNonExistence(timeout: 3)
            }
            XCTAssertFalse(first.exists, "Herunterziehen schließt das Menü nicht\(suffix)")
            XCTAssertTrue(user.app.tabBars.buttons["Eintragen"].waitForExistence(timeout: 5), "Die Seite ist nicht wieder da\(suffix)")
        }
    }

    /// Beim Schließen läuft das Menü in einem Zug in die Leiste, auf jedem Weg. Gemessen wird bei jedem Bild, wo seine Oberkante wirklich steht (`MenueWeg`).
    /// Früher zog es ein schneller Wisch beim Loslassen noch einmal hoch, und auf iOS 27 verschwand es nach dem X ohne Bewegung.
    func testPlusSchliessen() {
        continueAfterFailure = true
        let user = Bediener("heute", options: ["-menue-weg"]), first = user.app.buttons["Wasser"].firstMatch, bar = user.app.tabBars
        let report = user.app.descendants(matching: .any)["menueweg"].firstMatch
        /// Zieht vom ersten Knopf aus nach unten, `part`: Anteil des Wegs bis zur Leiste.
        func pull(_ part: CGFloat, speed: CGFloat, hold: TimeInterval) {
            let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), way = bar.firstMatch.frame.midY - first.frame.midY
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: way * part)), withVelocity: XCUIGestureVelocity(rawValue: speed), thenHoldForDuration: hold)
        }
        user.settle()
        let ways: [(name: String, rest: Rest, close: () -> Void)] = [
            ("X", .whole, { user.tap(bar.buttons["Schließen"]) }),
            ("Tipp daneben", .whole, { user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))) }),
            ("Kapsel", .whole, { user.tap(user.app.buttons["250 ml Wasser eintragen"].firstMatch) }),
            ("Ziehen", .part, { pull(0.5, speed: 300, hold: 0) }),
            ("Ziehen und halten", .part, { pull(0.5, speed: 300, hold: 0.4) }),
            ("Wischen", .little, { pull(0.9, speed: 2500, hold: 0) }),
            ("Offener Bereich", .whole, { user.tap(bar.buttons["Übersicht"]) }),
        ]
        // Zweimal: Dass die Leiste nach dem Schließen stehen blieb, traf nicht jeden Durchgang.
        for way in ways + ways {
            user.open(tab: "Eintragen"); user.settle(); way.close()
            XCTAssertTrue(first.waitForNonExistence(timeout: 8), "\(way.name): Das Menü schließt nicht"); Thread.sleep(forTimeInterval: 0.5)
            checkClosing(report.label, name: way.name, rest: way.rest)
            // Danach ist die Seite wieder da: kein Blatt von einem Knopf unter dem Finger, kein leerer Bereich.
            guard bar.buttons["Eintragen"].waitForExistence(timeout: 5), user.element("Einstellungen", in: .button).exists, user.element("Frag Lichtstand", in: .button).waitForExistence(timeout: 5) else { user.photograph("schliessen-\(way.name)", in: self); return XCTFail("\(way.name): Danach fehlt die Übersicht, das Plus oder die Frageleiste") }
        }
        // Ein Stück gezogen und losgelassen: Es geht zurück, ohne zu federn.
        user.open(tab: "Eintragen"); user.settle(); let top = first.frame.minY
        pull(0.12, speed: 100, hold: 0.4); user.settle()
        XCTAssertTrue(first.exists, "Ein kurzer Zug schließt das Menü"); XCTAssertEqual(first.frame.minY, top, accuracy: 1, "Nach einem kurzen Zug steht das Menü nicht wieder ganz")
        let back = MenuePath(report.label).after("auf")
        for (old, new) in zip(back, back.dropFirst()) where new.top > old.top + 2 { XCTFail("Nach einem kurzen Zug sackt das Menü ab: \(report.label)"); break }
        // Der zweite Tipp auf das X fällt in die Bewegung.
        bar.buttons["Schließen"].doubleTap()
        XCTAssertTrue(first.waitForNonExistence(timeout: 8), "Ein Doppeltipp auf das X lässt das Menü offen"); user.settle()
        XCTAssertTrue(user.element("Einstellungen", in: .button).exists, "Nach einem Doppeltipp auf das X fehlt die Übersicht")
        // Gleich nach dem Schließen wieder geöffnet, bleibt es offen. Das Ende der alten Bewegung räumt es nicht weg.
        user.open(tab: "Eintragen"); user.settle()
        user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))); user.open(tab: "Eintragen"); user.settle()
        XCTAssertTrue(user.isReachable(first), "Gleich wieder geöffnet, ist das Menü weg")
    }

    /// Aufzeichnung von `MenueWeg`: „ms:Oberkante/Deckkraft“, dazwischen Ereignisse wie „ms:zu“.
    private struct MenuePath {
        struct Place { let top: Int, opacity: Int }
        private let steps: [String]
        init(_ report: String) { steps = report.split(separator: " ").compactMap { $0.split(separator: ":").last.map(String.init) } }
        var isCalm: Bool { steps.contains("ruhig") }
        /// iOS hat beim Tipp auf das X den Bereich gewechselt, statt vorher zu fragen.
        var hasSwitched: Bool { steps.contains("wechsel") }
        /// Die Lagen nach dem letzten `event`, davor die, in der es begann.
        func after(_ event: String) -> [Place] {
            guard let start = steps.lastIndex(of: event) else { return [] }
            return (steps[..<start].compactMap(place).suffix(1) + steps[start...].compactMap(place))
        }
        private func place(_ step: String) -> Place? {
            let parts = step.split(separator: "/").compactMap { Int($0) }
            return parts.count == 2 ? Place(top: parts[0], opacity: parts[1]) : nil
        }
    }

    /// So viel Weg liegt nach dem Tipp oder Loslassen noch vor dem Menü. Nach dem Wischen steht es fast unten, dort zählt nur die Richtung.
    private enum Rest { case whole, part, little }

    private func checkClosing(_ report: String, name: String, rest: Rest, file: StaticString = #filePath, line: UInt = #line) {
        let path = MenuePath(report), places = path.after("zu")
        guard let start = places.first, let end = places.last else { return XCTFail("\(name): keine Bewegung aufgezeichnet: \(report)", file: file, line: line) }
        // Mit „Bewegung reduzieren“ blendet es nur aus, sonst läuft die Oberkante nach unten.
        let values = path.isCalm ? places.map { 100 - $0.opacity } : places.map(\.top), way = (path.isCalm ? 100 : end.top) - (path.isCalm ? 100 - start.opacity : start.top)
        for (old, new) in zip(values, values.dropFirst()) where new < old - 2 { XCTFail("\(name): Das Menü geht beim Schließen von \(old) zurück auf \(new): \(report)", file: file, line: line); break }
        XCTAssertFalse(path.hasSwitched, "\(name): iOS wechselt beim Plus den Bereich, `PlusOhneWechsel` greift nicht: \(report)", file: file, line: line)
        guard rest != .little else { return }
        let between = Set(values.filter { $0 > values[0] + way / 10 && $0 < values[0] + way * 9 / 10 }).count
        // Mehr zu verlangen, wäre auf einem stockenden Mac rot. Mit dem Fehler war es auf iOS 27 keine einzige.
        XCTAssertGreaterThanOrEqual(between, 2, "\(name): Das Menü verschwindet ohne Bewegung: \(report)", file: file, line: line)
        if !path.isCalm, rest == .whole { XCTAssertGreaterThan(end.top - start.top, 100, "\(name): Das Menü erreicht die Leiste nicht: \(report)", file: file, line: line) }
    }

    /// Jeder Knopf öffnet genau sein Blatt. Danach ist die Seite wieder da, nicht das Menü. Gewicht und Stimmung melden sich über der Seite.
    func testPlusKnoepfe() {
        let user = Bediener("heute", options: ["-meldung-steht"])
        for (name, title, close) in [("Wasser", "Wasser", "Schließen"), ("Koffein", "Koffein", "Schließen"), ("Mahlzeit", "Essen eintragen", "Fertig"), ("Training", "Nachtragen", "Abbrechen")] {
            user.openEntry(name, title: title); user.settle()
            user.photograph("plus-\(name)", in: self)
            user.tap(user.app.buttons[close].firstMatch)
            XCTAssertTrue(user.sheetTitle(title).waitForNonExistence(timeout: 8), "„\(title)“ schließt nicht"); user.settle()
            XCTAssertFalse(user.app.buttons["250 ml Wasser eintragen"].exists, "Nach „\(title)“ geht das Menü wieder auf")
        }
        user.openEntry("Gewicht"); user.settle(); user.photograph("eintrag-Gewicht", in: self)
        // Der breite Knopf im Blatt, das Plus heißt genauso.
        guard let enter = user.app.buttons.matching(identifier: "Eintragen").allElementsBoundByIndex.max(by: { $0.frame.width < $1.frame.width }) else { return XCTFail("„Eintragen“ fehlt") }
        user.tap(enter); user.expect("kg eingetragen"); user.settle()
        user.photograph("plus-gewicht-eingetragen", in: self)
        XCTAssertFalse(user.app.buttons["Rückgängig"].exists, "„Rückgängig“ gibt es nur bei Getränken")
        user.openEntry("Stimmung"); user.settle(); user.photograph("eintrag-Stimmung", in: self)
        // Ein Tipp auf die gewählte Antwort löschte sie.
        let isBest = user.element("Stimmung: 5 von 5", in: .button).isSelected
        user.tap(isBest ? "Stimmung: 1 von 5" : "Stimmung: 5 von 5"); user.expect("Stimmung eingetragen")
    }

    /// „Rückgängig“ steht auf jeder Seite frei über den Leisten und nimmt genau den Eintrag der Meldung zurück, auch wenn danach etwas dazukam.
    func testPlusRueckgaengig() {
        let user = Bediener(options: ["-meldung-steht"])
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.open(tab: "Eintragen"); user.tap("250 ml"); user.expect("250 ml Wasser eingetragen")
        let undo = user.app.buttons["Rückgängig"].firstMatch, bar = user.element("Frag Lichtstand", in: .button)
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab); user.settle()
            XCTAssertTrue(user.isReachable(undo), "\(tab): „Rückgängig“ ist nicht zu sehen")
            XCTAssertLessThanOrEqual(undo.frame.maxY, bar.frame.minY, "\(tab): Die Meldung liegt auf der Frageleiste")
            user.photograph("plus-rueckgaengig-\(tab)", in: self)
        }
        user.expectWater("250 ml")
        // Der letzte Eintrag ist jetzt ein anderer. Nicht über das Plus: Öffnet sich das Menü, geht die Meldung weg.
        let row = user.app.buttons.matching(NSPredicate(format: "label CONTAINS 'Wasser' AND label CONTAINS '250 ml'")).firstMatch
        XCTAssertTrue(user.reach(row), "Die Zeile „Wasser“ ist nicht zu erreichen")
        user.tap(row) { user.sheetTitle("Wasser").waitForExistence(timeout: 10) }
        user.tap("500 ml"); user.expect("500 ml Wasser eingetragen"); user.tap("Schließen"); user.settle()
        user.expectWater("750 ml")
        user.tap(undo); user.expect("250 ml Wasser gelöscht")
        user.expectWater("500 ml")
        user.photograph("plus-rueckgaengig-danach", in: self)
    }

    /// Zwei schnelle Tipps auf eine Kapsel tragen einmal ein.
    func testPlusDoppeltippAufKapsel() {
        let user = Bediener(options: ["-meldung-steht"])
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.open(tab: "Eintragen"); user.settle()
        user.app.buttons["250 ml Wasser eintragen"].firstMatch.doubleTap(); Thread.sleep(forTimeInterval: 3)
        user.expect("250 ml Wasser eingetragen")
        user.expectWater("250 ml")
        // Öffnet sich das Menü wieder, läge die Meldung auf seinen Knöpfen.
        XCTAssertTrue(user.app.buttons["Rückgängig"].exists, "Die Meldung ist schon weg")
        user.open(tab: "Eintragen"); user.settle()
        XCTAssertTrue(user.isReachable(user.app.buttons["Gewicht"].firstMatch), "Das Menü ist nicht frei")
        XCTAssertFalse(user.app.buttons["Rückgängig"].exists, "Die Meldung liegt über dem Menü")
    }

    /// Ein Doppeltipp auf das Plus öffnet nur das Menü. Der zweite Tipp trifft schon das X und darf es weder schließen noch etwas eintragen.
    func testPlusDoppeltippAufPlus() {
        let user = Bediener(options: ["-meldung-steht"])
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        let plus = user.app.tabBars.buttons["Eintragen"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "Das Plus fehlt"); user.settle()
        plus.doubleTap(); Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(user.app.buttons["Rückgängig"].exists, "Der zweite Tipp hat etwas eingetragen")
        XCTAssertTrue(user.isReachable(user.app.buttons["Wasser"].firstMatch), "Das Menü ist nicht offen")
        user.photograph("plus-doppeltipp", in: self)
        // Im Journal steht nur dieser eine Kaffee.
        user.tap(user.app.buttons["Filterkaffee mit 90 mg Koffein eintragen"].firstMatch); user.expect("90 mg Koffein eingetragen"); user.settle()
        user.expectDrink("Koffein", "90 mg")
    }

    /// Nach jedem Doppeltipp steht der runde Knopf noch für VoiceOver da und wirkt. iOS 27 versteckte ihn nach einem überhörten Tipp in 7 von 20 Fällen, iOS 26 nie.
    /// Damit es auch dort auffällt: Kein überhörter Tipp darf die Leiste erreichen („ueberhoert“ in `MenueWeg`).
    func testPlusBleibtNachDoppeltipp() {
        continueAfterFailure = true
        let user = Bediener("heute", options: ["-menue-weg"]), first = user.app.buttons["Wasser"].firstMatch, bar = user.app.tabBars.firstMatch
        let report = user.app.descendants(matching: .any)["menueweg"].firstMatch, plus = bar.buttons["Eintragen"], cross = bar.buttons["Schließen"]
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "Das Plus fehlt"); user.settle()
        for round in 1...5 {
            plus.doubleTap()
            guard first.waitForExistence(timeout: 8) else { return XCTFail("\(round): Das Plus öffnet das Menü nicht") }
            user.settle()
            guard cross.waitForExistence(timeout: 5) else { user.photograph("doppeltipp-\(round)", in: self); return XCTFail("\(round): Nach einem Doppeltipp auf das Plus fehlt das X") }
            cross.doubleTap()
            XCTAssertTrue(first.waitForNonExistence(timeout: 8), "\(round): Das X schließt das Menü nicht"); user.settle()
            XCTAssertFalse(report.label.contains("ueberhoert"), "\(round): Der zweite Tipp erreicht die Leiste: \(report.label)")
            guard plus.waitForExistence(timeout: 5) else { user.photograph("doppeltipp-\(round)", in: self); return XCTFail("\(round): Nach einem Doppeltipp auf das X fehlt das Plus") }
        }
        user.tap(plus); XCTAssertTrue(first.waitForExistence(timeout: 8), "Zuletzt öffnet das Plus das Menü nicht")
    }

    /// In großer Schrift steht „Rückgängig“ unter dem Text.
    func testPlusRueckgaengigGross() {
        let user = Bediener("heute", options: ["-meldung-steht", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        user.open(tab: "Eintragen")
        // Die letzte Kapsel liegt auf dem kleinen iPhone unter dem Rand und auch ganz nach unten gerollt dicht daran.
        let coffee = user.app.buttons["Filterkaffee mit 90 mg Koffein eintragen"].firstMatch
        // Neben dem Glas ginge der Zug an die Seite dahinter.
        XCTAssertTrue(user.reach(coffee, side: 0.06), "„Kaffee“ ist nicht zu erreichen")
        user.tap(coffee); user.expect("90 mg Koffein eingetragen"); user.settle()
        user.photograph("plus-rueckgaengig-gross", in: self)
        user.tap("Rückgängig"); user.expect("90 mg Koffein gelöscht")
    }

    /// Das Menü hinter dem Plus gehört zu dem Tag, an dem es aufging, und gibt ihn an das Eintragsblatt weiter.
    func testPlusUeberMitternacht() {
        let user = Bediener("heute", environment: Bediener.beforeMidnight.environment)
        user.expect("Erholung", timeout: 30); user.settle()
        user.open(tab: "Eintragen"); XCTAssertTrue(user.app.buttons["Wasser"].firstMatch.waitForExistence(timeout: 10), "Das Menü geht nicht auf")
        XCTAssertFalse(user.element("Eintrag für").exists, "Heute braucht das Menü keinen Tag")
        user.expect("Eintrag für gestern", timeout: 150)
        // Danach lädt die App den neuen Tag, erst dann zählt der Tipp.
        Thread.sleep(forTimeInterval: 15); user.settle()
        user.photograph("mitternacht-plus", in: self)
        user.tap(user.app.buttons["Stimmung"].firstMatch) { user.sheetTitle("Stimmung").waitForExistence(timeout: 10) }
        user.expect("Eintrag für gestern")
        user.photograph("mitternacht-plus-blatt", in: self)
    }

    /// Wer beim Update den früheren Demo-Modus eingeschaltet hatte, sieht danach die eigenen Einträge, und neue bleiben auch nach dem nächsten Start.
    func testUpdateMitAltemDemoModus() {
        var user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expectWater("250 ml"); user.settle()
        user = Bediener(keepsData: true, options: ["-alter-demo-modus"])
        user.expectWater("250 ml", timeout: 30)
        user.photograph("ablauf-update-demo-journal", in: self)
        user.open(tab: "Übersicht"); user.settle(); user.photograph("ablauf-update-demo-uebersicht", in: self)
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expectWater("500 ml"); user.settle()
        user = Bediener(keepsData: true)
        user.expectWater("500 ml", timeout: 30)
    }

    func testMahlzeitEintragen() {
        let user = Bediener("essen", options: ["-meldung-steht"])
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText("Banane")
        user.tap("Banane")
        user.photograph("ablauf-essen-menge", in: self)
        user.tap(user.app.navigationBars.buttons["Eintragen"])      // genau dieser Knopf, „Essen eintragen“ führt zurück
        user.expect("Banane eingetragen")
        user.photograph("ablauf-essen-fertig", in: self)
    }

    /// Ohne eigene Routine steht unter Fitness keine fremde, sondern ein Platz zum Anlegen. Danach steht dort nur die eigene.
    func testEigeneRoutineAnlegen() {
        let user = Bediener("training", options: ["-eigene", "-frisch"]), new = user.app.buttons["Routine anlegen"]
        XCTAssertTrue(user.scroll(to: new), "Der Platz für eine neue Routine fehlt")
        XCTAssertFalse(user.element("Ganzkörper").exists, "Eine Routine, die niemand angelegt hat")
        user.settle(); user.photograph("routinen-leer", in: self)
        user.tap(new)
        user.type("Mein Rumpf", into: user.app.textFields["Name der Routine"])
        user.tap("Fertig"); user.tap("Übung hinzufügen")
        let field = user.exerciseSearch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        user.tap(field); field.typeText("trap bar")
        user.tap("Kreuzheben mit der Trap Bar auswählen"); user.tap("1 Übung hinzufügen"); user.tap("Sichern")
        user.expect("Mein Rumpf"); user.settle()
        XCTAssertFalse(new.exists, "Der leere Platz bleibt neben der eigenen Routine stehen")
        user.photograph("routinen-eigene", in: self)
    }

    /// Der Plan im Editor: Er beginnt in der laufenden Woche, eine verdoppelte und eine neue Einheit stehen danach auf der Planseite.
    func testPlanBearbeiten() {
        let user = Bediener("plan")
        user.expect("Woche 3: ")
        user.tap("Plan ändern"); user.tap("Plan bearbeiten")
        XCTAssertFalse(user.element("Ab Montag").exists, "Ein laufender Plan ließe sich hier am Schutz für Erledigtes vorbei verschieben")
        // Vergangenes bleibt: Dort gibt es weder Duplizieren noch Löschen.
        user.tap(user.app.buttons["Woche 1"].firstMatch); user.tap("Optionen für Woche 1"); user.settle(); user.photograph("plan-editor-vergangen", in: self)
        XCTAssertFalse(user.app.buttons["Woche duplizieren"].exists || user.app.buttons["Woche löschen"].exists, "Eine vergangene Woche lässt sich ändern")
        user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))); user.settle()
        user.tap(user.app.buttons["Woche 3"].firstMatch)
        user.tap("Optionen für Woche 3"); user.tap("Woche duplizieren")
        user.expect("Optionen für Woche 4"); user.settle(); user.photograph("plan-editor", in: self)
        user.tap("Einheit am Sonntag hinzufügen"); user.expect("Neue Einheit"); user.tap(user.app.buttons["Samstag"].firstMatch)
        user.type("Probeeinheit", into: user.app.textFields["Titel"]); user.settle(); user.photograph("plan-einheit", in: self)
        user.tap("Fertig"); user.expect("Probeeinheit"); user.tap("Sichern")
        user.tap("Trainingszeitplan"); user.expectBelow("Woche 9, ")
    }

    /// Der Score gilt je Tag: erst der Fortschritt mit Punkten am Eintrag, dann der Wert, und jeder weitere Eintrag verändert ihn sichtbar.
    func testEssenScore() {
        var user = Bediener("ernaehrung", options: ["-frisch", "-eigene", "-zugriffgefragt", "-meldung-steht"])
        user.expect("kcal bis zum Score"); user.settle()
        user.photograph("ablauf-essen-score-schloss", in: self)
        eat("Banane", "1", user)
        user.expect("6 Punkte für den Essen-Score"); user.photograph("ablauf-essen-score-davor", in: self)
        user.tap("Fertig")
        user.expect("kcal bis zum Score")
        user.expectBelow("6 Punkte für den Essen-Score")
        user.app.swipeDown(velocity: .fast)
        eat("Haferflocken", "6", user)
        user.expect("Haferflocken eingetragen"); user.photograph("ablauf-essen-score-erster", in: self)
        user.tap("Fertig")
        user.expectBelow("12 Punkte für den Essen-Score")
        XCTAssertFalse(user.element("kcal bis zum Score").exists, "Genug eingetragen, aber noch kein Score")
        user.app.swipeDown(velocity: .fast)
        eat("Cola", "2", user)
        user.expect("Essen-Score um"); user.photograph("ablauf-essen-score-weniger", in: self)
        XCTAssertTrue(user.element("gesunken").exists, "Cola hebt den Score")
        user.tap("Fertig")
        user.expect("gesunken"); user.photograph("ablauf-essen-score-skala", pages: 2, in: self)
        // Der Eintrag nennt seine Bestandteile.
        user.tap("Cola")
        user.expectBelow("Gesüßte Getränke: −6,6 Punkte"); user.settle()
        user.photograph("ablauf-essen-score-eintrag", in: self)
        // Wofür er zählt, lässt sich von Hand wählen. Das steht danach am Eintrag.
        // „Obst“ steht oben im Menü, „Nichts davon“ läge auf kleinen Bildschirmen unter dem Rand.
        user.tap("Zählt als")
        let fruit = user.app.buttons["Obst"].firstMatch
        XCTAssertTrue(fruit.waitForExistence(timeout: 8)); user.settle()
        user.tap(fruit); user.settle()
        user.photograph("ablauf-essen-score-gruppe", in: self)
        user.tap("Sichern"); user.expect("Cola geändert"); user.settle()
        user.tap("Cola")
        user.expectBelow("hast du selbst gewählt"); user.settle()
        user.photograph("ablauf-essen-score-von-hand", in: self)
        user.tap("Abbrechen")
        user.tap("Alle Bestandteile")
        user.expectBelow("Alkohol: 0 Punkte, kann Punkte kosten"); user.settle()
        user.photograph("ablauf-essen-score-bestandteile", in: self)
        user.tap("Alkohol:")
        user.expect("reinem Alkohol"); user.settle()
        user.photograph("ablauf-essen-score-bestandteil", in: self)
        user.tap("Schließen"); user.settle()
        // Hinter dem „i“ steht, worauf die Menge beruht. Danach startet die App neu.
        user.tap("Alkohol:"); user.expect("reinem Alkohol"); user.settle()
        user.tap("Erklärung zu Alkohol"); user.expect("Zhao 2023"); user.settle()
        user.photograph("ablauf-essen-score-quelle", in: self)
        user = Bediener("ernaehrung")
        user.expect("Beschreiben"); user.settle()
        user.photograph("ablauf-essen-score", pages: 4, in: self)
        user.expectBelow("Punkte für den Essen-Score")
    }

    /// Bilder zum Ansehen: In größter Schrift steht die Veränderung unter dem Namen des Scores, und im Eintrag stehen Balken und Punkte unter dem Bestandteil.
    func testEssenScoreGross() {
        let options = ["-meldung-steht", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var user = Bediener("essen", options: options)
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText("Banane")
        XCTAssertTrue(user.creep(to: user.element("Banane", in: .button)), "„Banane“ ist nicht zu erreichen")
        user.tap("Banane")
        user.tap(user.app.navigationBars.buttons["Eintragen"])
        user.expect("Banane eingetragen"); user.settle(); user.photograph("riesig-essen-score", in: self)
        user = Bediener("mahlzeit", options: options)
        user.expect("Menge"); user.settle(); user.photograph("riesig-essen-eintrag", pages: 4, in: self)
    }

    private func eat(_ name: String, _ portions: String, _ user: Bediener) {
        user.tap("Suchen")
        let search = user.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        user.tap(search); search.typeText(name)
        user.tap(name)
        let amount = user.app.textFields.matching(NSPredicate(format: "label BEGINSWITH %@", "Menge in")).firstMatch
        XCTAssertTrue(amount.isThere(within: 8))
        // Rechts neben die letzte Ziffer, damit das Löschen die vorgeschlagene Menge trifft.
        user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + portions, into: amount, at: amount.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        user.tap(user.app.navigationBars.buttons["Eintragen"])
    }

    func testKrafttrainingVonAnfangBisEnde() {
        let user = Bediener("training", options: ["-meldung-steht"])
        user.startTraining("Ganzkörper A")
        user.expect("Training ändern"); user.settle()
        user.photograph("ablauf-kraft-start", in: self)
        user.tap("Nächsten Satz starten"); user.expect("Satz abhaken"); user.settle()
        user.photograph("ablauf-kraft-satz", in: self)
        user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.photograph("ablauf-kraft-pause", in: self)
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8), "Mit offenen Sätzen endet das Training ohne Rückfrage"); user.settle()
        user.photograph("ablauf-kraft-beenden", in: self)
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }
        user.settle(); user.photograph("ablauf-kraft-anstrengung", in: self)
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
        user.photograph("ablauf-kraft-ende", pages: 2, in: self)
        // Dahinter liegt die Trainingsseite, auch dort steht „Fertig“.
        guard let done = user.front(user.app.buttons.matching(NSPredicate(format: "label == %@", "Fertig"))) else { return XCTFail("„Fertig“ fehlt im Abschluss") }
        user.tap(done) { user.element("Training ansehen").waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.element("Training ansehen").waitForNonExistence(timeout: 10) && user.element("Training ändern").waitForNonExistence(timeout: 10), "Nach dem Sichern bleibt das Training offen")
    }

    func testAssistentAntwortet() {
        let user = Bediener("assistent")
        // Eine Karte der leeren Startseite. Die Leiste „vorschlaege“ gibt es erst im Gespräch.
        user.tap("Wie hart darf ich heute trainieren?")
        user.expect("Du: Wie hart darf ich heute trainieren?")
        Thread.sleep(forTimeInterval: 2)
        user.photograph("ablauf-assistent", pages: 2, in: self)
    }

    /// Eigene Fragen gehen auch ohne Sprachmodell.
    func testEigeneFrageOhneSprachmodell() {
        let user = Bediener("assistent")
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "Frag Lichtstand etwas")).firstMatch
        XCTAssertTrue(field.isThere(within: 15))
        user.type("Wie war mein Schlaf?", into: field)
        user.tap("Senden")
        user.expect("Schlafwert")
        XCTAssertFalse(user.element("TelefonSeelsorge").exists, "Unter einer harmlosen Frage steht kein Hinweis")
        user.photograph("ablauf-frage", in: self)
    }

    /// Die Hilfe ist ohne Rollen zu sehen: im Fenster und über der Eingabe, nicht nur irgendwo im Elementbaum.
    func testHinweisSichtbar() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let cases = [("lang", "Mein Schlaf war komisch"), ("kurz", "Mein Wasser war komisch"), ("klar", "Ich will nicht mehr leben")]
        for (suffix, options) in [("", []), ("-gross", large)] {
            for (name, question) in cases {
                let user = Bediener("assistent", options: options)
                let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue IN %@", ["Frag Lichtstand etwas", "Frag etwas"])).firstMatch
                XCTAssertTrue(field.waitForExistence(timeout: 15))
                XCTAssertTrue(user.element("Ausführlicher mit Sprachmodell").exists, "Zeile zum Sprachmodell auf der Startseite\(suffix)")
                user.type(question, into: field)
                user.tap("Senden")
                user.expect("Notruf 112 anrufen")
                user.settle()
                // Erst das Bild, dann die Prüfung: Gerade beim Fehler wird es gebraucht.
                user.photograph("ablauf-notruf-\(name)\(suffix)", in: self)
                XCTAssertFalse(user.element("Ausführlicher mit Sprachmodell").exists, "Zeile zum Sprachmodell im Gespräch, \(name)\(suffix)")
                if name == "klar" {
                    XCTAssertFalse(user.app.descendants(matching: .any)["vorschlaege"].exists, "Vorschläge in der Krise\(suffix)")
                    XCTAssertFalse(user.element("trainieren").exists, "Trainingsfrage in der Krise\(suffix)")
                }
                var help = ["Notruf 112 anrufen", "TelefonSeelsorge anrufen, 0800 111 0 111"].map { user.element($0) }
                if name != "klar" { help.append(user.element("Geht es dir nicht gut", in: .staticText)) }
                let top = user.app.navigationBars.firstMatch.frame.maxY
                let bottom = user.app.descendants(matching: .any)["eingabe"].firstMatch.frame.minY
                // In sehr großer Schrift passt auf kleinen iPhones nicht immer beides; dann geht die Hilfe vor.
                for element in suffix.isEmpty ? help + [user.element("Du: \(question)")] : help {
                    XCTAssertTrue(element.exists, "\(name)\(suffix): \(element)")
                    XCTAssertTrue(element.frame.minY >= top - 1 && element.frame.maxY <= bottom + 1,
                                  "\(name)\(suffix): \(element.label) bei \(element.frame), sichtbar von \(top) bis \(bottom)")
                }
            }
        }
    }

    /// Vom Hinweis der Übersicht ins Gespräch.
    func testHinweisNachfragen() {
        let user = Bediener("heute")
        let hint = user.app.buttons["hinweis"].firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 15))
        user.tap(hint); user.settle()
        user.photograph("hinweis", in: self)
        user.tap("Dazu nachfragen")
        user.expect("Was bedeutet der Hinweis")
        user.settle(); user.photograph("hinweis-gespraech", in: self)
        XCTAssertFalse(user.element("TelefonSeelsorge").exists, "Unter der Rückfrage zu einem Hinweis steht keine Notrufnummer")
    }

    /// Jede Zeile der Einstellungen führt auf ihre Seite und zurück, von oben nach unten: Getippt wird nur, was darunter liegt.
    func testEinstellungenUnterseiten() {
        let user = Bediener("einstellungen")
        for group in ["Allgemein", "Verbindungen"] { user.expect(exactly: group, timeout: 20) }
        user.settle(); user.photograph("einstellungen-oben", in: self)
        let rows: [(row: String, title: String, sentence: String, name: String)] = [
            ("Profil", "Profil", "Zielwerte", "profil"), ("Appearance", "Appearance", "Wetter anzeigen", "appearance"), ("Mitteilungen", "Mitteilungen", "Morgenbericht", "mitteilungen"),
            ("Wecker", "Wecker", "Klingelt spätestens", "wecker"), ("Zyklus", "Zyklus", "Zykluskalender", "zyklus"), ("Apple Health", "Apple Health", "", "health"),
            ("Kalender", "Kalender", "Geplante Trainings eintragen", "kalender"), ("Lichtstand Intelligence", "Lichtstand Intelligence", "Ohne Sprachmodell", "assistent"), ("Änderungen", "Änderungen", "", "aenderungen"),
            ("Daten sichern", "Daten sichern", "Mit Tageswerten", "sichern"), ("Wie wird gerechnet", "Wie wird gerechnet?", "Erholung", "rechnung"), ("Datenquellen und Lizenzen", "Datenquellen", "", "quellen")
        ]
        for (row, title, sentence, name) in rows {
            user.tap(row)
            let bar = user.app.navigationBars[title]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "„\(row)“ öffnet nicht die Seite „\(title)“")
            if !sentence.isEmpty { user.expect(sentence) }
            user.settle(); user.photograph("einstellungen-\(name)", pages: name == "rechnung" ? 6 : name == "profil" ? 3 : 2, in: self)
            user.tap(bar.buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        }
        user.expectBelow("ersetzen keine ärztliche Untersuchung"); user.expect("Version "); user.settle(); user.photograph("einstellungen-unten", in: self)
        user.tap("Wie wird gerechnet"); user.tap("Erholung")
        user.settle(); user.photograph("einstellungen-rechnung-thema", pages: 2, in: self)
    }

    /// Dieselben Seiten in größter Schrift und ohne Beispieldaten: ohne Name, ohne Geburtsdatum, ohne Apple Watch.
    func testEinstellungenGross() {
        let options = ["-eigene", "-frisch", "-zugriffgefragt", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let user = Bediener("einstellungen", options: options)
        user.expect("Geburtsdatum fehlt", timeout: 20); user.settle(); user.photograph("einstellungen-gross", pages: 14, in: self)
        for (row, title, name) in [("Dein Profil", "Profil", "profil"), ("Appearance", "Appearance", "appearance"), ("Mitteilungen", "Mitteilungen", "mitteilungen"), ("Daten sichern", "Daten sichern", "sichern")] {
            let page = Bediener("einstellungen", options: options)
            // Die Karte heißt für VoiceOver „Profil“.
            page.tap(name == "profil" ? "Profil" : row)
            XCTAssertTrue(page.app.navigationBars[title].waitForExistence(timeout: 10), "„\(row)“ öffnet nicht die Seite „\(title)“")
            page.settle()
            let small = page.smallTargets()
            XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe auf „\(title)“: \(small.joined(separator: ", "))")
            page.photograph("einstellungen-gross-\(name)", pages: name == "profil" ? 11 : 4, in: self)
        }
    }

    /// Jede Zeile der Zielwerte öffnet ihre eigene Seite und zeigt danach den neuen Stand. Das Profil sichert beim Verlassen und nimmt sie nicht zurück.
    func testProfilZielwerte() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt"]), sleep = user.element("Schlaf, ", in: .button)
        user.tap("Profil"); user.expect("Nach Empfehlung"); user.expectBelow("2,5 l"); user.expectBelow("Kein Ziel"); user.settle(); user.photograph("zielwerte", in: self)
        user.tap(sleep); user.expect("Empfohlen für Erwachsene")
        XCTAssertFalse(user.element("Der Empfehlung folgen").exists, "Ohne eigenes Ziel gilt die Empfehlung schon")
        user.tap(user.app.buttons["Mehr"].firstMatch); user.expect("8 Std. 15 Min."); user.tap("Übernehmen")
        XCTAssertTrue(user.element("Empfohlen für Erwachsene").waitForNonExistence(timeout: 10), "Das Blatt ist noch offen"); user.settle()
        XCTAssertTrue(sleep.label.contains("8 Std. 15 Min."), "Die Zeile zeigt das neue Ziel nicht: \(sleep.label)")

        // Beim Verlassen sichert die Seite Name und Größe, das neue Schlafziel bleibt.
        typeName("Alex", user); user.settle()
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch); user.expect("Alex"); user.settle(); user.photograph("zielwerte-karte", in: self)
        user.tap("Profil"); user.settle()
        XCTAssertTrue(sleep.label.contains("8 Std. 15 Min."), "Nach dem Verlassen ist das Schlafziel weg: \(sleep.label)")

        user.tap(sleep); user.tap("Der Empfehlung folgen"); user.expect("Es gilt wieder die Empfehlung"); user.settle(); user.photograph("zielwerte-empfehlung", in: self); user.tap("Übernehmen")
        user.expect("Nach Empfehlung"); user.settle()

        for (row, detail) in [("Kalorien und Protein", "Richtwert"), ("Wasser", "2,5 l"), ("Gewicht", "Kein Ziel")] {
            user.expectBelow(detail); user.tap(row); let bar = user.app.navigationBars[row]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "„\(row)“ öffnet nicht die eigene Seite")
            XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "Ohne Änderung lässt sich „\(row)“ sichern")
            user.settle(); closeGoal(row, user)
        }
    }

    /// Eigenes Kalorienziel: Es beginnt beim automatischen, das X fragt nach, und es bleibt, wenn danach ein Gewichtsziel dazukommt.
    func testZielKalorien() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch"]), page = "Kalorien und Protein"
        user.tap("Profil"); user.tap(page); user.expect("Richtwert, bis Lichtstand deinen Verbrauch kennt"); user.expect("Das sind 115 g am Tag"); user.settle(); user.photograph("ziel-kalorien-richtwert", in: self)
        flip("Automatisch", user) { user.element("Automatisch wären es 2.250 kcal").waitForExistence(timeout: 10) }
        for _ in 0..<3 { user.tap(user.app.buttons["Weniger Kalorien"].firstMatch) }
        user.expect("2.100"); user.tap(user.app.buttons["Mehr Protein"].firstMatch); user.expect("1,7"); user.settle(); user.photograph("ziel-kalorien-eigenes", in: self)

        // Abbrechen lässt alles stehen, Verwerfen nimmt alles zurück.
        close(page, user) { user.element("Dein neues Ziel ist noch nicht gesichert").waitForExistence(timeout: 10) }
        user.settle(); user.photograph("ziel-kalorien-verwerfen", in: self); user.tap(user.app.buttons["Abbrechen"].firstMatch); user.settle(); user.expect("2.100")
        close(page, user) { user.app.buttons["Verwerfen"].firstMatch.waitForExistence(timeout: 10) }
        user.tap(user.app.buttons["Verwerfen"].firstMatch) { user.app.navigationBars[page].waitForNonExistence(timeout: 10) }
        user.settle(); XCTAssertTrue(user.element(page, in: .button).label.contains("Richtwert"), "Verworfenes ist gesichert")

        user.tap(page); flip("Automatisch", user) { user.element("Automatisch wären es 2.250 kcal").waitForExistence(timeout: 10) }
        for _ in 0..<3 { user.tap(user.app.buttons["Weniger Kalorien"].firstMatch) }
        user.expect("2.100"); saveGoal(page, user)
        let row = user.element(page, in: .button)
        XCTAssertTrue(row.label.contains("Eigenes Ziel") && row.label.contains("2.100"), "Das eigene Ziel steht nicht im Profil: \(row.label)"); user.photograph("ziel-kalorien-profil", in: self)

        user.tap("Gewicht"); flip("Gewichtsziel", user) { user.app.textFields["Zielgewicht in kg"].firstMatch.waitForExistence(timeout: 10) }
        user.type("62", into: user.app.textFields["Zielgewicht in kg"].firstMatch); saveGoal("Gewicht", user)
        XCTAssertTrue(row.label.contains("Eigenes Ziel") && row.label.contains("2.100"), "Das Gewichtsziel hat das eigene Kalorienziel verändert: \(row.label)")
    }

    /// Wasser in Schritten von 0,25 l zwischen 1 und 6 l.
    func testZielWasser() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch"])
        let more = user.app.buttons["Mehr Wasser"].firstMatch, less = user.app.buttons["Weniger Wasser"].firstMatch
        user.tap("Profil"); user.tap("Wasser"); user.expect("Ziel am Tag"); user.tap(more); user.expect("2,75"); user.settle(); user.photograph("ziel-wasser", in: self)
        for _ in 0..<7 { user.tap(less) }
        XCTAssertFalse(less.isEnabled, "Unter 1 l geht es weiter")
        user.tap(more); user.expect("1,25"); saveGoal("Wasser", user)
        XCTAssertTrue(user.element("Wasser, ", in: .button).label.contains("1,25 l"), "Das neue Ziel steht nicht im Profil")
    }

    /// Gewichtsziel: noch nie gewogen, falsche Eingabe, Wirkung auf die Kalorien und wieder entfernen.
    func testZielGewicht() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch"]), field = user.app.textFields["Zielgewicht in kg"].firstMatch
        user.tap("Profil"); user.tap("Gewicht"); user.expect("Mit einem Ziel passt Lichtstand deine Kalorien an"); user.settle(); user.photograph("ziel-gewicht-ohne", in: self)
        flip("Gewichtsziel", user) { field.waitForExistence(timeout: 10) }
        user.expect("Noch kein Gewicht bekannt"); user.type("620", into: field); user.expect("Gib ein Ziel zwischen 20 und 350 kg ein"); user.settle(); user.photograph("ziel-gewicht-fehler", in: self)
        XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "620 kg lassen sich sichern")
        field.typeText(XCUIKeyboardKey.delete.rawValue); user.tap(user.button("Fertig")); user.settle()
        user.expect("erst, wenn dein Gewicht bekannt ist"); user.photograph("ziel-gewicht-unbekannt", in: self)

        user.tap("Gewicht eintragen"); user.type("64,5", into: user.app.textFields["Gewicht in kg"].firstMatch); user.tap(user.app.buttons["Eintragen"].firstMatch)
        user.expect("Zuletzt gewogen: 64,5 kg", timeout: 20); user.expectBelow("300 kcal weniger"); user.expectBelow("1.950 kcal"); user.settle(); user.photograph("ziel-gewicht-wirkung", in: self)
        saveGoal("Gewicht", user)
        XCTAssertTrue(user.element("Kalorien und Protein", in: .button).label.contains("1.950"), "Das Gewichtsziel wirkt nicht auf die Kalorien")
        user.tap("Kalorien und Protein"); user.expect("minus 300 für dein Gewichtsziel"); user.settle(); user.photograph("ziel-kalorien-gewicht", in: self); closeGoal("Kalorien und Protein", user)

        user.tap("Gewicht"); flip("Gewichtsziel", user) { user.element("wird dein Ziel von 62 kg gelöscht. Deine Messwerte bleiben").waitForExistence(timeout: 10) }
        user.settle(); user.photograph("ziel-gewicht-entfernen", in: self); saveGoal("Gewicht", user)
        XCTAssertTrue(user.element("Gewicht, ", in: .button).label.contains("Kein Ziel"), "Das Gewichtsziel ist noch da")
    }

    /// „Ziele anpassen“ in der Ernährung: erst die Auswahl, dann die eigene Seite, danach wieder die Ernährung.
    func testZieleInErnaehrung() {
        let user = Bediener("ernaehrung", options: ["-eigene", "-frisch", "-zugriffgefragt", "-meldung-steht", "-umbruch"])
        let target = user.app.buttons["Ziele anpassen"].firstMatch
        user.tap(target) { user.element("Kein Ziel").waitForExistence(timeout: 10) }
        user.settle(); let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))"); user.photograph("ziele-auswahl", in: self)
        // Mit dem Stand dahinter: Getränke und Gewicht stehen auch auf der Seite Ernährung.
        for (page, state) in [("Kalorien und Protein", "2.250 kcal"), ("Gewicht", "Kein Ziel"), ("Wasser", "2,5 l")] {
            if page != "Kalorien und Protein" { user.tap(target) { user.element("Kein Ziel").waitForExistence(timeout: 10) }; user.settle() }
            let row = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", page, state)).firstMatch
            user.tap(row) { user.app.navigationBars[page].waitForExistence(timeout: 15) }
            user.settle(); XCTAssertFalse(user.element("Kein Ziel").exists, "Die Auswahl liegt noch unter „\(page)“")
            if page != "Wasser" { closeGoal(page, user) }
        }
        user.tap(user.app.buttons["Mehr Wasser"].firstMatch); user.expect("2,75"); saveGoal("Wasser", user)
        user.expect(exactly: "Gesichert"); user.photograph("ziele-gesichert", in: self); Bediener.release(.meldung)
    }

    /// In größter Schrift stehen Minus und Plus unter der Zahl, und kein Knopf wird zu klein.
    func testZieleGross() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.tap("Profil")
        for (page, name) in [("Kalorien und Protein", "kalorien"), ("Wasser", "wasser"), ("Gewicht", "gewicht")] {
            user.tap("\(page), "); XCTAssertTrue(user.app.navigationBars.buttons["Schließen"].firstMatch.waitForExistence(timeout: 10), "„\(page)“ öffnet keine Seite"); user.settle()
            if page == "Gewicht" { user.toggle("Gewichtsziel", isLarge: true, turnsOn: true); user.settle() }
            let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe auf „\(page)“: \(small.joined(separator: ", "))")
            user.photograph("ziel-gross-\(name)", pages: 3, in: self)
            if page != "Gewicht" { user.tap(user.app.navigationBars.buttons["Schließen"].firstMatch); user.settle() }
        }
    }

    /// Genau dieser Schalter: „Maximalpuls automatisch“ steht im Profil darunter.
    private func flip(_ name: String, _ user: Bediener, until hasWorked: () -> Bool) {
        let target = user.app.switches[name].firstMatch
        XCTAssertTrue(target.isThere(within: 10), "Der Schalter „\(name)“ fehlt"); user.settle()
        user.tap(target, at: target.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)), until: hasWorked)
    }
    private func close(_ page: String, _ user: Bediener, until hasWorked: () -> Bool) { user.tap(user.app.navigationBars[page].buttons["Schließen"].firstMatch, until: hasWorked) }
    private func closeGoal(_ page: String, _ user: Bediener) { close(page, user) { user.app.navigationBars[page].waitForNonExistence(timeout: 10) }; user.settle() }
    private func saveGoal(_ page: String, _ user: Bediener) { user.tap(user.app.buttons["Sichern"].firstMatch) { user.app.navigationBars[page].waitForNonExistence(timeout: 10) }; user.settle() }

    /// „Mein Ziel“ eintragen, ändern und löschen, direkt da, wo es steht. Es steht im Profil und auf der Karte in den Einstellungen, auch wenn jemand die Seite ohne „Sichern“ verlässt.
    func testMeinZiel() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch"])
        user.tap("Profil"); user.expect("Worauf arbeitest du hin?"); user.settle(); user.photograph("ziel-leer", in: self)
        openGoal("Worauf arbeitest du hin?", user)
        XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "Leer lässt sich nichts sichern"); XCTAssertFalse(user.app.buttons["Ziel löschen"].exists)
        user.expect("Sobald du hier einen Satz sicherst")
        user.type("Einen Halbmarathon laufen", into: goalField(user)); user.expect("Der Assistent kennt diesen Satz"); user.expect("25 von 120 Zeichen")
        user.settle(); user.photograph("ziel-eingabe", in: self); seeAboveKeyboard(user.app.buttons["Sichern"].firstMatch, "„Sichern“", user)
        user.app.typeText("\n"); XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Die Eingabetaste schließt die Tastatur nicht")
        user.expect("25 von 120 Zeichen"); save(user)
        user.expect("Einen Halbmarathon laufen"); user.settle(); user.photograph("ziel-profil", in: self)
        backFromProfile(user); user.expect("Einen Halbmarathon laufen"); user.settle(); user.photograph("ziel-einstellungen", in: self)

        // Ein geschützter Wert: Der Satz bleibt hier, und beim Schreiben sagt es die App.
        user.tap("Profil"); openGoal("Mein Ziel, ", user)
        user.type(", Ferritin über 100", into: goalField(user), at: endOfGoal(user)); user.expect("Der Assistent kennt diesen Satz nicht"); user.settle(); user.photograph("ziel-geschuetzt", in: self)
        save(user); user.expect("Ferritin über 100"); user.settle(); user.photograph("ziel-geschuetzt-profil", in: self)

        // „Abbrechen“ verwirft. Wer die Seite verlässt, verliert nichts.
        openGoal("Mein Ziel, ", user); user.type(" und mehr", into: goalField(user), at: endOfGoal(user)); user.tap("Abbrechen"); seeClosed(user)
        XCTAssertFalse(user.element("und mehr").exists, "Verworfenes wurde gesichert")
        openGoal("Mein Ziel, ", user); user.type(" halten", into: goalField(user), at: endOfGoal(user)); backFromProfile(user); user.expect("Ferritin über 100 halten")

        // Gelöscht wird erst nach der Rückfrage.
        user.tap("Profil"); openGoal("Mein Ziel, ", user); user.tap("Ziel löschen"); user.expect("Das lässt sich nicht rückgängig machen"); user.settle(); user.photograph("ziel-loeschen", in: self)
        user.tap(user.app.buttons["Löschen"].firstMatch); seeClosed(user)
        user.expect("Worauf arbeitest du hin?"); XCTAssertFalse(user.element("Halbmarathon").exists, "Das Ziel steht noch da")
    }

    /// Die Zustimmung zu Claude stammt aus der Zeit vor dem Ziel: Die App fragt beim Sichern. Ohne Ja bleibt der Satz da und wartet, danach fragt sie nicht mehr.
    func testZielAlteZustimmung() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch", "-server-nachgestellt", "text", "-zustimmung-ohne-ziel"])
        user.tap("Profil"); openGoal("Worauf arbeitest du hin?", user); user.type("Zehn Kilometer am Stück", into: goalField(user)); user.expect("Lichtstand Intelligence kennt diesen Satz erst")
        user.tap(user.app.buttons["Sichern"].firstMatch); user.expect("Darf Claude dein Ziel kennen?"); user.settle(); user.photograph("ziel-zustimmung", in: self)
        user.tap("Nur auf dem iPhone"); seeClosed(user)
        user.expect("Lichtstand Intelligence kennt dein Ziel noch nicht"); user.settle(); user.photograph("ziel-wartet", in: self)
        openGoal("Mein Ziel, ", user); user.tap(user.app.buttons["Sichern"].firstMatch); user.tap("Zustimmen"); seeClosed(user)
        user.settle(); XCTAssertFalse(user.element("Lichtstand Intelligence kennt dein Ziel noch nicht").exists, "Nach dem Ja wartet es noch")
        openGoal("Mein Ziel, ", user); user.expect("Der Assistent kennt diesen Satz"); save(user)
    }

    /// Der längste Satz in größter Schrift, beim Schreiben, im Profil und in den Einstellungen.
    func testMeinZielGross() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.tap("Profil"); openGoal("Worauf arbeitest du hin?", user)
        // 125 Zeichen sind fünf zu viel: Sie bleiben stehen, sichern lässt sich der Satz erst gekürzt.
        user.type(String(repeating: "Jeden Tag etwas mehr laufen. ", count: 4) + "Auch mehr", into: goalField(user)); user.expect("125 von 120 Zeichen")
        XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "Zu Langes lässt sich sichern"); user.settle(); user.photograph("ziel-gross-zu-lang", in: self)
        user.app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5)); user.expect("120 von 120 Zeichen"); user.settle(); user.photograph("ziel-gross-eingabe", in: self)
        // Die Schreibmarke steht am Ende, also muss die letzte Zeile frei liegen. Die Eingabetaste schließt die Tastatur, statt einen Absatz zu schreiben.
        seeAboveKeyboard(goalField(user), "Die Zeile mit der Schreibmarke", user)
        user.app.typeText("\n"); XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Die Eingabetaste schließt die Tastatur nicht")
        user.expect("120 von 120 Zeichen"); user.settle(); user.photograph("ziel-gross-fertig", in: self)
        // Ohne vorher zu blättern: Weiter unten nimmt die Liste das Feld aus dem Bild, und von dort findet der Test nicht zurück.
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe beim Schreiben: \(small.joined(separator: ", "))")
        XCTAssertTrue(user.reach(user.app.buttons["Sichern"].firstMatch), "„Sichern“ ist nicht zu erreichen"); save(user)
        user.expect("Jeden Tag etwas mehr"); user.settle(); user.photograph("ziel-gross-profil", pages: 3, in: self)
        // Die Bilder haben nach unten gerollt, der Knopf zurück steht fest.
        backFromProfile(user); user.settle(); user.photograph("ziel-gross-einstellungen", pages: 2, in: self)
    }

    /// Das Geburtsdatum steht als Zeile im Profil. Ändern und entfernen geht im Blatt dahinter.
    func testGeburtsdatum() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt"]), sheet = user.sheetTitle("Geburtsdatum")
        // Mit Komma: Auch die Karte in den Einstellungen nennt das Geburtsdatum.
        let row = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Geburtsdatum, ")).firstMatch
        user.tap("Profil"); XCTAssertTrue(user.reach(row), "Die Zeile ist nicht zu erreichen"); XCTAssertTrue(row.label.contains("Eintragen"), row.label)
        user.tap(row) { sheet.waitForExistence(timeout: 10) }
        XCTAssertFalse(user.app.buttons["Geburtsdatum entfernen"].exists, "Ohne Datum gibt es nichts zu entfernen"); user.settle(); user.photograph("geburtsdatum-blatt", in: self)
        user.tap("Übernehmen"); XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen"); user.settle(); user.photograph("geburtsdatum-profil", in: self)
        XCTAssertTrue(row.label.contains("2000"), "Das Datum steht nicht in der Zeile: \(row.label)"); XCTAssertFalse(user.element("Geburtsdatum entfernen").exists, "Entfernen steht noch auf der Seite")
        user.tap(row) { sheet.waitForExistence(timeout: 10) }
        user.settle(); user.photograph("geburtsdatum-blatt-mit", in: self); user.tap("Geburtsdatum entfernen")
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen"); XCTAssertTrue(row.label.contains("Eintragen"), row.label)
    }

    /// Ein Tipp auf den Satz macht ihn zum Feld, und die Tastatur geht von selbst auf.
    func openGoal(_ sentence: String, _ user: Bediener) {
        user.tap(user.element(sentence, in: .button)) { user.app.keyboards.firstMatch.waitForExistence(timeout: 10) }
        user.settle()
    }
    private func backFromProfile(_ user: Bediener) {
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
    }
    private func seeAboveKeyboard(_ target: XCUIElement, _ name: String, _ user: Bediener) {
        let keyboard = user.app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists, "Die Tastatur ist schon zu"); XCTAssertLessThanOrEqual(target.frame.maxY, keyboard.frame.minY + 1, "\(name) liegt unter der Tastatur")
    }
    /// Unter dem Satz steht nichts mehr zum Bearbeiten.
    func seeClosed(_ user: Bediener) { XCTAssertTrue(user.element("von 120 Zeichen").waitForNonExistence(timeout: 10), "Das Ziel wird noch bearbeitet"); user.settle() }

    /// Überschrift, Knopf und Feld heißen gleich, gemeint ist das Feld.
    func goalField(_ user: Bediener) -> XCUIElement {
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Mein Ziel' AND elementType IN {49, 52}")).firstMatch
        XCTAssertTrue(field.isThere(within: 8), "Das Feld für das Ziel fehlt")
        return field
    }
    /// Das Feld steht unter Bild und Ziel, je nach iPhone also unter dem Rand.
    func typeName(_ name: String, _ user: Bediener) {
        let field = user.app.textFields["Name"].firstMatch
        XCTAssertTrue(user.reach(field), "Das Feld für den Namen ist nicht zu erreichen"); user.type(name, into: field)
    }
    /// Hinter dem letzten Buchstaben, damit Getipptes dort landet.
    private func endOfGoal(_ user: Bediener) -> XCUICoordinate { goalField(user).coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.95)) }
    func save(_ user: Bediener) { user.tap(user.app.buttons["Sichern"].firstMatch); seeClosed(user) }

    /// Der gemerkte Maximalpuls steht mit Datum im Profil. Verworfen gilt der nächste, dann die Schätzung, und alles lässt sich zurückholen.
    func testMaximalpuls() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-hoechstpuls"])
        user.tap("Profil"); user.expectBelow("204 S/min"); user.expectBelow("Erreicht am"); user.settle(); user.photograph("maximalpuls", in: self)
        user.tap("Messwert verwerfen"); user.expect("199 S/min")
        user.tap("Messwert verwerfen"); user.expect("Geschätzt"); user.settle(); user.photograph("maximalpuls-verworfen", in: self)
        user.tap("Verworfene wieder zulassen"); user.expect("204 S/min")
    }

    /// Ohne HRV gibt es keine Erholung, aber auch keine leere Seite: Der Ring nennt VoiceOver den Grund, auf der Seite steht er ausgeschrieben.
    func testErholungOhneHRV() {
        let start = Bediener("heute", options: ["-ohne-hrv"]); start.expect("Erholung", timeout: 20); XCTAssertTrue(start.app.buttons.matching(NSPredicate(format: "label == %@ AND value == %@", "Erholung", "HRV fehlt")).firstMatch.waitForExistence(timeout: 10), "Der Ring nennt VoiceOver nicht, was fehlt"); start.settle(); start.photograph("heute-ohne-hrv", in: self)
        let page = Bediener("erholung", options: ["-ohne-hrv"]); page.expect("Keine Erholung berechnet", timeout: 20); page.expect("eine gute Messung der HRV"); page.settle()
        page.photograph("erholung-ohne-hrv", pages: 3, in: self)
    }

    /// Die drei Werte kommen als Blatt von unten. Dahinter geht alles wie auf einer Seite, und nach dem Schließen steht wieder die Übersicht da.
    func testDetailsVonHeute() {
        let user = Bediener("heute")
        for name in ["Schlaf", "Erholung", "Belastung"] {
            openRing(name, user); user.settle()
            user.photograph("blatt-\(name.lowercased())", in: self)
            closeSheet(name, user)
        }
        XCTAssertFalse(user.app.staticTexts["Heute Nacht"].exists, "„Heute Nacht“ steht noch auf der Übersicht")
    }

    /// Weiter in ein Blatt hinein und zurück, dann herunterwischen statt „Schließen“.
    func testWertBlattWeiterUndWischen() {
        let user = Bediener("heute")
        openRing("Erholung", user); user.settle()
        // Auch die Übersicht darunter nennt den Ruhepuls und hat eine Kopfleiste.
        let page = user.app.navigationBars["Ruhepuls"]
        guard let tile = user.front(user.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ruhepuls"))) else { return XCTFail("Die Kachel „Ruhepuls“ liegt nicht frei") }
        user.tap(tile) { page.waitForExistence(timeout: 10) }
        user.settle(); user.photograph("blatt-erholung-dahinter", in: self)
        guard let back = page.buttons.allElementsBoundByIndex.min(by: { $0.frame.minX < $1.frame.minX }) else { return XCTFail("„Zurück“ fehlt") }
        user.tap(back) { page.waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.app.navigationBars["Erholung"].waitForExistence(timeout: 10), "Zurück führt nicht zur Erholung"); user.settle()
        let bar = user.app.navigationBars["Erholung"], from = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        from.press(forDuration: 0.1, thenDragTo: user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(bar.waitForNonExistence(timeout: 10), "Herunterwischen schließt das Blatt nicht")
        user.expect(Bediener.written(.dateTime.month(.wide)))
    }

    /// „Dazu nachfragen“ aus dem Blatt eines Werts: Es schließt, das Gespräch geht auf, danach ist der Wert wieder da und dann die Übersicht.
    func testWertBlattNachfragen() {
        let user = Bediener("heute")
        guard let name = ["Erholung", "Schlaf"].first(where: { name in
            openRing(name, user); user.settle()
            // Die Hinweise der Übersicht darunter zählen nicht.
            if let hint = user.front(user.app.buttons.matching(identifier: "hinweis")) { user.tap(hint); return true }
            closeSheet(name, user); return false
        }) else { return XCTFail("Weder Erholung noch Schlaf haben in den Beispieldaten einen Hinweis") }
        user.settle(); user.tap("Dazu nachfragen"); user.expect("Was bedeutet der Hinweis", timeout: 20); user.settle()
        XCTAssertFalse(user.app.navigationBars[name].exists, "Das Gespräch liegt über dem Blatt des Werts")
        user.photograph("blatt-nachgefragt", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch)
        XCTAssertTrue(user.app.navigationBars[name].waitForExistence(timeout: 15), "Nach dem Gespräch kommt \(name) nicht wieder"); user.settle()
        closeSheet(name, user)
    }

    private func openRing(_ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        // Genau der Ring: Auch andere Karten nennen „Schlafdauer“ oder „Erholung“.
        let rings = user.app.buttons.matching(NSPredicate(format: "label == %@", name))
        _ = rings.firstMatch.waitForExistence(timeout: 15)
        // Der Testbaum führt auch die Ringe der Nachbartage, die neben dem Bildschirm liegen und für VoiceOver verborgen sind.
        guard let ring = rings.allElementsBoundByIndex.first(where: { user.app.frame.contains($0.frame) }) else { return XCTFail("Ring „\(name)“ ist nicht zu sehen", file: file, line: line) }
        user.tap(ring, file: file, line: line) { user.app.navigationBars[name].waitForExistence(timeout: 10) }
    }

    private func closeSheet(_ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.app.navigationBars[name].buttons["Schließen"], file: file, line: line) { user.app.navigationBars[name].waitForNonExistence(timeout: 10) }
        user.settle()
    }

    // MARK: Name

    /// In der Einrichtung ist der Name das erste Feld. Leerraum am Rand zählt nicht.
    func testNameInDerEinrichtung() {
        let user = Bediener()
        user.tap("Los geht")
        // Getippt wird auf den Rand der Karte, nicht auf das Feld.
        let name = user.app.textFields["Name"], height = user.app.textFields["Größe in cm"]
        user.type(" Kim ", into: name, at: cardEdge(beside: name, user))
        user.photograph("name-einrichtung-tastatur", in: self)
        user.app.typeText("\n")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "Die Tastatur bleibt offen")
        user.settle(); user.photograph("name-einrichtung", in: self)
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        user.tap("Erklärung zu Größe"); user.expect("Für dein Kalorienziel"); user.settle(); user.photograph("angaben-erklaerung", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        user.type("180", into: height, at: cardEdge(beside: height, user))
        user.tap(user.button("Fertig")); user.settle()
        user.tap("Weiter"); user.tap("Später"); user.tap("Weiter"); user.tap("Lichtstand öffnen")
        user.expect("Guten Tag, Kim!", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Wie heißt du?").exists, "Die App fragt, obwohl der Name da ist")
        user.photograph("name-begruessung", in: self)
    }

    /// Das Polster links in der Karte: Sie beginnt 16 Punkt vom Rand, ihr Inhalt weitere 16 daneben.
    private func cardEdge(beside field: XCUIElement, _ user: Bediener) -> XCUICoordinate {
        _ = field.waitForExistence(timeout: 8); user.settle()
        return user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 23, dy: field.frame.midY))
    }

    /// Ohne Namen fragt die Übersicht. Leerraum lässt sich nicht speichern.
    func testNameNachtragen() {
        let user = Bediener("heute", options: ["-frisch", "-eigene"])
        user.expect("Guten Tag!", timeout: 20); user.settle(); user.photograph("name-fehlt", in: self)
        user.tap("Wie heißt du?")
        let field = user.app.textFields["Name"], save = user.app.buttons["Speichern"].firstMatch
        user.type(" ", into: field)
        XCTAssertFalse(save.isEnabled, "Leerraum gilt als Name")
        user.settle(); user.photograph("name-blatt", in: self)
        field.typeText("Kim")
        user.tap(save) { save.waitForNonExistence(timeout: 10) }
        user.expect("Guten Tag, Kim!"); user.settle()
        XCTAssertFalse(user.element("Wie heißt du?").exists, "Die Frage bleibt stehen")
    }

    /// „Nicht jetzt“ gilt auch nach dem nächsten Start, und wer einen Namen hat, wird nie gefragt.
    func testNameNichtJetzt() {
        let user = Bediener("heute", options: ["-frisch", "-eigene"])
        user.tap("Wie heißt du?")
        let later = user.app.buttons["Nicht jetzt"].firstMatch
        user.tap(later) { later.waitForNonExistence(timeout: 10) }
        XCTAssertTrue(user.element("Wie heißt du?").waitForNonExistence(timeout: 5), "Die Frage bleibt stehen")
        user.settle()
        let again = Bediener("heute", options: ["-eigene"])
        again.expect("Guten Tag!", timeout: 20); again.settle()
        XCTAssertFalse(again.element("Wie heißt du?").exists, "Nach dem nächsten Start fragt die App wieder")
        let named = Bediener("heute", options: ["-frisch"])
        named.expect(Bediener.written(.dateTime.month(.wide)), timeout: 20); named.settle()
        XCTAssertFalse(named.element("Wie heißt du?").exists, "Die App fragt nach dem Namen, obwohl sie ihn kennt")
    }

    /// Unter der Begrüßung hat jede Zeile ihre ganze Tippfläche, keine ragt in die nächste.
    func testKopfOhneUeberlappung() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let cases = [(["-frisch", "-eigene", "-wetter"], "Wie heißt du?", "Bedeckt, 4 Grad in Hamburg"), (["-frisch", "-eigene", "-wetterfall", "aus"], "Wie heißt du?", "Wetter einschalten")]
        for (options, first, second) in cases {
            for size in [[], large] {
                let user = Bediener("heute", options: options + size)
                user.expect(first, timeout: 20); user.settle()
                let upper = user.element(first, in: .button).frame, lower = user.element(second, in: .button).frame, shared = upper.intersection(lower)
                XCTAssertTrue(min(upper.height, lower.height) >= 43.5, "Zu niedrig: „\(first)“ \(upper), „\(second)“ \(lower)")
                XCTAssertTrue(shared.isNull || shared.height < 0.5 || shared.width < 0.5, "„\(first)“ \(upper) und „\(second)“ \(lower) überlappen")
            }
        }
    }

    // MARK: Wetter

    /// Vor dem Einschalten steht da, was das iPhone verlässt. Danach führt die Temperatur zur Quelle.
    func testWetterEinschalten() {
        let user = Bediener("heute", options: ["-wetterfall", "aus"])
        user.tap("Wetter einschalten"); user.expect("auf etwa einen Kilometer gerundeten Standort"); user.settle()
        user.photograph("wetter-aus", in: self)
        let on = user.app.buttons["Einschalten"].firstMatch
        user.tap(on) { on.waitForNonExistence(timeout: 10) }
        user.expect("Bedeckt, 4 Grad in Hamburg"); user.settle()
        XCTAssertFalse(user.element("Quellen der Wetterdaten").exists, "Die Quelle steht noch auf der Übersicht")
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Quellen der Wetterdaten"); user.expect("Apple Weather"); user.settle()
        user.photograph("wetter-blatt", in: self)
    }

    /// Ohne Standort nennt das Blatt den Grund und den Weg, nach einem Ladefehler gibt es einen neuen Versuch.
    func testWetterFehlt() {
        let denied = Bediener("heute", options: ["-wetterfall", "gesperrt"])
        denied.settle(); denied.photograph("wetter-gesperrt", in: self)
        denied.tap("Standort gesperrt"); denied.expect("fehlt der Standort"); denied.expect("iPhone-Einstellungen öffnen"); denied.settle()
        denied.photograph("wetter-gesperrt-blatt", in: self)
        let user = Bediener("heute", options: ["-wetterfall", "fehler"])
        user.tap("Wetter nicht geladen"); user.expect("Erneut versuchen"); user.settle(); user.photograph("wetter-fehler-blatt", in: self)
        user.tap("Erneut versuchen"); user.expect("Bedeckt in Hamburg"); user.expect("Apple Weather")
    }

    /// Ein kurzer Tipp legt einen Schalter in einer Liste um, auf dem Knauf und auf der freien Bahn, in Ruhe und nachdem die Seite gerollt ist.
    /// Gemessen wird mehrmals: Im Lauf 52962334306 blieb der Tipp beide Male ohne Wirkung, in früheren Läufen nicht. Gleich nach dem Wischen darf iOS mit dem Tipp auch nur die rollende Seite anhalten, dann nennt die App es.
    func testSchalterTippen() {
        let user = Bediener("einstellungen", options: ["-wetter"]), name = "Wetter anzeigen", control = user.element(name, in: .switch)
        user.tap("Appearance"); user.expect(name, timeout: 20); user.expect("Quellen der Wetterdaten"); user.settle()
        var missed: [String] = [], caught = 0
        for round in 1...4 {
            for situation in ["in Ruhe", "nach dem Rollen", "gleich nach dem Wischen"] {
                // Im Wechsel, sonst träfe der Knauf immer nur das Ausschalten und die Bahn immer nur das Einschalten.
                for onKnob in [round % 2 == 1, round % 2 == 0] {
                    if situation != "in Ruhe" {
                        user.app.swipeUp(); user.app.swipeDown(velocity: .fast)
                        for _ in 0..<4 where !user.isReachable(control) { user.app.swipeDown(velocity: .fast) }
                    }
                    if situation != "gleich nach dem Wischen" { user.settle() }
                    guard user.isReachable(control) else { return XCTFail("Der Schalter ist nicht zu erreichen, so prüft der Test nichts") }
                    let isOn = control.value as? String == "1", share: CGFloat = onKnob == isOn ? 0.75 : 0.2
                    guard let report = user.missedFlip(name, at: share) else { continue }
                    let start = report.components(separatedBy: "; ").last { $0.contains("Beginn") } ?? ""
                    if situation == "gleich nach dem Wischen", start.contains("Seite rollt") { caught += 1; continue }
                    missed.append("Runde \(round) \(situation), \(onKnob ? "Knauf" : "Bahn"), \(isOn ? "aus" : "ein")schalten")
                }
            }
        }
        XCTContext.runActivity(named: "SCHALTER \(missed.count) von 24 ohne Wirkung, dazu \(caught) auf der rollenden Seite") { _ in }
        XCTAssertTrue(missed.isEmpty, "Ein Tipp auf den Schalter bewirkte nichts: \(missed.joined(separator: "; "))")
    }

    /// Alle vier Abschnitte unter Appearance: Jede Wahl wirkt sofort, spielt genau eine Haptik und steht nach dem Zurückkommen noch da.
    func testAppearance() {
        let user = Bediener("einstellungen", options: ["-wetter"])
        user.tap("Appearance"); user.expect("Wetter anzeigen", timeout: 20); user.expect("Quellen der Wetterdaten"); user.settle()
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        user.photograph("appearance", pages: 4, in: self)
        // Nach den Bildern steht die Seite unten, der Schalter ganz oben ist dort nicht geladen.
        for _ in 0..<6 where !user.element("Wetter anzeigen", in: .switch).exists { user.app.swipeDown() }
        user.toggle("Wetter anzeigen", until: "folgt nur der Uhrzeit")
        XCTAssertTrue(user.element("Quellen der Wetterdaten").waitForNonExistence(timeout: 10), "Ohne Wetter steht dort noch eine Quelle")
        user.settle(); user.photograph("appearance-ohne-wetter", in: self)

        for (name, sentence) in [("Himmel", "ein klarer Himmel, egal wie das Wetter ist"), ("Keine", "ein ruhiger, dunkler Grund"), ("Dünen", "die Dünen, egal wie das Wetter ist")] {
            let tile = user.app.buttons[name].firstMatch; _ = user.reach(tile)
            user.feel("Kulisse \(name)") { user.tap(tile) { user.element(sentence).waitForExistence(timeout: 10) } }
            XCTAssertTrue(tile.isSelected, "„\(name)“ ist nicht als gewählt gekennzeichnet")
        }

        let off = user.app.buttons["Ohne Glas"].firstMatch, on = user.app.buttons["Mit Glas"].firstMatch, tilt = user.element("Licht folgt der Neigung", in: .switch)
        _ = user.reach(off); user.feel("Ohne Glas") { user.tap(off) { off.isSelected } }
        XCTAssertFalse(on.isSelected, "Beide Glasarten sind gewählt")
        user.expectBelow("Nur mit Glas")
        XCTAssertFalse(tilt.isEnabled, "Ohne Glas lässt sich das Licht noch schalten"); XCTAssertEqual(tilt.value as? String, "0")
        user.settle(); user.photograph("appearance-ohne-glas", in: self)

        let bar = user.app.navigationBars["Appearance"]
        user.tap(bar.buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        user.settle(); user.photograph("appearance-ohne-glas-einstellungen", in: self)
        user.tap("Appearance"); user.expect("Wetter anzeigen"); user.settle()
        XCTAssertTrue(user.app.buttons["Dünen"].firstMatch.isSelected, "Die Kulisse ist nach dem Zurückkommen vergessen")
        _ = user.reach(on); XCTAssertTrue(off.isSelected, "„Ohne Glas“ ist nach dem Zurückkommen vergessen")
        // Die eigene Wahl beim Licht hat die Sperre überstanden.
        user.tap(on) { on.isSelected }
        user.expectBelow("Der Glanz auf dem Glas wandert")
        XCTAssertTrue(tilt.isEnabled, "Mit Glas ist das Licht noch gesperrt"); XCTAssertEqual(tilt.value as? String, "1")
    }

    /// „Transparenz reduzieren“ und „Bewegung reduzieren“ sperren, was dann nichts bewirkt, und nennen den Grund.
    func testAppearanceGesperrt() {
        for (option, sentence, locksGlass) in [("-transparenz-reduziert", "Nur mit Glas", true), ("-bewegung-reduziert", "Deshalb bleibt das Licht ruhig", false)] {
            let user = Bediener("einstellungen", options: [option])
            user.tap("Appearance"); user.expect("Wetter anzeigen", timeout: 20)
            let off = user.app.buttons["Ohne Glas"].firstMatch; _ = user.reach(off)
            XCTAssertEqual(off.isEnabled, !locksGlass, "\(option): Die Glasoptik"); XCTAssertEqual(off.isSelected, locksGlass, "\(option): „Ohne Glas“")
            if locksGlass { user.expectBelow("Deshalb gilt hier „Ohne Glas“") }
            user.expectBelow(sentence)
            let tilt = user.element("Licht folgt der Neigung", in: .switch)
            XCTAssertFalse(tilt.isEnabled, "\(option): Das Licht lässt sich noch schalten"); XCTAssertEqual(tilt.value as? String, "0")
            user.settle(); user.photograph("appearance\(option)", in: self)
        }
    }

    /// Ohne Standort und nach einem Ladefehler steht der Grund unter dem Schalter, mit dem Weg heraus.
    func testAppearanceWetterFehlt() {
        let denied = Bediener("einstellungen", options: ["-wetterfall", "gesperrt"])
        denied.tap("Appearance"); denied.expect("fehlt der Standort", timeout: 20); denied.expect("iPhone-Einstellungen öffnen"); denied.settle()
        XCTAssertFalse(denied.element("Quellen der Wetterdaten").exists, "Ohne Wetter steht dort eine Quelle")
        denied.photograph("appearance-wetter-gesperrt", in: self)
        denied.expectBelow("folgt nur der Uhrzeit")
        let user = Bediener("einstellungen", options: ["-wetterfall", "fehler"])
        user.tap("Appearance"); user.expect("ließ sich nicht laden", timeout: 20); user.settle(); user.photograph("appearance-wetter-fehler", in: self)
        user.expectBelow("folgt nur der Uhrzeit")
        let retry = user.app.buttons["Erneut versuchen"].firstMatch; _ = user.reach(retry); user.tap(retry); user.expect("Quellen der Wetterdaten")
        XCTAssertFalse(user.element("ließ sich nicht laden").exists, "Der Fehler steht nach dem Laden noch da")
    }

    /// Auf Fitness führt die Temperatur auch zur Quelle.
    func testWetterAufFitness() {
        let user = Bediener("training", options: ["-wetter"])
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Quellen der Wetterdaten")
    }
}
