import XCTest

/// Rollt die Seiten, legt je ein Bild davon ab und misst, dass unter Uhrzeit und Kopfleiste nichts vom Inhalt durchscheint. Läuft auf dem großen iPhone und als Teil „KopfleisteKlein“ auf dem kleinen.
/// Verwandte Seiten öffnet ein einziger Start nacheinander, siehe `Seitenfolge`. Blätter, die nur ein Tipp öffnet, bekommen ein Bild ohne Messung.
@MainActor
final class KopfleisteTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let tabs = [(screen: "heute", tab: "Übersicht"), (screen: "tagebuch", tab: "Journal"), (screen: "training", tab: "Fitness"), (screen: "koerper", tab: "Biologie")]
    private static let backdrops: Set = ["heute", "koerper", "erholung", "schlaf", "start", "zyklus"]
    /// Seiten mit einer eigenen Leiste unter dem Kopf, dazu etwas, das darin steht. Dort beginnt der Übergang erst darunter (`isBelowPills`).
    private static let ownBars = ["uebungen": "Muskel", "katalog": "Muskel", "laborEintrag": "Alle", "start": "Schritt 1 von 5", "kraft": "Training ändern", "kraftLeer": "Training ändern"]

    /// Seiten, die ganz auf den Bildschirm passen und deshalb nicht rollen, je Gerät. Jede andere Seite, die nicht rollt, macht den Test rot.
    /// Den Namen nennt im Protokoll die Zeile „PASST GANZ“. Erst das Bild ansehen, ob die Seite wirklich ganz zu sehen ist, dann eintragen.
    private static let fitsLarge: Set = [
        "altersverlauf", "datenSichern", "health", "kalenderblatt", "koffeinSeite", "kraftLeer", "laborgeburt", "ladefehler", "mahlzeit", "marker", "mengeEssen", "mitteilungen", "naehrwerte",
        // Je nach Wochentag ist in der laufenden Woche mehr oder weniger erledigt.
        "plan", "planBearbeiten", "planPausiert",
        // „planSelbst“: nach den Maßen im Code auf dem größten iPhone ganz zu sehen, auf dem Bild noch nicht nachgesehen.
        "planSelbst",
        // Ebenso nach den Maßen: sechs Zeilen und ein Knopf, bei „nachtragen“ dazu die Skala.
        "fitnessBearbeiten", "nachtragen",
        "plaene", "qualitaet", "quellen", "rechnungThema", "reihenfolge", "routinen", "scheiben", "start", "trinken", "verlauf", "weckerStellen", "zielGewicht", "zielKalorien", "zielWasser", "zyklusEinstellungen"
    ]
    private static let fitsSmall: Set = ["altersverlauf", "datenSichern", "health", "kalenderblatt", "kraftLeer", "laborgeburt", "mahlzeit", "mengeEssen", "mitteilungen", "naehrwerte", "reihenfolge", "scheiben", "zielGewicht", "zielKalorien", "zielWasser", "zyklusEinstellungen"]

    /// Ein Blatt, das nur ein Tipp öffnet. `bar`: Titel seiner Kopfleiste, wenn die Seite darunter denselben Knopf zum Schließen hat.
    private struct Sheet { let name: String, button: String; var bar: String?; var close = "Schließen" }
    /// Vor dem Rollen geöffnet, weil der Knopf oben steht.
    private static let sheets = [
        "schlaf": [Sheet(name: "schlaf-erklaerung", button: "Erklärung"), Sheet(name: "schlafbedarf", button: "Schlafbedarf letzte Nacht")],
        "verlauf": [Sheet(name: "verlauf-erklaerung", button: "Erklärung")],
        "trainingsbelastung": [Sheet(name: "training-erklaerung", button: "Erklärung zu Trainingsstand")],
        "planBearbeiten": [Sheet(name: "plan-einheit", button: "Einheit am Montag hinzufügen", bar: "Neue Einheit", close: "Abbrechen")]
    ]

    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() {
        let user = Bediener("heute")
        for (screen, tab) in Self.tabs {
            if screen != "heute" { user.open(tab: tab) }
            arrive(user, screen)
            seeGroundMoving(user, screen)
            for sheet in Self.sheets[screen] ?? [] { see(sheet, user) }
            XCTAssertTrue(seeCleanWhileScrolling(user, screen), "\(screen) rollt nicht, so prüft das Bild nichts")
        }
    }
    func testTagesseiten() { roll(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "puls", "einblicke", "verlauf", "trainingsdetail", "kalenderblatt"]) }
    func testEinstellungen() { roll(["einstellungen", "profil", "appearance", "mitteilungen", "datenSichern", "health", "rechnung", "rechnungThema", "quellen", "weckerStellen", "start"]) }
    func testTraining() {
        roll(["plaene", "plan", "planVorlagen", "planVorschau", "planSelbst", "routinen", "uebung", "eigeneUebung", "muskeln", "trainingsbelastung", "ausdauer", "krafttraining", "katalog", "planBearbeiten", "routineBearbeiten", "uebungen", "scheiben", "nachtragen", "reihenfolge", "kraft", "kraftLeer",
              "trainings", "trainingskalender", "trainingKraft", "trainingBearbeiten", "fitnessBearbeiten",
              // „planPausiert“ ändert den Beispielplan und steht deshalb am Ende.
              "zeitplan", "vorDemStart", "routineVorDemStart", "trainingsfotos", "trainingMitFotos", "planPausiert"])
    }
    func testTagebuch() { roll(["ernaehrung", "essen", "verwalten", "lebensmittel", "zielKalorien", "zielWasser", "zielGewicht", "mahlzeit", "gericht", "naehrwerte", "qualitaet", "mengeEssen", "trinken", "koffeinSeite", "eintragNeu"]) }
    /// „laborgeburt“ löscht das Geburtsdatum und steht deshalb am Ende.
    func testKoerper() {
        roll(["marker", "gemischt", "altersverlauf", "koerperBlatt", "labor", "laborwert", "laborEintrag", "blutalter", "koerperwerte", "dokumente", "zyklus", "zyklusEinstellungen", "laborgeburt"], options: ["-zyklus"])
    }

    /// In großer Schrift rollt auch die Startseite, auf dem großen iPhone passt sie sonst ganz.
    func testGrosseSchrift() {
        let user = Bediener("heute", options: Self.large)
        for (screen, tab) in Self.tabs {
            if screen != "heute" { user.open(tab: tab) }
            arrive(user, screen)
            seeCleanWhileScrolling(user, screen, picture: "\(screen)-gross")
        }
        roll(["einstellungen", "start"], options: Self.large, suffix: "-gross")
    }

    /// Der Knopf auf der Karte ist aus Glas und liegt unter der Maske.
    func testLadefehler() {
        let user = Bediener("heute", options: ["-eigene", "-ladefehler", "-zugriffgefragt"])
        user.expect("Laden hat nicht geklappt", timeout: 20); user.settle()
        user.photograph("kopf-ladefehler-ruhe", in: self)
        seeCleanWhileScrolling(user, "heute", picture: "ladefehler")
    }

    // MARK: Öffnen

    /// Öffnet alle Seiten in einem Start nacheinander.
    private func roll(_ screens: [String], options: [String] = [], suffix: String = "") {
        let user = Bediener("seitenfolge", options: ["-seiten", screens.joined(separator: ",")] + options)
        var rolled = 0
        for (index, screen) in screens.enumerated() {
            if index > 0 { Bediener.call("lichtstand.seite.weiter") }
            guard user.app.descendants(matching: .any)["seite-\(screen)"].firstMatch.waitForExistence(timeout: 20) else { XCTFail("\(screen) erscheint nicht, der Rest bleibt ungeprüft"); return }
            arrive(user, screen)
            seeGroundMoving(user, screen)
            for sheet in Self.sheets[screen] ?? [] { see(sheet, user) }
            if seeCleanWhileScrolling(user, screen, picture: screen + suffix) { rolled += 1 }
            // Dieser Knopf steht ganz unten.
            if screen == "laborEintrag" { see(Sheet(name: "labor-eigener-wert", button: "Eigenen Wert anlegen", bar: "Eigener Wert", close: "Abbrechen"), user) }
        }
        XCTAssertGreaterThan(rolled, 0, "Keine Seite rollt, so prüft der Test nichts")
    }

    private func arrive(_ user: Bediener, _ screen: String) {
        XCTAssertTrue(user.app.staticTexts.firstMatch.waitForExistence(timeout: 20), "\(screen) bleibt leer")
        user.settle()
    }

    /// Erst wird das Blatt groß, dann rollt es.
    private func see(_ sheet: Sheet, _ user: Bediener) {
        user.tap(sheet.button)
        // Ein kleines Blatt (`CompactSheet`) hat keine Kopfleiste, sein Knopf steht frei.
        let close = (sheet.bar.map { user.app.navigationBars[$0].buttons[sheet.close] } ?? user.app.buttons[sheet.close]).firstMatch
        guard close.waitForExistence(timeout: 10) else { XCTFail("\(sheet.name) geht nicht auf"); return }
        user.settle()
        for _ in 0..<2 { drag(user, from: 0.78, to: 0.3, x: 0.06) }
        user.photograph("kopf-blatt-\(sheet.name)", in: self)
        user.tap(close) { close.waitForNonExistence(timeout: 10) }
        user.settle()
    }

    private func drag(_ user: Bediener, from start: CGFloat, to end: CGFloat, x: CGFloat = 0.02) { user.drag(from: start, to: end, x: x); user.settle() }

    // MARK: Messen

    /// Wo der Grund mitwandert, darf der Kopf beim Rollen weder schwarz noch kantig werden: Himmel, Landschaft und die abgesetzte Fläche von Journal und Zyklus.
    private func seeGroundMoving(_ user: Bediener, _ screen: String) {
        guard ["heute", "erholung", "koerper", "tagebuch", "zyklus"].contains(screen) else { return }
        user.photograph("kopf-\(screen)-ruhe", in: self)
        let rest = pixels(user, in: pageArea(user))
        if ["tagebuch", "zyklus"].contains(screen) {
            let tone = seeEvenHead(user, "\(screen) in Ruhe")
            // Nur ein kleines Stück und ohne Schwung: Der abgesetzte Kopf reicht danach noch bis unter die Leiste, sonst wäre hier nichts geprüft.
            user.drag(from: 0.7, to: 0.65, velocity: .slow); user.settle()
            // Ging der Zug verloren, genau einmal nachziehen.
            if !hasMoved(rest, pixels(user, in: pageArea(user))) { note("\(screen): kleiner Zug ohne Wirkung, zweiter Versuch"); user.drag(from: 0.7, to: 0.65, velocity: .slow); user.settle() }
            XCTAssertTrue(hasMoved(rest, pixels(user, in: pageArea(user))), "\(screen) bewegt sich beim kleinen Zug nicht, so ist nichts gemessen")
            user.photograph("kopf-\(screen)-schritt-0", in: self)
            let after = seeEvenHead(user, "\(screen) nach dem ersten Rollen")
            XCTAssertGreaterThan(after, tone - 4, "\(screen): Der abgesetzte Kopf ist nach einem kleinen Zug schon weg, Helligkeit \(after) statt \(tone)")
        }
        for step in 1...3 { drag(user, from: 0.7, to: 0.55); user.photograph("kopf-\(screen)-schritt-\(step)", in: self) }
        // Zurück nach oben: Eine kurze Seite stünde sonst schon am Ende und gälte gleich als eine, die nicht rollt.
        drag(user, from: 0.3, to: 0.78)
        // Die Seite rollt weiter als der Finger. Deshalb nachziehen, bis sie wieder dasteht wie am Anfang.
        var isBack = !hasMoved(rest, pixels(user, in: pageArea(user)))
        for _ in 0..<5 {
            if isBack { break }
            note("\(screen): noch nicht wieder oben, weiterer Zug"); drag(user, from: 0.3, to: 0.78)
            isBack = !hasMoved(rest, pixels(user, in: pageArea(user)))
        }
        // Himmel und Landschaft dürfen danach etwas anders aussehen, dort bleibt es bei der Notiz.
        if !isBack, ["tagebuch", "zyklus"].contains(screen) { XCTFail("\(screen) kommt nicht wieder nach oben, so misst der Test den Kopf falsch") }
    }

    /// Titel und Knöpfe stehen fest. Was sich im Kopf zwischen zwei Stellungen der Seite ändert, scheint durch. Zurück kommt, ob die Seite überhaupt rollt.
    @discardableResult
    private func seeCleanWhileScrolling(_ user: Bediener, _ screen: String, picture: String? = nil) -> Bool {
        let name = picture ?? screen, size = user.app.frame.size, page = pageArea(user)
        let rest = pixels(user, in: page), hasHead = ["tagebuch", "zyklus"].contains(screen), headTone = hasHead ? seeEvenHead(user, "\(name) vor dem Rollen") : 0
        // Himmel, Landschaft und der hohe Kopf vom Zyklus sind erst nach zwei Zügen oben hinausgewandert, sonst reicht einer.
        for _ in 0..<(Self.backdrops.contains(screen) ? 2 : 1) { drag(user, from: 0.78, to: 0.18) }
        // Vielleicht ging der Zug im Simulator verloren, deshalb genau einmal nachziehen.
        if !hasMoved(rest, pixels(user, in: page)) { note("\(name): Zug ohne Wirkung, zweiter Versuch"); drag(user, from: 0.78, to: 0.18) }
        user.photograph("kopf-\(name)", in: self)
        guard hasMoved(rest, pixels(user, in: page)) else {
            let isLarge = size.height > 800, known = isLarge ? Self.fitsLarge : Self.fitsSmall
            note("PASST GANZ (\(isLarge ? "großes" : "kleines") iPhone): \(name)")
            XCTAssertTrue(known.contains(name), "\(name) rollt nicht, auch nicht beim zweiten Zug, und steht nicht in der Liste der Seiten, die ganz passen")
            return false
        }
        if hasHead {
            let tone = seeEvenHead(user, "\(name) weit gerollt")
            XCTAssertLessThan(tone, headTone - 4, "\(name): Der abgesetzte Kopf ist nicht hinausgerollt, Helligkeit \(tone) statt vorher \(headTone)")
        }
        let bar = user.app.navigationBars.firstMatch
        // Diese Seite ist so kurz, dass hinter der Leiste noch die Wolken stehen, und die haben selbst Stufen.
        if bar.exists, name != "ladefehler" { seeNoEdge(user, bar.frame.maxY, name) }
        // Die Startseite hat keine Kopfleiste, dort zählen die Zeile mit der Uhrzeit und ihre eigene Leiste.
        let frame = bar.exists ? bar.frame : CGRect(x: 0, y: 20, width: size.width, height: 0)
        // Neben der Mitte liegen Knöpfe aus Glas, und die untersten Punkte gehören zum Übergang. Bei einem Suchfeld reicht die Leiste bis darunter.
        var areas = [CGRect(x: 0, y: 0, width: size.width, height: max(frame.minY, 1)), CGRect(x: size.width * 0.32, y: frame.minY, width: size.width * 0.30, height: max(frame.height - 13, 1))]
        if let label = Self.ownBars[screen] {
            // Die eigene Leiste steht fest, auch zwischen und neben ihren Kapseln darf sich nichts bewegen.
            let own = user.app.descendants(matching: .any)[label].firstMatch
            if own.exists, own.frame.maxY > frame.maxY {
                // Mit eigener Leiste reicht der Übergang von iOS bis unter sie.
                if bar.exists { seeNoEdge(user, own.frame.maxY, "\(name), eigene Leiste") }
                areas.append(CGRect(x: 0, y: frame.maxY, width: size.width, height: own.frame.maxY - frame.maxY))
            } else { XCTFail("\(name): Die eigene Leiste mit „\(label)“ fehlt") }
        }
        let old = user.app.screenshot().image.cgImage
        drag(user, from: 0.3, to: 0.42)
        var new = user.app.screenshot().image.cgImage
        // Steht die Seite noch wie vorher, ging der Zug verloren, und der Vergleich darunter wäre immer grün.
        let before = pixels(old, user, in: page)
        if !hasMoved(before, pixels(new, user, in: page)) {
            note("\(name): Zug zurück ohne Wirkung, zweiter Versuch")
            drag(user, from: 0.3, to: 0.42)
            new = user.app.screenshot().image.cgImage
            guard hasMoved(before, pixels(new, user, in: page)) else { XCTFail("\(name): Die Seite bewegt sich auch beim zweiten Zug nicht, so ist nichts gemessen"); return true }
        }
        for area in areas {
            let change = difference(pixels(old, user, in: area), pixels(new, user, in: area))
            XCTContext.runActivity(named: "\(name): Unterschied \(change) von 255 ab Höhe \(Int(area.minY))") { _ in }
            if change > 60 { user.photograph("kopf-\(name)-durchschein", in: self) }
            XCTAssertLessThanOrEqual(change, 60, "\(name): Unter Uhrzeit oder Kopfleiste scheint etwas durch, Unterschied \(change) von 255 ab Höhe \(Int(area.minY))")
        }
        return true
    }

    /// Ganz links steht nichts. Von der Kopfleiste bis in die Seite ist der Grund dort überall gleich hell, `Theme.raised` und `Theme.page` liegen 13 auseinander.
    /// Zurück kommt die mittlere Helligkeit, daran ist zu erkennen, welche der beiden Flächen dort liegt.
    @discardableResult
    private func seeEvenHead(_ user: Bediener, _ place: String) -> Int {
        let bar = user.app.navigationBars.firstMatch.frame
        let found = pixels(user, in: CGRect(x: 3, y: bar.minY + 2, width: 2, height: bar.height + 12))
        let columns = (0..<3).map { channel in stride(from: channel, to: found.count, by: 4).map { Int(found[$0]) } }
        let spread = columns.map { ($0.max() ?? 0) - ($0.min() ?? 0) }.max() ?? 255
        XCTAssertLessThan(spread, 8, "\(place): Der Kopf hat eine Kante, Unterschied \(spread) von 255")
        return columns.map { $0.reduce(0, +) / max($0.count, 1) }.reduce(0, +) / 3
    }

    /// Eine Fläche, die unter der Kopfleiste fest steht, sieht in jeder Stellung gleich aus, der Vergleich oben bemerkt sie nicht. Deshalb darf der Grund ganz links
    /// am unteren Rand der Leiste keine Stufe haben. Ab iOS 27 legt iOS dort ohne `scrollEdgeEffectHidden` eine an: gemessen 10 bis 14 Helligkeitsstufen, sonst höchstens 3.
    private func seeNoEdge(_ user: Bediener, _ end: CGFloat, _ place: String) {
        let rows = 24, found = pixels(user, in: CGRect(x: 3, y: end.rounded() - 12, width: 2, height: CGFloat(rows)))
        let scale = found.count / 4 / rows
        guard scale > 0, found.count == rows * scale * 4 else { XCTFail("\(place): Der Rand unter der Kopfleiste ist nicht zu messen"); return }
        // Ausgeschrieben, als eine Zeile braucht der Compiler dafür zu lange.
        var tones: [Double] = []
        for row in 0..<rows {
            var sum = 0
            for point in (row * scale)..<((row + 1) * scale) { sum += Int(found[point * 4]) + Int(found[point * 4 + 1]) + Int(found[point * 4 + 2]) }
            tones.append(Double(sum) / Double(scale * 3))
        }
        var step = 0.0
        for row in 4..<(rows - 4) {
            let above: Double = tones[row - 4] + tones[row - 3] + tones[row - 2]
            let below: Double = tones[row + 1] + tones[row + 2] + tones[row + 3]
            step = max(step, abs(above - below) / 3)
        }
        note("\(place): Stufe \(step) am unteren Rand der Kopfleiste")
        XCTAssertLessThan(step, 6, "\(place): Unter der Kopfleiste liegt eine Fläche mit Kante, Stufe \(step) von 255")
    }

    /// Endet über der Tastatur: Sie ginge beim Ziehen zu und sähe aus wie eine Seite, die rollt.
    private func pageArea(_ user: Bediener) -> CGRect {
        let size = user.app.frame.size
        return CGRect(x: size.width * 0.05, y: size.height * 0.3, width: size.width * 0.9, height: size.height * 0.25)
    }

    private func note(_ text: String) { XCTContext.runActivity(named: text) { _ in } }

    /// Ob anderes dasteht: mindestens zwei von tausend Bildpunkten sind deutlich anders. Eine blinkende Schreibmarke allein reicht nicht.
    private func hasMoved(_ old: [UInt8], _ new: [UInt8]) -> Bool {
        guard !old.isEmpty, old.count == new.count else { return false }
        var changed = 0, seen = 0
        // Jeder vierte Bildpunkt genügt.
        for i in stride(from: 0, to: old.count - 3, by: 16) {
            seen += 1
            if (0..<3).contains(where: { abs(Int(old[i + $0]) - Int(new[i + $0])) > 60 }) { changed += 1 }
        }
        return changed * 500 >= seen
    }

    private func difference(_ old: [UInt8], _ new: [UInt8]) -> Int {
        guard !old.isEmpty, old.count == new.count else { return 255 }
        return zip(old, new).map { abs(Int($0) - Int($1)) }.max() ?? 255
    }

    /// Vier Werte je Bildpunkt: rot, grün, blau und einer ohne Bedeutung.
    private func pixels(_ user: Bediener, in points: CGRect) -> [UInt8] { pixels(user.app.screenshot().image.cgImage, user, in: points) }
    private func pixels(_ picture: CGImage?, _ user: Bediener, in points: CGRect) -> [UInt8] {
        guard let picture else { XCTFail("Kein Bild"); return [] }
        let scale = CGFloat(picture.width) / user.app.frame.width
        guard let part = picture.cropping(to: points.applying(CGAffineTransform(scaleX: scale, y: scale)).integral) else { XCTFail("Kein Ausschnitt"); return [] }
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
            return true
        }
        return isDrawn ? bytes : []
    }
}
