import XCTest

/// Fotografiert jede Ansicht mit Beispieldaten von oben bis unten und prüft, dass keine abstürzt.
@MainActor
final class BilderTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { showScreens(["heute", "tagebuch", "training", "koerper"], pages: 7) }
    func testTagesdetails() {
        showScreens(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "hrv", "hrvBeispiele", "hrvMessung", "hrvMessnacht", "hrvWeitAuseinander", "puls"], pages: 5)
        // Zwei Zahlen nebeneinander stehen in größter Schrift untereinander.
        showScreens(["hrv", "hrvBeispiele"], pages: 6, prefix: "riesig-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }
    /// Strich, Punkt und Wert beim Streichen, fest eingeblendet.
    func testStreichen() { showScreens(["erholung", "stress", "belastung", "energie", "puls"], pages: 4, prefix: "streichen-", options: ["-streichen"]) }
    func testWeitereSeiten() { showScreens(["ernaehrung", "einblicke", "verlauf", "trainingsdetail", "einstellungen"], pages: 4) }
    func testWetter() { showScreens(["heute", "training"], pages: 2, prefix: "wetter-", options: ["-wetter"]) }
    func testBlaetter() { showScreens(["start", "eintrag", "assistent", "essen", "nachtragen"], pages: 2) }

    /// Schlafseite: Wachzeit steht immer da, Streichen zeigt Strich und Punkt und öffnet nichts, ein Tipp auf die Karte öffnet den längeren Verlauf.
    func testSchlafseite() {
        var user = Bediener("schlaf", options: ["-streichen"]); user.expect("Schlafphasen", timeout: 20); user.settle()
        user.photograph("schlaf-streichen", pages: 4, in: self)
        user = Bediener("schlaf"); user.expect("Schlafphasen", timeout: 20); user.settle()
        XCTAssertTrue(user.element("der Nacht").exists && user.element("Wach, ").exists, "Die Wachzeit fehlt")
        for (title, page) in [("Schlafkonto der letzten", "Schlafkonto"), ("Schlafwert, 14 Tage", "Schlaf")] {
            let card = user.element(title, in: .button)
            XCTAssertTrue(user.scroll(to: card), "\(title): Die Karte fehlt oder ist kein Knopf"); user.settle()
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)).press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.6)), withVelocity: .slow, thenHoldForDuration: 0.3)
            user.settle(); XCTAssertFalse(user.element("3 Monate").exists, "\(title): Streichen öffnet den Verlauf")
            user.tap(card); user.expect("3 Monate"); user.settle(); user.photograph("verlauf-\(page)", in: self)
            user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        }
    }

    /// Ohne eigenes Ziel fragt die Schlafseite danach. Gespeichert wird erst mit „Übernehmen“, danach ist die Frage weg, auch nach einem Neustart.
    func testSchlafziel() {
        let own = ["-eigene", "-zugriffgefragt"]
        var user = Bediener("schlaf", options: ["-frisch"] + own); user.expect("Schlafziel festlegen", timeout: 20); user.settle()
        user.photograph("schlafziel-frage", in: self)
        user.tap("Schlafziel festlegen"); user.expect("Empfohlen für Erwachsene"); user.settle(); user.photograph("schlafziel-blatt", in: self)
        user.tap(user.app.buttons["Mehr"].firstMatch); user.expect("8 Std. 15 Min.")
        user.tap(user.app.buttons["Abbrechen"].firstMatch); user.settle()
        XCTAssertTrue(user.element("Schlafziel festlegen").exists, "Ohne „Übernehmen“ ist schon gespeichert")
        user.tap("Schlafziel festlegen"); user.expect("Empfohlen für Erwachsene")
        user.tap(user.app.buttons["Mehr"].firstMatch); user.expect("8 Std. 15 Min."); user.tap("Übernehmen"); user.settle()
        XCTAssertFalse(user.element("Schlafziel festlegen").exists, "Die Frage steht trotz gewähltem Ziel noch da")
        user = Bediener("schlaf", options: own); user.expect("Schlafkonto", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Schlafziel festlegen").exists, "Das Ziel ist nach dem Neustart weg")

        // Mit Beispieldaten gibt es einen Vorschlag, und der Bedarf nennt die Empfehlung.
        user = Bediener("schlafziel"); user.expect("Vorschlag aus 90 Tagen", timeout: 20); user.settle(); user.photograph("schlafziel-vorschlag", in: self)
        user = Bediener("schlaf"); user.expect("Schlafphasen", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Schlafziel festlegen").exists, "Beispieldaten fragen nach dem Schlafziel")
        user.tap("Schlafbedarf letzte Nacht"); user.expect("Schlafkonto aus 7 Tagen"); user.settle(); user.photograph("schlafbedarf", in: self)
    }

    /// Die Sterne funkeln neben dem Datum, bei „Bewegung reduzieren“ stehen sie still. Ohne `-funkeln` stehen sie im Simulator immer, das hält die anderen Bilder vergleichbar.
    func testFunkeln() {
        for (screen, sign) in [("schlaf", "Schlafphasen"), ("wecker", "Bereitschaft")] {
            for (options, twinkles) in [(["-funkeln"], true), (["-funkeln", "-bewegung-reduziert"], false), ([], false)] {
                let user = Bediener(screen, options: ["-weckerprobe", "bereit"] + options); user.expect(sign, timeout: 20); user.settle()
                let first = sky(user); var hasChanged = false
                for _ in 0..<8 where !hasChanged { Thread.sleep(forTimeInterval: 0.7); hasChanged = sky(user) != first }
                XCTAssertNotNil(first, "\(screen): Kein Bild")
                XCTAssertEqual(hasChanged, twinkles, "\(screen) \(options): \(twinkles ? "Die Sterne stehen still" : "Die Sterne bewegen sich")")
                if twinkles { user.photograph("\(screen)-sterne", in: self) }
            }
        }
        let sheet = Bediener("weckerStellen", options: ["-weckerprobe", "bereit"]); sheet.expect("Schlummern", timeout: 20); sheet.settle(); sheet.photograph("wecker-stellen", in: self)
    }

    /// Neben funkelnden Sternen darf das Motiv die App nicht dauernd rechnen lassen, das kostet auf dem iPhone Akku. Verglichen mit derselben Seite ohne Motiv, oben, weggerollt und hinter dem Blatt.
    func testRechenzeit() {
        for (screen, sign) in [("schlaf", "Schlafphasen"), ("wecker", "Bereitschaft"), ("weckerStellen", "Schlummern")] {
            var plain: [String: Double] = [:]
            for hides in [true, false] {
                let user = Bediener(screen, options: ["-weckerprobe", "bereit", "-funkeln"] + (hides ? ["-transparenz-reduziert"] : [])); user.expect(sign, timeout: 20); user.settle()
                for place in screen == "weckerStellen" ? ["oben"] : ["oben", "gerollt"] {
                    if place == "gerollt" { user.app.swipeUp(); user.settle() }
                    guard let load = user.load() else { XCTFail("\(screen) \(place): Die App antwortet nicht"); continue }
                    XCTContext.runActivity(named: "RECHENZEIT \(screen) \(place) \(hides ? "ohne" : "mit") Motiv: \(Int(load * 100)) %") { _ in }
                    XCTAssertLessThan(load, 0.5, "\(screen) \(place): Die App rechnet dauernd")
                    if hides { plain[place] = load } else if let before = plain[place] { XCTAssertLessThan(load - before, 0.15, "\(screen) \(place): Das Motiv kostet dauernd Rechenzeit") }
                }
            }
        }
    }

    /// Weit unter dem Bild läuft das Motiv weiter: Der freie Rand sieht links anders aus als rechts. Bei „Transparenz reduzieren“ bleibt nur der Farbverlauf, dann sind beide gleich.
    func testMuster() {
        for screen in ["belastung", "erholung", "stress", "energie", "puls", "vitalwerte"] {
            for hides in [false, true] {
                let user = Bediener(screen, options: hides ? ["-transparenz-reduziert"] : []); user.expect("Heute, ", timeout: 20); user.settle()
                for _ in 0..<3 { user.app.swipeUp() }
                user.settle()
                guard let share = marginDifference(user) else { XCTFail("\(screen): Kein Bild"); continue }
                XCTAssertTrue(hides ? share < 0.02 : share > 0.12, "\(screen)\(hides ? " ohne Motiv" : ""): \(Int(share * 100)) % der Zeilen sind links und rechts verschieden")
            }
        }
    }

    /// Anteil der Bildzeilen, in denen sich der linke und der rechte Seitenrand sichtbar unterscheiden. Gemessen wird unterhalb des Bildes, das auf den kurzen Seiten nie ganz wegrollt.
    private func marginDifference(_ user: Bediener) -> Double? {
        guard let picture = user.app.screenshot().image.cgImage else { return nil }
        let scale = CGFloat(picture.width) / user.app.frame.width, height = user.app.frame.height
        func column(_ x: CGFloat) -> [UInt8]? {
            guard let strip = picture.cropping(to: CGRect(x: x * scale, y: 360 * scale, width: 2 * scale, height: (height - 460) * scale).integral) else { return nil }
            var bytes = [UInt8](repeating: 0, count: strip.height * 4)
            let isDrawn = bytes.withUnsafeMutableBytes { memory -> Bool in
                guard let context = CGContext(data: memory.baseAddress, width: 1, height: strip.height, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.interpolationQuality = .medium
                context.draw(strip, in: CGRect(x: 0, y: 0, width: 1, height: strip.height)); return true
            }
            return isDrawn ? bytes : nil
        }
        guard let left = column(6), let right = column(user.app.frame.width - 8), left.count == right.count, !left.isEmpty else { return nil }
        let rows = left.count / 4
        let different = (0..<rows).filter { row in (0..<3).contains { abs(Int(left[row * 4 + $0]) - Int(right[row * 4 + $0])) > 5 } }
        return Double(different.count) / Double(rows)
    }

    /// Die Sterne laufen bis ans Seitenende weiter und fehlen bei „Transparenz reduzieren“. Gemessen am linken Rand neben den Karten, dort steht nie Text.
    /// Nur für das große iPhone: Auf 375 Punkt Breite liegt an wenigen Stellen gerade kein Stern im Streifen.
    func testSternmuster() {
        for (screen, sign) in [("schlaf", "Schlafphasen"), ("wecker", "Bereitschaft")] {
            for (options, hasStars) in [([], true), (["-transparenz-reduziert"], false)] {
                let user = Bediener(screen, options: ["-weckerprobe", "bereit"] + options); user.expect(sign, timeout: 20); user.settle()
                user.photograph("\(screen)-muster\(hasStars ? "" : "-ohne")", pages: hasStars ? 6 : 2, in: self); user.settle()
                let count = dots(user)
                XCTAssertNotNil(count, "\(screen): Kein Bild")
                XCTAssertEqual((count ?? 0) > 0, hasStars, "\(screen) \(options): \(count ?? 0) helle Punkte am Rand")
            }
        }
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        showScreens(["schlaf", "wecker"], pages: 6, prefix: "riesig-muster-", options: large + ["-weckerprobe", "bereit"])
        showScreens(["wecker"], pages: 1, prefix: "leer-muster-", options: ["-weckerprobe", "leer"])
        showScreens(["wecker"], pages: 2, prefix: "riesig-leer-muster-", options: large + ["-weckerprobe", "leer"])
        showScreens(["weckerStellen"], pages: 2, prefix: "muster-", options: ["-weckerprobe", "bereit"])
    }

    /// Bildpunkte im linken Rand, die deutlich heller sind als ihre Nachbarn in derselben Zeile. Der Farbverlauf ändert sich nur von Zeile zu Zeile und zählt nicht mit.
    private func dots(_ user: Bediener) -> Int? {
        guard let picture = user.app.screenshot().image.cgImage else { return nil }
        let scale = CGFloat(picture.width) / user.app.frame.width, screen = user.app.frame.height
        guard let part = picture.cropping(to: CGRect(x: 0, y: 180 * scale, width: 14 * scale, height: (screen - 230) * scale).integral) else { return nil }
        let width = part.width, height = part.height
        var bytes = [UInt8](repeating: 0, count: width * height)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        let count: Int = (0..<height).reduce(0) { sum, row in
            let line = bytes[(row * width)..<((row + 1) * width)], middle = Int(line.sorted()[width / 2])
            return sum + line.filter { Int($0) > middle + 12 }.count
        }
        return count
    }

    /// Schmaler Streifen am linken Rand auf Höhe des Datums, dort liegt ein funkelnder Stern und sonst nichts, was sich bewegt.
    private func sky(_ user: Bediener) -> Data? {
        guard let picture = user.app.screenshot().image.cgImage else { return nil }
        let scale = CGFloat(picture.width) / user.app.frame.width
        return picture.cropping(to: CGRect(x: 0, y: 112 * scale, width: 28 * scale, height: 18 * scale).integral).flatMap { UIImage(cgImage: $0).pngData() }
    }

    /// Die gemessene Höhe kommt an: Beide Blätter sind beim ersten Öffnen nach dem Start so hoch wie ihr Inhalt.
    /// Den früheren Fehler zeigt das nicht, an diesen beiden passte es auch mit dem alten Code. Er trat am Blatt „Alkohol“ im Journal auf.
    func testBlatthoehe() {
        for turn in 1...2 {
            let user = Bediener("heute"), card = user.app.descendants(matching: .any)["hinweis"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 40), "Kein Hinweis auf der Übersicht"); user.settle()
            let text = user.app.descendants(matching: .any)["blatttext"].firstMatch, ask = user.element("Dazu nachfragen", in: .button)
            user.tap(card) { text.waitForExistence(timeout: 10) && ask.waitForExistence(timeout: 10) }
            user.settle(); user.photograph("blatthoehe-hinweis-\(turn)", in: self)
            let space = ask.frame.minY - text.frame.maxY
            XCTAssertTrue((0..<45).contains(space), "Hinweis: \(Int(space)) Punkt zwischen Text und Knopf, das Blatt passt nicht zum Inhalt")

            let journal = Bediener("tagebuch", options: ["-zyklus"]); journal.settle()
            journal.tap("Periode"); journal.expect("Blutung eintragen"); journal.settle(); journal.photograph("blatthoehe-periode-\(turn)", in: self)
            let rest = journal.app.frame.maxY - journal.element("Zum Kalender", in: .button).frame.maxY
            XCTAssertTrue((0..<120).contains(rest), "Periode: \(Int(rest)) Punkt unter der letzten Zeile, das Blatt passt nicht zum Inhalt")
        }
    }

    /// Gemeinsame Bausteine: Streichen zeigt den Wert, ein kurzer Tipp öffnet trotzdem die Karte darunter, und die Blätter kommen und gehen.
    func testBausteine() {
        let user = Bediener("bausteine"); user.settle(); user.photograph("bausteine-oben", in: self)
        user.tap("Erklärung zu Vitalwerte"); user.expect("Der farbige Teil"); user.settle(); user.photograph("bausteine-erklaerung", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        let card = user.app.descendants(matching: .any)["tippkarte"].firstMatch
        XCTAssertTrue(user.reach(card), "Die Karte ist nicht zu sehen")
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)).press(forDuration: 0.05, thenDragTo: card.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)), withVelocity: .slow, thenHoldForDuration: 0.1)
        user.expect("Züge 1, geöffnet 0")
        user.tap(card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
        user.expect("Züge 1, geöffnet 1")
        // Halten ohne Bewegung zeigt den Wert und öffnet die Karte beim Loslassen nicht.
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.7)).press(forDuration: 0.8)
        user.expect("Züge 2, geöffnet 1")
        user.settle(); user.photograph("bausteine-mitte", in: self)
        user.tap("Kleines Blatt"); user.expect("300 ml"); user.settle(); user.photograph("bausteine-blatt", in: self)
        user.tap("Eintragen"); user.settle()
        user.photograph("bausteine-unten", in: self)
        user.tap("Festes Blatt"); user.expect("Letzte Nacht"); user.settle(); user.photograph("bausteine-fest", in: self)
        XCTAssertTrue(user.app.buttons["Abbrechen"].firstMatch.exists, "Das X verwirft hier etwas und heißt trotzdem nicht „Abbrechen“")
        user.tap("Überspringen"); user.settle()
        user.tap("Ganze Seite"); user.settle(); user.photograph("bausteine-seite", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        XCTAssertTrue(user.element("Ganze Seite", in: .button).exists, "Die Seite fährt nicht wieder herunter")

        // In großer Schrift braucht der Wert über dem Diagramm mehr Platz, und in den Kacheln darf nichts mit „…“ enden.
        for (size, name) in [("UICTContentSizeCategoryXXXL", "gross"), ("UICTContentSizeCategoryAccessibilityXXXL", "groesste")] {
            let large = Bediener("bausteine", options: ["-UIPreferredContentSizeCategoryName", size])
            large.settle()
            for part in 1...3 { large.photograph("bausteine-\(name)-\(part)", in: self); large.app.swipeUp(); large.settle() }
            // Fest stehende Handlungen sind ohne Rollen zu sehen, auch wenn der Inhalt nicht ganz passt.
            large.tap("Festes Blatt"); large.expect("Letzte Nacht"); large.settle(); large.photograph("bausteine-\(name)-fest", in: self)
            XCTAssertTrue(large.element("Überspringen", in: .button).isHittable, "„Überspringen“ ist in Größe \(name) nicht zu sehen")
        }
    }
}
