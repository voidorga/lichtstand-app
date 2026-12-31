import XCTest

/// Große Schrift darf nichts abschneiden. Eigene Klasse, damit die CI sie neben den anderen Bildern aufnimmt.
@MainActor
final class SchriftTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testHauptseiten() { show(["heute", "tagebuch", "training", "koerper"], pages: 4) }
    func testDetails() { show(["schlaf", "erholung", "belastung", "stress", "ernaehrung", "assistent", "einstellungen", "startEnde", "startZiele", "schlafziel"], pages: 2) }

    /// Name und Wetter unter der Begrüßung, ihre beiden Blätter und das Blatt eines Werts.
    func testKopfDerUebersicht() {
        let user = Bediener("heute", options: Self.large + ["-frisch", "-eigene", "-wetterfall", "aus"])
        user.expect("Wie heißt du?", timeout: 20); user.settle()
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        user.photograph("gross-kopf", in: self)
        user.tap("Wie heißt du?"); user.expect("Nicht jetzt"); user.settle(); user.photograph("gross-name-blatt", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        user.tap("Wetter einschalten"); user.settle(); user.photograph("gross-wetter-aus", pages: 2, in: self)
        let weather = Bediener("heute", options: Self.large + ["-wetter"])
        weather.tap("Bedeckt, 4 Grad in Hamburg"); weather.expect("Bedeckt in Hamburg"); weather.settle(); weather.photograph("gross-wetter-blatt", pages: 2, in: self)
        weather.tap(weather.app.buttons["Schließen"].firstMatch); weather.settle()
        // Die Ringe der Nachbartage liegen neben dem Bildschirm.
        let rings = weather.app.buttons.matching(NSPredicate(format: "label == %@", "Belastung")).allElementsBoundByIndex, width = weather.app.frame.width
        guard let ring = rings.first(where: { $0.frame.minX >= 0 && $0.frame.maxX <= width }) else { return XCTFail("Der Ring „Belastung“ fehlt") }
        weather.tap(ring) { weather.app.navigationBars["Belastung"].waitForExistence(timeout: 10) }; weather.settle()
        weather.photograph("gross-blatt-belastung", in: self)
    }

    /// Appearance in der größten Schrift: ganz, gesperrt und mit fehlendem Wetter.
    func testAppearance() {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for (options, name, pages) in [(["-wetter"], "", 13), (["-wetterfall", "gesperrt"], "-wetter-gesperrt", 3), (["-ohneglas"], "-ohne-glas", 9), (["-transparenz-reduziert"], "-transparenz", 9)] {
            let user = Bediener("einstellungen", options: largest + options)
            user.tap("Appearance"); user.expect("Wetter anzeigen", timeout: 20); user.settle()
            let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
            user.photograph("riesig-appearance\(name)", pages: pages, in: self)
        }
    }

    /// Neben und unter dem „i“ bleibt jedes Feld frei.
    func testAngaben() {
        let user = Bediener(options: Self.large)
        user.tap("Los geht"); user.settle()
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe: \(small.joined(separator: ", "))")
        let info = user.element("Erklärung zu Größe", in: .button).frame, field = user.app.textFields["Größe in cm"].frame
        XCTAssertFalse(info.insetBy(dx: 0.5, dy: 0.5).intersects(field), "Das „i“ \(info) liegt auf dem Feld \(field)")
        user.photograph("gross-angaben", pages: 3, in: self)
    }

    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private func show(_ screens: [String], pages: Int) {
        showScreens(screens, pages: pages, prefix: "gross-", options: Self.large)
    }
}
