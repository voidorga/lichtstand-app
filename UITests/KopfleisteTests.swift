import XCTest

/// Rollt jede Seite, legt ein Bild davon ab und misst, dass unter Uhrzeit und Kopfleiste nichts vom Inhalt durchscheint. Läuft auf dem großen und dem kleinen iPhone.
@MainActor
final class KopfleisteTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { for screen in ["heute", "tagebuch", "training", "koerper", "einstellungen"] { XCTAssertTrue(seeCleanWhileScrolling(screen), "\(screen) rollt nicht, so prüft das Bild nichts") } }
    func testTagesseiten() { roll(["schlaf", "erholung", "belastung", "stress", "energie", "vitalwerte", "puls", "ernaehrung", "einblicke", "verlauf", "trainingsdetail"]) }
    func testTraining() { roll(["plaene", "plan", "vorlage", "routinen", "uebung", "eigeneUebung", "muskeln", "katalog", "planBearbeiten", "routineBearbeiten", "uebungen", "scheiben", "nachtragen"]) }
    func testBlaetter() { roll(["start", "eintrag", "essen", "verwalten", "lebensmittel", "ziele", "mahlzeit", "gericht", "weckerStellen"]) }
    func testKoerper() { roll(["marker", "gemischt", "altersverlauf", "labor", "laborwert", "laborEintrag", "blutalter", "laborgeburt", "zyklus", "zyklusEinstellungen"]) }

    /// Wo der Grund mitwandert, darf der Kopf beim Rollen weder schwarz noch kantig werden: Himmel, Landschaft und die abgesetzte Fläche von Journal und Zyklus.
    func testGrundWandertMit() {
        for screen in ["heute", "erholung", "koerper", "tagebuch", "zyklus"] {
            let user = opened(screen)
            if ["tagebuch", "zyklus"].contains(screen) { seeEvenHead(user, screen) }
            user.photograph("kopf-\(screen)-ruhe", in: self)
            for step in 1...3 { drag(user, from: 0.7, to: 0.55); user.photograph("kopf-\(screen)-schritt-\(step)", in: self) }
        }
    }

    // MARK: Messen

    private func roll(_ screens: [String]) {
        let still = screens.filter { !seeCleanWhileScrolling($0) }
        XCTContext.runActivity(named: "Passt ganz auf den Bildschirm: \(still.isEmpty ? "keine" : still.joined(separator: ", "))") { _ in }
        XCTAssertLessThan(still.count, screens.count, "Keine Seite rollt, so prüft der Test nichts")
    }

    private func opened(_ screen: String) -> Bediener {
        let user = Bediener(screen)
        XCTAssertTrue(user.app.staticTexts.firstMatch.waitForExistence(timeout: 20), "\(screen) bleibt leer")
        user.settle()
        return user
    }

    /// Am linken Rand, dort liegt kein Knopf.
    private func drag(_ user: Bediener, from start: CGFloat, to end: CGFloat) {
        let from = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: start)), to = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: end))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.3)
        user.settle()
    }

    /// Titel und Knöpfe stehen fest. Was sich im Kopf zwischen zwei Stellungen der Seite ändert, scheint durch. Zurück kommt, ob die Seite überhaupt rollt.
    private func seeCleanWhileScrolling(_ screen: String) -> Bool {
        let user = opened(screen), size = user.app.frame.size
        let page = CGRect(x: size.width * 0.05, y: size.height * 0.35, width: size.width * 0.45, height: size.height * 0.2)
        let rest = pixels(user, in: page)
        // Zweimal: Danach sind Himmel und Landschaft oben hinausgewandert.
        for _ in 0..<2 { drag(user, from: 0.78, to: 0.18) }
        user.photograph("kopf-\(screen)", in: self)
        guard difference(rest, pixels(user, in: page)) > 60 else { return false }
        let bar = user.app.navigationBars.firstMatch
        // Die Startseite hat keine Kopfleiste, dort zählt nur die Zeile mit der Uhrzeit.
        let frame = bar.exists ? bar.frame : CGRect(x: 0, y: 20, width: size.width, height: 0)
        // Neben der Mitte liegen Knöpfe aus Glas, und die untersten Punkte gehören zum Übergang. Bei einem Suchfeld reicht die Leiste bis darunter.
        let areas = [CGRect(x: 0, y: 0, width: size.width, height: max(frame.minY, 1)), CGRect(x: size.width * 0.32, y: frame.minY, width: size.width * 0.30, height: max(frame.height - 13, 1))]
        let before = areas.map { pixels(user, in: $0) }
        drag(user, from: 0.3, to: 0.42)
        for (area, old) in zip(areas, before) {
            let change = difference(old, pixels(user, in: area))
            XCTContext.runActivity(named: "\(screen): Unterschied \(change) von 255 ab Höhe \(Int(area.minY))") { _ in }
            if change > 60 { user.photograph("kopf-\(screen)-durchschein", in: self) }
            XCTAssertLessThanOrEqual(change, 60, "\(screen): Unter Uhrzeit oder Kopfleiste scheint etwas durch, Unterschied \(change) von 255 ab Höhe \(Int(area.minY))")
        }
        return true
    }

    /// Ganz links steht nichts. Von der Kopfleiste bis in die Seite ist der Grund dort überall gleich hell, `Theme.raised` und `Theme.page` liegen 13 auseinander.
    private func seeEvenHead(_ user: Bediener, _ place: String) {
        let bar = user.app.navigationBars.firstMatch.frame
        let found = pixels(user, in: CGRect(x: 3, y: bar.minY + 2, width: 2, height: bar.height + 12))
        let columns = (0..<3).map { channel in stride(from: channel, to: found.count, by: 4).map { Int(found[$0]) } }
        let spread = columns.map { ($0.max() ?? 0) - ($0.min() ?? 0) }.max() ?? 255
        XCTAssertLessThan(spread, 8, "\(place): Der Kopf hat eine Kante, Unterschied \(spread) von 255")
    }

    private func difference(_ old: [UInt8], _ new: [UInt8]) -> Int {
        guard !old.isEmpty, old.count == new.count else { return 255 }
        return zip(old, new).map { abs(Int($0) - Int($1)) }.max() ?? 255
    }

    /// Vier Werte je Bildpunkt: rot, grün, blau und einer ohne Bedeutung.
    private func pixels(_ user: Bediener, in points: CGRect) -> [UInt8] {
        guard let picture = user.app.screenshot().image.cgImage else { XCTFail("Kein Bild"); return [] }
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
