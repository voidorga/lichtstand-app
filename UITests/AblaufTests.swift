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
        user.photograph("ablauf-start-ende", in: self)
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("leer-\(tab)", pages: 4, in: self)
        }
    }

    /// Geht durch den echten Rechte-Dialog von iOS und lädt danach aus Apple Health.
    func testAppleHealthVerbinden() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Zugriff erlauben")
        // Der Dialog gehört iOS und folgt der Sprache des Geräts, nicht der App.
        user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-dialog", self))
        user.tapFirst(["Allow", "Erlauben"])
        Thread.sleep(forTimeInterval: 3)
        user.photograph("health-danach", in: self)
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("health-\(tab)", in: self)
        }
    }

    func testErsterStartMitBeispieldaten() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später")
        user.tap("Mit Beispieldaten ansehen")
        user.expect("Erholung", timeout: 20)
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
            let first = user.app.buttons["Wasser"].firstMatch, settings = user.element("Einstellungen", in: .button)
            XCTAssertTrue(settings.waitForExistence(timeout: 20), "„Einstellungen“ fehlt\(suffix)")
            let ring = user.app.scrollViews.buttons.matching(NSPredicate(format: "label CONTAINS 'Erholung'")).firstMatch
            XCTAssertTrue(ring.waitForExistence(timeout: 30), "Der Ring „Erholung“ fehlt\(suffix)")
            user.open(tab: "Eintragen")
            XCTAssertTrue(first.waitForExistence(timeout: 10), "Das Menü geht nicht auf\(suffix)"); user.settle()
            user.photograph("plus-menue\(suffix)", in: self)
            XCTAssertFalse(user.app.navigationBars["Eintragen"].exists, "Das Menü hat wieder eine Kopfleiste\(suffix)")
            for name in ["Wasser", "Koffein", "Mahlzeit", "Training", "Gewicht", "Stimmung", "250 ml Wasser eintragen", "500 ml Wasser eintragen", "Filterkaffee mit 90 mg Koffein eintragen"] {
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

    func testWegJetzt() { measure("jetzt") }
    func testWegNachricht() { measure("nachricht") }
    func testWegListe() { measure("liste") }
    func testWegDeckel() { measure("deckel") }
    func testWegOhne() { measure("ohne") }

    /// Wegwerf: zwanzig Doppeltipps auf das X, alles ins Protokoll. Fehlt das Plus, folgt, was es zurückbringt.
    private func measure(_ way: String) {
        continueAfterFailure = true
        let user = Bediener("heute", options: ["-menue-weg", "-plus-weg", way]), first = user.app.buttons["Wasser"].firstMatch, bar = user.app.tabBars.firstMatch
        let report = user.app.descendants(matching: .any)["menueweg"].firstMatch, plus = bar.buttons["Eintragen"], cross = bar.buttons["Schließen"]
        user.settle()
        let size = user.app.frame, place = plus.frame
        let spot = user.app.coordinate(withNormalizedOffset: CGVector(dx: place.midX / size.width, dy: place.midY / size.height))
        func state() -> String { plus.exists ? "plus" : cross.exists ? "X" : "FEHLT" }
        XCTFail("WEG \(way) 0: vorher \(state()) | \(report.label)")
        for round in 1...20 {
            user.tap(spot); _ = first.waitForExistence(timeout: 5); Thread.sleep(forTimeInterval: 1)
            let opened = first.exists, before = state()
            guard opened else { XCTFail("WEG \(way) \(round): GEHT NICHT AUF, Leiste \(before) | \(report.label)"); continue }
            // Über den Ort, damit es auch weitergeht, wenn der Knopf für den Test fehlt.
            spot.doubleTap(); Thread.sleep(forTimeInterval: 2)
            let after = state()
            XCTFail("WEG \(way) \(round): offen \(before) danach \(after) menue \(first.exists) | \(after == "plus" ? "" : report.label)")
            guard after == "FEHLT" else { continue }
            Thread.sleep(forTimeInterval: 3); var steps = ["gewartet:" + state()]
            user.tap(spot); Thread.sleep(forTimeInterval: 1.5); steps.append("angetippt:" + state() + ":menue\(first.exists)")
            user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))); Thread.sleep(forTimeInterval: 1.5); steps.append("daneben:" + state() + ":menue\(first.exists)")
            user.tap(bar.buttons["Journal"]); Thread.sleep(forTimeInterval: 1.5); steps.append("journal:" + state())
            user.tap(bar.buttons["Übersicht"]); Thread.sleep(forTimeInterval: 1.5); steps.append("zurueck:" + state())
            XCTFail("WEG \(way) \(round) RUECKWEG: \(steps.joined(separator: " "))")
        }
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
        for (name, title, close) in [("Wasser", "Wasser", "Fertig"), ("Koffein", "Koffein", "Fertig"), ("Mahlzeit", "Essen eintragen", "Fertig"), ("Training", "Training eintragen", "Abbrechen")] {
            user.openEntry(name, title: title); user.settle()
            user.photograph("plus-\(name)", in: self)
            user.tap(user.app.navigationBars[title].buttons[close])
            XCTAssertTrue(user.app.navigationBars[title].waitForNonExistence(timeout: 8), "„\(title)“ schließt nicht"); user.settle()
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
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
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
        user.tap(row) { user.app.navigationBars["Wasser"].waitForExistence(timeout: 10) }
        user.tap("500 ml"); user.expect("500 ml Wasser eingetragen"); user.tap("Fertig"); user.settle()
        user.expectWater("750 ml")
        user.tap(undo); user.expect("250 ml Wasser gelöscht")
        user.expectWater("500 ml")
        user.photograph("plus-rueckgaengig-danach", in: self)
    }

    /// Zwei schnelle Tipps auf eine Kapsel tragen einmal ein.
    func testPlusDoppeltippAufKapsel() {
        let user = Bediener(options: ["-meldung-steht"])
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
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
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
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
        user.tap(user.app.buttons["Stimmung"].firstMatch) { user.app.navigationBars["Stimmung"].waitForExistence(timeout: 10) }
        user.expect("Eintrag für gestern")
        user.photograph("mitternacht-plus-blatt", in: self)
    }

    /// Eigene Einträge dürfen durch den Demo-Modus weder verschwinden noch mit den Beispieldaten vermischt werden.
    func testEigenerEintragUeberlebtDemoModus() {
        let user = Bediener()
        user.tap("Los geht"); user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expectWater("250 ml")
        user.open(tab: "Übersicht")
        switchDemo(user)
        user.expect("Du siehst Beispieldaten", timeout: 20)
        user.photograph("ablauf-demo-an", in: self)
        switchDemo(user)
        user.expectWater("250 ml")
        user.photograph("ablauf-demo-aus", in: self)
    }

    private func switchDemo(_ user: Bediener) {
        user.tap("Einstellungen")
        user.toggle("Demo-Modus")
        XCTAssertTrue(user.app.navigationBars["Einstellungen"].waitForNonExistence(timeout: 10), "Der Demo-Modus schaltet nicht um")
        user.settle()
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

    func testKrafttrainingVonAnfangBisEnde() {
        let user = Bediener("training", options: ["-meldung-steht"])
        user.tap("Ganzkörper A starten")
        user.expect("Beenden")
        user.photograph("ablauf-kraft-start", pages: 2, in: self)
        user.app.swipeDown(velocity: .fast)
        user.tap("Satz 1 erledigt")
        user.photograph("ablauf-kraft-pause", in: self)
        user.tap("Pause überspringen")
        user.tap("Beenden")
        user.photograph("ablauf-kraft-ende", pages: 2, in: self)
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
        XCTAssertTrue(field.waitForExistence(timeout: 15))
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

    func testEinstellungenUnterseiten() {
        let user = Bediener("einstellungen")
        for (row, name) in [("Profil", "profil"), ("Apple Health", "health"), ("Assistent", "assistent"), ("Wie wird gerechnet", "rechnung"), ("Datenquellen", "quellen")] {
            user.tap(row)
            Thread.sleep(forTimeInterval: 0.8)
            user.photograph("einstellungen-\(name)", pages: name == "rechnung" ? 6 : 2, in: self)
            user.tap(user.app.navigationBars.buttons.firstMatch)
        }
        user.tap("Wie wird gerechnet"); user.tap("Erholung")
        user.settle(); user.photograph("einstellungen-rechnung-thema", pages: 2, in: self)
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
        user.expect("Du siehst Beispieldaten")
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
        user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
        user.tap("Weiter"); user.tap("Später"); user.tap("Lichtstand öffnen")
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

    /// „Nicht jetzt“ gilt auch nach dem nächsten Start, und mit Beispieldaten fragt die App nie.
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
        let demo = Bediener("heute", options: ["-frisch"])
        demo.expect("Du siehst Beispieldaten", timeout: 20)
        XCTAssertFalse(demo.element("Wie heißt du?").exists, "Mit Beispieldaten fragt die App nach dem Namen")
    }

    /// Unter der Begrüßung hat jede Zeile ihre ganze Tippfläche, keine ragt in die nächste.
    func testKopfOhneUeberlappung() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        let cases = [(["-wetterfall", "aus"], "Wetter einschalten", "Du siehst Beispieldaten"), (["-wetter"], "Bedeckt, 4 Grad in Hamburg", "Du siehst Beispieldaten"),
                     (["-frisch", "-eigene", "-wetterfall", "aus"], "Wie heißt du?", "Wetter einschalten")]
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
        XCTAssertFalse(user.element("Wetterdaten von Open-Meteo.com").exists, "Die Quelle steht noch auf der Übersicht")
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Wetterdaten von Open-Meteo.com"); user.expect("Lizenz CC BY 4.0"); user.settle()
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
        user.tap("Erneut versuchen"); user.expect("Bedeckt in Hamburg"); user.expect("Lizenz CC BY 4.0")
    }

    /// Auf Fitness führt die Temperatur auch zur Quelle.
    func testWetterAufFitness() {
        let user = Bediener("training", options: ["-wetter"])
        user.tap("Bedeckt, 4 Grad in Hamburg"); user.expect("Wetterdaten von Open-Meteo.com")
    }
}
