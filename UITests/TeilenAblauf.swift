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
            save(user); allowLibrary(user)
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
        // Woran das Blatt von iOS zu erkennen ist, ändert Apple. Sicher ist nur: Es liegt über der Seite. Gefragt wird das X oben, denn „Teilen“ ist schon gesperrt, solange das Bild entsteht.
        let close = user.app.navigationBars["Teilen"].buttons["Schließen"].firstMatch
        XCTAssertTrue(close.isHittable, "Das X ist schon vorher verdeckt, so prüft es nichts")
        let button = user.app.descendants(matching: .any)["leiste-unten"].buttons["Teilen"].firstMatch
        user.tap(button) { close.wait(for: \.isHittable, toEqual: false, timeout: 20) }; user.settle()
        XCTAssertFalse(close.isHittable || button.isHittable, "Das Blatt von iOS ist nicht da")
        user.photograph("teilen-blatt", in: self)
        // Je nach iPhone beginnt es höher oder tiefer.
        for start in [0.6, 0.45, 0.3, 0.12] where !close.isHittable { user.drag(from: start, to: 0.98, x: 0.5); _ = close.wait(for: \.isHittable, toEqual: true, timeout: 5) }
        XCTAssertTrue(close.isHittable && button.isHittable, "Das Blatt von iOS geht nicht zu"); user.settle()
        closeShare(user)
        XCTAssertFalse(user.element("Geteiltes Bild von").exists, "Abgebrochen und trotzdem am Training")
    }

    /// Auf einem fast weißen Foto ist weißer Text nur mit Schatten zu lesen. Vorschau und fertiges Bild werden Feld für Feld verglichen.
    func testTeilenSchatten() {
        let user = Bediener("trainingMitFotos", options: ["-meldung-steht", "-bild-probe", "hell"])
        user.expect("Foto von", timeout: 20); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
        choose("A", user); user.photograph("teilen-hell-vorschau", in: self)
        let shown = fields(preview("A", user), user)
        save(user); allowLibrary(user); Bediener.release(.meldung); _ = user.element("Bild gesichert").waitForNonExistence(timeout: 10); user.settle()
        closeShare(user); user.expect("Geteiltes Bild von")
        let shared = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Geteiltes Bild von'")).firstMatch
        user.tap(shared) { user.app.buttons["Nochmal teilen"].firstMatch.waitForExistence(timeout: 10) }; user.settle()
        user.photograph("teilen-hell-fertig", in: self)
        let done = fields(user.app.images.matching(NSPredicate(format: "label BEGINSWITH 'Geteiltes Bild von'")).firstMatch, user)
        guard shown.count == Self.columns * Self.rows, done.count == shown.count else { XCTFail("Kein Bild zum Vergleichen"); return }

        // Die Ecken sind verschieden rund, der Rand zählt deshalb nicht mit.
        let inside = shown.indices.filter { (1..<Self.columns - 1).contains($0 % Self.columns) && (2..<Self.rows - 2).contains($0 / Self.columns) }
        let apart = inside.map { abs(shown[$0] - done[$0]) }.reduce(0, +) / Double(inside.count)
        XCTAssertLessThan(apart, 3, "Vorschau und fertiges Bild sehen verschieden aus")
        // Der Grund ist überall gleich hell. Ohne Schatten wäre kein Feld am Titel dunkler, weißer Text macht es nur heller.
        let title = inside.filter { (Self.rows * 54 / 100...Self.rows * 66 / 100).contains($0 / Self.columns) }
        let ground = shown[2 * Self.columns + Self.columns / 2], dark = (title.map { shown[$0] }.min() ?? 0, title.map { done[$0] }.min() ?? 0)
        XCTAssertGreaterThan(ground, 200, "Das Foto ist nicht hell, so prüft das Bild nichts")
        // Im Nachbau war das dunkelste Feld mit Schatten 9,7 bis 14,2 dunkler, ohne genau 0.
        XCTAssertGreaterThan(ground - dark.0, 5, "Der Vorschau fehlt der Schatten am Titel")
        XCTAssertGreaterThan(ground - dark.1, 5, "Dem fertigen Bild fehlt der Schatten am Titel")
        XCTAssertLessThan(abs(dark.0 - dark.1), 8, "Der Schatten ist verschieden stark: Vorschau \(dark.0), fertig \(dark.1)")
    }

    /// „Bild sichern“ und sofort zu: Es läuft zu Ende, und ein Grund steht dann über der App. Das Sichern wartet, bis die Seite zu ist.
    func testTeilenSofortZu() {
        for isDenied in [false, true] {
            let user = Bediener("trainingMitFotos", options: Self.photos + ["-sichern-haelt"] + (isDenied ? ["-fotos-verboten"] : []))
            user.expect("Foto von", timeout: 20); user.settle()
            user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
            save(user); closeShare(user); Bediener.release(.bild)
            let result = isDenied ? "Erlaub Lichtstand in den Einstellungen" : "Geteiltes Bild von"
            allowLibrary(user, until: result)
            XCTAssertTrue(user.element(result).waitForExistence(timeout: 10), isDenied ? "Der Fehler nach dem Schließen fehlt" : "Das Sichern bricht mit dem Schließen ab")
            user.settle(); user.photograph(isDenied ? "teilen-zu-fehler" : "teilen-zu-gesichert", in: self)
        }
    }

    /// Ein großes Foto sichern und sofort zu: Der Satz zur Frist und der Grund, warum es nicht ging, stehen dann über der App.
    func testFotoSofortZu() {
        let user = Bediener("trainingMitFotos", options: Self.photos + ["-sichern-haelt", "-fotos-verboten"])
        let tile = user.element("Foto von", in: .button), save = user.app.buttons["Sichern"].firstMatch, runs = user.element("Wird gesichert"), hint = user.app.alerts["Hinweis"]
        user.expect("Foto von", timeout: 20); user.settle(); _ = user.reach(tile)
        user.tap(tile) { save.waitForExistence(timeout: 10) }; user.settle()
        user.tap(save) { runs.waitForExistence(timeout: 8) }; user.settle()
        guard let close = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("„Schließen“ fehlt am großen Foto") }
        user.tap(close) { save.waitForNonExistence(timeout: 8) }; user.settle()
        XCTAssertFalse(hint.exists, "Der Hinweis steht schon vor der Frist da")

        Bediener.release(.frist); seeHint("Das Sichern dauert ungewöhnlich lange", "foto-zu-frist", user)
        Bediener.release(.bild); seeHint("Erlaub Lichtstand in den Einstellungen", "foto-zu-fehler", user)
    }

    /// Der Satz zur Frist steht genau einmal da, egal ob auf dem großen Foto oder auf der Fotoseite darunter gesichert wurde. Wer noch einmal tippt, bekommt ihn dorthin.
    func testFristGenauEinmal() {
        for startsBig in [true, false] {
            let user = Bediener("trainingsfotos", options: Self.photos + ["-sichern-haelt", "-fotos-verboten"])
            let late = user.element("Das Sichern dauert ungewöhnlich lange"), runs = user.element("Wird gesichert"), hint = user.app.alerts["Hinweis"], place = startsBig ? "gross" : "liste"
            user.expect("Foto von", timeout: 20); user.settle()
            if startsBig { openBig(user); saveBig(user); XCTAssertTrue(runs.waitForExistence(timeout: 8)); user.settle(); closeBig(user) } else { saveInList(user); XCTAssertTrue(runs.waitForExistence(timeout: 8)); user.settle(); openBig(user) }

            user.feel("Satz zur Frist über der App") { Bediener.release(.frist); _ = hint.waitForExistence(timeout: 10) }
            seeHint("Das Sichern dauert ungewöhnlich lange", "frist-einmal-\(place)", user)
            XCTAssertFalse(late.exists, "Der Satz steht auch noch auf einer Seite")
            if startsBig { saveInList(user) } else { saveBig(user) }
            XCTAssertTrue(late.waitForExistence(timeout: 8), "Nach dem zweiten Tipp steht nicht da, warum nichts geschieht"); user.settle(); user.photograph("frist-einmal-\(place)-danach", in: self)
            XCTAssertFalse(hint.exists, "Der Satz steht auf der Seite und über der App")

            Bediener.release(.bild); seeHint("Erlaub Lichtstand in den Einstellungen", "frist-einmal-\(place)-fehler", user)
            XCTAssertFalse(late.exists, "Die Antwort ist da, und der Satz steht noch da")
            if !startsBig { closeBig(user) }
            XCTAssertFalse(user.app.alerts.firstMatch.exists, "Der Grund kommt noch einmal")
        }
    }

    /// Unter der Teilen-Seite liegt das große Foto noch offen da, zu sehen ist es nicht: Der Grund steht über der App und nur einmal.
    func testFehlerUnterTeilen() {
        let user = Bediener("trainingsfotos", options: Self.photos + ["-sichern-haelt", "-fotos-verboten"])
        user.expect("Foto von", timeout: 20); user.settle()
        openBig(user); saveBig(user); XCTAssertTrue(user.element("Wird gesichert").waitForExistence(timeout: 8)); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; user.settle()
        Bediener.release(.bild); seeHint("Erlaub Lichtstand in den Einstellungen", "teilen-darunter-fehler", user)
        closeShare(user)
        XCTAssertFalse(user.app.alerts.firstMatch.exists, "Zurück am Foto kommt der Grund noch einmal")
    }

    /// Die Fotos-App antwortet lange nicht: Die Seite sagt es und lässt sich wieder bedienen, und ein zweiter Tipp schickt das Bild nicht noch einmal los.
    /// Kommt es doch noch an, steht genau das Bild von damals einmal am Training, auch wenn inzwischen ein anderes zu sehen ist.
    func testTeilenHaengt() {
        let user = Bediener("trainingMitFotos", options: Self.photos + ["-sichern-haelt"]), late = user.element("Das Sichern dauert ungewöhnlich lange"), runs = user.element("Wird gesichert")
        user.expect("Foto von", timeout: 20); user.settle()
        user.tap(user.app.buttons["Teilen"].firstMatch) { user.element("Das steht auf dem Bild").waitForExistence(timeout: 10) }; seeReady(user)
        save(user); XCTAssertTrue(runs.waitForExistence(timeout: 8), "Beim Sichern steht nichts da"); user.settle(); user.photograph("teilen-wird-gesichert", in: self)
        XCTAssertFalse(late.exists, "Der Satz steht schon vor der Frist da")

        Bediener.release(.frist); XCTAssertTrue(late.waitForExistence(timeout: 10), "Nach der Frist steht kein Grund da"); user.settle(); user.photograph("teilen-haengt", in: self); seeSmall(user, "wenn das Sichern hängt")
        XCTAssertFalse(runs.exists, "„Wird gesichert“ und der Satz zugleich")
        user.tap("Bild sichern"); user.settle()
        XCTAssertTrue(late.exists && !runs.exists, "Der zweite Tipp sichert noch einmal")
        user.tap(user.app.buttons["Ohne Foto"].firstMatch) { user.app.buttons["Kopieren"].firstMatch.waitForExistence(timeout: 10) }

        Bediener.release(.bild); allowLibrary(user)
        XCTAssertFalse(late.exists, "Gesichert, und der Satz steht noch da"); Bediener.release(.meldung)
        closeShare(user)
        let shared = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Geteiltes Bild von'"))
        XCTAssertTrue(shared.firstMatch.waitForExistence(timeout: 8), "Das späte Bild fehlt am Training")
        XCTAssertEqual(shared.count, 1, "Das späte Bild steht mehrmals am Training")
        user.tap(shared.firstMatch) { user.app.buttons["Nochmal teilen"].firstMatch.waitForExistence(timeout: 10) }; user.settle(); user.photograph("teilen-haengt-fertig", in: self)
    }

    /// Kein Platz für die Kopie am Training: Das Bild ist trotzdem draußen, und genau das steht da, nie beides zugleich.
    func testTeilenOhnePlatz() {
        let user = Bediener("trainingTeilen", options: Self.photos + ["-foto-voll"])
        user.expect("Das steht auf dem Bild", timeout: 20); seeReady(user)
        let saved = "Das Bild liegt in deinen Fotos.", copied = "Das Bild ist kopiert."
        save(user); allowLibrary(user, until: saved); user.expect(saved); user.settle()
        XCTAssertFalse(user.element("Bild gesichert").exists, "Gesichert und nicht gesichert zugleich")
        user.photograph("teilen-ohne-platz", in: self)
        user.tap("Kopieren"); user.expect(copied); user.settle()
        XCTAssertFalse(user.element("Kopiert", in: .button).exists, "„Kopiert“, obwohl darüber steht, dass etwas fehlt")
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
        finishTraining(user)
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

    /// Auslösen und die Abschlusskamera sofort zu: Das Foto kommt trotzdem ans Training, oder der Grund steht über der App. Die Teilen-Seite geht deshalb nie von selbst auf, auch später nicht.
    func testAbschlussfotoSofortZu() {
        for isFull in [true, false] {
            let user = Bediener("training", options: Self.photos + ["-ausloeser-haelt"] + (isFull ? ["-foto-voll"] : []))
            let shutter = user.app.buttons["ausloeser"].firstMatch, share = user.element("Das steht auf dem Bild"), hint = user.app.alerts["Hinweis"]
            finishTraining(user)
            func open() { user.tap(user.element("Abschlussfoto", in: .button)) { shutter.waitForExistence(timeout: 10) }; user.settle() }
            func close() {
                guard let close = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("„Schließen“ fehlt an der Kamera") }
                user.tap(close) { shutter.waitForNonExistence(timeout: 8) }; user.settle()
            }
            open(); user.tap(shutter) { shutter.wait(for: \.isEnabled, toEqual: false, timeout: 8) }; close()
            XCTAssertFalse(hint.exists || user.element("Foto von").exists, "Das Foto ist schon vor dem Schließen fertig, so prüft es nichts")
            if isFull {
                user.feel("Grund nach dem Schließen der Kamera") { Bediener.release(.bild); _ = hint.waitForExistence(timeout: 15) }
                seeHint("Das Bild ließ sich nicht sichern", "abschluss-zu-fehler", user)
                XCTAssertFalse(user.element("Foto von").exists, "Nicht gesichert und trotzdem am Training")
            } else {
                Bediener.release(.bild)
                XCTAssertTrue(user.element("Foto von").waitForExistence(timeout: 15), "Das Foto fehlt am Training"); user.settle()
                XCTAssertFalse(share.exists, "Nach dem Schließen geht die Teilen-Seite auf")
                user.photograph("abschluss-zu-gesichert", in: self)
                open(); close()
                XCTAssertFalse(share.waitForExistence(timeout: 3), "Nach dem Abbrechen geht die Teilen-Seite mit dem alten Foto auf")
            }
        }
    }

    // MARK: Hilfen

    /// Ein Satz, beendet und gesichert: Der Abschluss steht da.
    private func finishTraining(_ user: Bediener) {
        user.startTraining("Ganzkörper A"); user.expect("Training ändern"); user.settle()
        user.tap("Aufwärmsatz 1 starten"); user.tap("Satz abhaken"); user.expect("Pause läuft"); user.settle()
        user.tap("Fertig")
        let question = user.app.alerts["Training beenden?"]
        XCTAssertTrue(question.waitForExistence(timeout: 8)); user.settle()
        user.tap(question.buttons["Beenden und sichern"]) { user.element("Wie anstrengend war es?").waitForExistence(timeout: 10) }; user.settle()
        user.tap("Training sichern"); user.expect("Training ansehen"); user.settle()
    }
    /// Der Hinweis über der App. Danach ist er zu.
    private func seeHint(_ text: String, _ name: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let hint = user.app.alerts["Hinweis"]
        guard hint.waitForExistence(timeout: 10) else { return XCTFail("Der Hinweis „\(text)“ über der App fehlt", file: file, line: line) }
        user.expect(text, file: file, line: line); user.settle(); user.photograph(name, in: self)
        user.tap(hint.buttons["Verstanden"], file: file, line: line) { hint.waitForNonExistence(timeout: 8) }; user.settle()
    }
    private func openBig(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        user.tap(user.element("Foto von", in: .button), file: file, line: line) { user.app.buttons["Sichern"].firstMatch.waitForExistence(timeout: 10) }; user.settle()
    }
    private func closeBig(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        guard let close = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("„Schließen“ fehlt am großen Foto", file: file, line: line) }
        user.tap(close, file: file, line: line) { user.app.buttons["Sichern"].firstMatch.waitForNonExistence(timeout: 8) }; user.settle()
    }
    /// Was danach dasteht, prüft der Aufrufer.
    private func saveBig(_ user: Bediener) { user.tap(user.app.buttons["Sichern"].firstMatch) }
    private func saveInList(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let item = user.app.buttons["In Fotos sichern"].firstMatch
        user.tap(user.app.buttons["Foto sichern oder löschen"].firstMatch, file: file, line: line) { item.waitForExistence(timeout: 8) }; user.settle()
        user.tap(item, file: file, line: line) { item.waitForNonExistence(timeout: 8) }
    }
    private func preview(_ letter: String, _ user: Bediener) -> XCUIElement { user.app.descendants(matching: .any)["teilbild-\(letter)"].firstMatch }
    private func choose(_ letter: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let dots = user.app.buttons["overlay-wahl"].firstMatch
        // Jeder Tipp zeigt das nächste.
        for _ in 0..<3 where dots.label != "Overlay \(letter)" {
            let old = dots.label
            user.tap(dots, file: file, line: line) { XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", old), object: dots)], timeout: 8) == .completed }
            user.settle()
        }
        XCTAssertEqual(dots.label, "Overlay \(letter)", file: file, line: line)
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
    /// „Bild sichern“ wirkt: Es läuft, ist schon fertig oder nennt einen Grund. Sonst ist der Test hier rot mit „bewirkte nichts“. Hängt danach das Sichern, wird es erst `allowLibrary`.
    private func save(_ user: Bediener, file: StaticString = #filePath, line: UInt = #line) {
        let signs = ["Wird gesichert", "Bild gesichert", "Nicht gesichert", "Kein Zugriff auf Fotos", "Das Sichern dauert", "Das Bild liegt in deinen Fotos"].map { "label CONTAINS '\($0)'" }.joined(separator: " OR ")
        user.tap(user.app.buttons["Bild sichern"].firstMatch, file: file, line: line) { user.app.descendants(matching: .any).matching(NSPredicate(format: signs)).firstMatch.waitForExistence(timeout: 20) }
    }
    /// Beim ersten Mal fragt iOS. Dann antwortet der Test wie ein Mensch. Kommt `text` danach nicht, ist der Test hier rot, mit Bild und Grund.
    private func allowLibrary(_ user: Bediener, until text: String = "Bild gesichert", file: StaticString = #filePath, line: UInt = #line) {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard"), done = user.element(text), end = Date().addingTimeInterval(60)
        let allow = system.alerts.buttons.matching(NSPredicate(format: "label IN {'Erlauben', 'Hinzufügen erlauben', 'OK', 'Allow'}")).firstMatch
        while Date() < end, !done.exists { if allow.exists { allow.tap() }; Thread.sleep(forTimeInterval: 0.5) }
        for sign in ["Wird gesichert", "Das Sichern dauert"] where !done.exists && user.element(sign).exists { XCTFail("Der Tipp wirkte, aber das Sichern hängt, es steht noch „\(sign)“ da", file: file, line: line) }
        user.expect(text, file: file, line: line)
    }
    private static let columns = 12, rows = 24
    /// Mittlere Helligkeit in jedem Feld eines Bilds in 9:16, das ganz und mittig in `element` steht, Zeile für Zeile.
    private func fields(_ element: XCUIElement, _ user: Bediener) -> [Double] {
        guard element.waitForExistence(timeout: 8), let picture = user.app.screenshot().image.cgImage else { return [] }
        let frame = element.frame, scale = CGFloat(picture.width) / user.app.frame.width, width = min(frame.width, frame.height * 9 / 16), height = width * 16 / 9
        let area = CGRect(x: frame.midX - width / 2, y: frame.midY - height / 2, width: width, height: height).applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        guard let part = picture.cropping(to: area) else { return [] }
        var bytes = [UInt8](repeating: 0, count: part.width * part.height)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
            return true
        }
        guard isDrawn else { return [] }
        var sums = [Int](repeating: 0, count: Self.columns * Self.rows), counts = sums
        for y in 0..<part.height { for x in 0..<part.width {
            let field = y * Self.rows / part.height * Self.columns + x * Self.columns / part.width
            sums[field] += Int(bytes[y * part.width + x]); counts[field] += 1
        } }
        return zip(sums, counts).map { Double($0) / Double(max($1, 1)) }
    }
    private func seeSmall(_ user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let small = user.smallTargets()
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe \(place): \(small.joined(separator: ", "))", file: file, line: line)
    }
}
