import LichtstandKit
import LichtstandUI
import SwiftUI
import WidgetKit
import XCTest

/// Fotografiert, was hinter den Hauptseiten liegt: Editoren, Auswahlblätter, Widgets.
@MainActor
final class UnterseitenTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testTrainingsseiten() {
        showScreens(["plaene", "plan", "routinen", "uebung", "eigeneUebung", "muskeln"], pages: 3)
        showScreens(["planBearbeiten", "routineBearbeiten", "uebungen", "katalog", "scheiben"], pages: 2)
    }

    /// Eine Übung aus „Zuletzt benutzt“ steht auch unten in der ganzen Liste, ohne Lücke.
    func testUebungslisteOhneLuecken() {
        let user = Bediener("katalog")
        user.expect("Zuletzt benutzt"); user.settle()
        // „Bankdrücken“ steht auch unter „Zuletzt benutzt“ und liegt in der langen Liste weit unten.
        let next = user.element("Bankdrücken an der Multipresse", in: .button)
        for _ in 0..<25 where !(next.exists && next.isHittable) { user.app.swipeUp(velocity: .slow) }
        XCTAssertTrue(next.exists && next.isHittable, "Liste endet zu früh")
        let rows = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bankdrücken, Langhantel")).allElementsBoundByIndex
        XCTAssertTrue(rows.contains { $0.isHittable }, "„Bankdrücken“ fehlt über „Bankdrücken an der Multipresse“")
    }

    func testWeitereBlaetter() { showScreens(["verwalten", "menge", "lebensmittel", "zielKalorien", "zielWasser", "zielGewicht", "zielAuswahl", "mahlzeit", "gericht", "schaetzung", "barcode", "marker", "gemischt", "altersverlauf", "verlaufGewicht", "startEnde"], pages: 2) }

    /// Blätter, die sich nur über einen Knopf öffnen.
    func testBlaetterHinterKnoepfen() {
        var user = Bediener("heute")
        let month = Bediener.written(.dateTime.month(.wide))
        user.tap(month)
        user.settle(); user.photograph("kalender", in: self)
        user = Bediener("verwalten")
        user.tap("Eigenen Eintrag anlegen"); user.settle(); user.photograph("eintrag-neu", in: self)
        user = Bediener("einstellungen")
        user.tap("Lichtstand Intelligence"); user.expect("Ohne Sprachmodell"); user.settle(); user.photograph("einstellungen-assistent", in: self)
    }

    /// Heute steht in der Mitte der Wochenleiste und ist gewählt, die Tage danach sind gesperrt. Darunter stehen die drei Gruppen, zurück geht es in Wochen.
    func testJournal() {
        let user = Bediener("tagebuch"), long = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        func day(_ back: Int) -> XCUIElement { user.element(Bediener.written(long, daysAgo: back), in: .button) }
        user.expect("Heutige Einträge", timeout: 30); user.settle()
        let middle = user.app.frame.midX
        XCTAssertEqual(day(0).frame.midX, middle, accuracy: 4, "Heute steht nicht in der Mitte")
        XCTAssertTrue(day(0).isSelected, "Heute ist nicht gewählt")
        for back in 1...3 {
            XCTAssertTrue(day(-back).exists && !day(-back).isEnabled && day(-back).frame.midX > middle, "In \(back) Tagen: nicht gesperrt oder nicht rechts")
            XCTAssertTrue(day(back).isEnabled && day(back).frame.midX < middle, "Vor \(back) Tagen: nicht wählbar oder nicht links")
        }
        XCTAssertFalse(user.element("Stressiger Tag").exists, "Ab Werk ist zu viel an")
        user.expect(exactly: "Alltag"); user.photograph("journal-heute", in: self)
        for title in ["Nacht", "Bildschirm im Bett", "Automatisch", "Schritte"] { user.expectBelow(title) }
        XCTAssertFalse(user.element("Gefühl am Morgen").exists, "Heute steht die Nacht noch bevor")
        XCTAssertTrue(user.scroll(to: user.element("Einträge verwalten", in: .button)), "Unter „Automatisch“ fehlt „Einträge verwalten“")
        XCTAssertFalse(user.element("Schritte", in: .button).exists, "Automatisches lässt sich antippen")
        user.photograph("journal-heute-unten", in: self)

        for _ in 0..<6 where !day(0).isHittable { user.app.swipeDown() }
        day(0).swipeRight(); user.settle()
        user.tap(day(7)); user.settle()
        user.expect("Einträge vom \(Bediener.written(.dateTime.day().month(.wide), daysAgo: 7))")
        XCTAssertEqual(day(7).frame.midX, middle, accuracy: 4, "Vor einer Woche steht nicht in der Mitte")
        user.photograph("journal-woche-davor", in: self)
        user.expectBelow("Gefühl am Morgen")
        for _ in 0..<6 where !user.app.buttons["Heute"].firstMatch.isHittable { user.app.swipeDown() }
        user.tap(user.app.buttons["Heute"].firstMatch); user.expect("Heutige Einträge")
    }

    /// Jedes Eintragsblatt aus dem Journal in normaler und größter Schrift: Knöpfe groß genug, bis zum Ende zu rollen, und das X schließt.
    func testEintragsblaetter() {
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-umbruch"]
        for (suffix, options) in [("", [String]()), ("-riesig", largest)] {
            let user = Bediener("tagebuch", options: options)
            user.expect("Heutige Einträge", timeout: 30); user.settle()
            // In der Reihenfolge der Seite, `tap` rollt nur nach unten.
            // Wo erst ein Knopf speichert, heißt das X „Abbrechen“.
            for (title, action, cross) in [("Wasser", "Eintragen", "Schließen"), ("Koffein", "Eintragen", "Schließen"), ("Stimmung", "Stimmung: 5 von 5", "Schließen"), ("Alkohol", "Sichern", "Abbrechen"), ("Gewicht", "Eintragen", "Abbrechen")] {
                user.tap(title)
                let main = sheetButton(user, action), close = user.app.buttons[cross].firstMatch
                XCTAssertTrue(main.waitForExistence(timeout: 8) && close.exists, "\(title)\(suffix): Das Blatt öffnet nicht")
                user.settle()
                let small = user.smallTargets()
                XCTAssertTrue(small.isEmpty, "\(title)\(suffix): Zu kleine Knöpfe: \(small.joined(separator: ", "))")
                user.photograph("blatt-\(title)\(suffix)", pages: suffix.isEmpty ? 1 : 4, in: self)
                if suffix.isEmpty { XCTAssertLessThan(gapBelow(user, main), 120, "\(title): Das Blatt ist höher als sein Inhalt") }
                XCTAssertTrue(user.isReachable(main) || user.scroll(to: main), "\(title)\(suffix): „\(action)“ ist nicht zu erreichen")
                user.tap(close)
                XCTAssertTrue(close.waitForNonExistence(timeout: 8), "\(title)\(suffix): Das Blatt bleibt offen"); user.settle()
            }
        }
    }

    /// Platz zwischen dem untersten Knopf eines Blatts und dem Bildschirmrand, bei passender Höhe rund 56 Punkt.
    private func gapBelow(_ user: Bediener, _ main: XCUIElement) -> CGFloat {
        let undo = sheetButton(user, "Letzten Eintrag löschen")
        return user.app.frame.maxY - (undo.exists ? undo : main).frame.maxY
    }

    /// Knopf im rollenden Teil eines Blatts. „Eintragen“ heißt auch das Plus in der Leiste dahinter.
    private func sheetButton(_ user: Bediener, _ start: String) -> XCUIElement {
        user.app.scrollViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// Eigene Menge eintragen und wieder löschen, Erklärung hinter dem „i“, und beim Tippen des Gewichts bleibt „Eintragen“ über der Tastatur.
    func testEintragsblaetterBedienen() {
        let user = Bediener("tagebuch", options: ["-meldung-steht"])
        user.expect("Heutige Einträge", timeout: 30); user.settle()
        user.tap("Wasser"); user.settle()
        user.tap(sheetButton(user, "Eintragen")); user.expect("330 ml Wasser eingetragen"); user.settle(); user.photograph("blatt-Wasser-meldung", in: self)
        let notice = user.element("330 ml Wasser eingetragen").frame
        for title in ["Letzten Eintrag löschen", "Eintragen", "Schließen"] {
            let button = title == "Schließen" ? user.app.buttons[title].firstMatch : sheetButton(user, title)
            XCTAssertTrue(button.exists && !notice.intersects(button.frame), "Die Meldung verdeckt „\(title)“")
        }
        Bediener.release(.meldung)
        XCTAssertTrue(user.element("330 ml Wasser eingetragen").waitForNonExistence(timeout: 10), "Der Hinweis bleibt stehen")
        user.tap("Letzten Eintrag löschen"); user.expect("330 ml Wasser gelöscht")
        Bediener.release(.meldung)
        XCTAssertTrue(user.element("330 ml Wasser gelöscht").waitForNonExistence(timeout: 10), "Der Hinweis bleibt stehen")
        user.tap("Schließen"); user.settle()

        user.tap("Alkohol"); user.settle()
        user.tap("Erklärung zu Alkohol"); user.expect("0 zählt als Tag ohne"); user.settle(); user.photograph("blatt-Alkohol-erklaerung", in: self)
        // Zwei Blätter übereinander: Nur das X der Erklärung heißt „Schließen“, das darunter „Abbrechen“.
        user.tap(user.app.buttons["Schließen"].firstMatch)
        XCTAssertTrue(user.element("0 zählt als Tag ohne").waitForNonExistence(timeout: 8), "Die Erklärung bleibt offen"); user.settle()
        user.tap("Sichern")
        XCTAssertTrue(user.element("Sichern", in: .button).waitForNonExistence(timeout: 8), "Das Blatt bleibt offen"); user.settle()

        user.tap("Gewicht"); user.settle()
        let field = user.app.textFields["Gewicht in kg"].firstMatch
        user.tap(field) { user.app.keyboards.firstMatch.waitForExistence(timeout: 15) }
        user.settle(); user.photograph("blatt-Gewicht-tastatur", in: self)
        let enter = sheetButton(user, "Eintragen")
        XCTAssertTrue(user.isReachable(enter), "„Eintragen“ liegt unter der Tastatur")
        user.tap(enter); user.expect("kg eingetragen")
        Bediener.release(.meldung)
    }

    // MARK: Standardgetränke

    private static let own = ["-eigene", "-zugriffgefragt"]
    /// Eine Zeile oder Kachel, deren Name genau so beginnt. „Glas“ steckt sonst auch in „Kleines Glas“.
    private func drink(_ name: String, _ user: Bediener) -> XCUIElement { user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ", ")).firstMatch }
    private func exact(_ name: String, _ user: Bediener) -> XCUIElement { user.app.buttons[name].firstMatch }

    private func openDrinks(_ page: String, _ user: Bediener) {
        user.tap("Profil"); user.settle()
        let row = drink(page, user)
        if !row.exists { _ = user.scroll(to: row) }
        XCTAssertTrue(user.reach(row), "Die Zeile „\(page)“ fehlt im Profil"); user.tap(row) { user.sheetTitle(page).waitForExistence(timeout: 10) }
        user.settle()
    }
    /// Der Hauptknopf eines Blatts schließt es.
    private func close(_ title: String, with button: String, _ user: Bediener) {
        user.tap(exact(button, user)) { user.sheetTitle(title).waitForNonExistence(timeout: 10) }
        user.settle()
    }
    private func write(_ text: String, into field: String, deleting count: Int = 0, _ user: Bediener) {
        user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count) + text, into: user.app.textFields[field].firstMatch,
                  at: user.app.textFields[field].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)))
    }
    private func add(_ name: String, _ user: Bediener) {
        user.tap("Getränk hinzufügen"); user.expect("Neues Getränk"); user.settle()
        write(name, into: "Name", user); user.tap(exact("Fertig", user)); user.settle()
        close("Neues Getränk", with: "Hinzufügen", user)
    }

    /// Anlegen, ändern, verschieben und entfernen. Erst „Sichern“ gilt, danach stehen die Getränke im Menü hinter dem Plus und im Blatt, auch nach einem Neustart. Zurückgesetzt wird nur die Liste.
    func testStandardgetraenke() {
        var user = Bediener("einstellungen", options: Self.own + ["-frisch"])
        openDrinks("Wasser", user)
        user.expectBelow("Diese Getränke stehen beim Eintragen als Kacheln bereit"); user.photograph("getraenke-wasser", in: self)
        XCTAssertFalse(user.element("Auf Vorgabe zurücksetzen").exists, "Ohne Änderung gibt es nichts zurückzusetzen")
        XCTAssertFalse(exact("Sichern", user).isEnabled, "Ohne Änderung gibt es nichts zu sichern")

        user.tap("Getränk hinzufügen"); user.expect("Neues Getränk"); user.settle(); user.photograph("getraenk-neu", in: self)
        XCTAssertFalse(exact("Hinzufügen", user).isEnabled, "Ohne Namen lässt sich ein Getränk anlegen")
        XCTAssertTrue(user.smallTargets().isEmpty, "Zu kleine Knöpfe: \(user.smallTargets().joined(separator: ", "))")
        write("Trinkflasche", into: "Name", user); user.settle(); user.photograph("getraenk-name", in: self)
        user.tap(exact("Fertig", user)); user.expect("Ersetzt dort „Flasche“"); close("Neues Getränk", with: "Hinzufügen", user)
        XCTAssertTrue(drink("Trinkflasche", user).label.contains("750 ml"), "Die Menge fehlt an der neuen Zeile")
        XCTAssertFalse(drink("Flasche", user).label.contains("Im Plus-Menü"), "Drei Getränke stehen im Plus-Menü, Platz ist für zwei")

        user.tap(drink("Kleines Glas", user)); user.expect("Getränk ändern"); user.settle()
        write("5", into: "Menge in ml", deleting: 4, user); user.settle(); user.photograph("getraenk-menge", in: self)
        user.tap(exact("Fertig", user)); user.expect("Gib 10 bis 3.000 ml ein"); user.settle(); user.photograph("getraenk-fehler", in: self)
        XCTAssertFalse(exact("Übernehmen", user).isEnabled, "5 ml lassen sich übernehmen")
        write("200", into: "Menge in ml", deleting: 4, user); user.tap(exact("Fertig", user)); user.settle()
        close("Getränk ändern", with: "Übernehmen", user)
        XCTAssertTrue(drink("Kleines Glas", user).label.contains("200 ml"), "Die neue Menge steht nicht da")

        user.tap("Bearbeiten"); user.expect("Zieh ein Getränk an den Griffen"); user.settle(); user.photograph("getraenke-bearbeiten", in: self)
        XCTAssertTrue(user.smallTargets().isEmpty, "Zu kleine Knöpfe: \(user.smallTargets().joined(separator: ", "))")
        let first = exact("Kleines Glas entfernen", user), last = exact("Trinkflasche entfernen", user)
        // Der Griff steht rechts in der Zeile. Losgelassen wird auf der letzten Zeile: Unter dem Abschnitt nimmt iOS das Verschieben zurück.
        let from = user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: user.app.frame.maxX - 40, dy: first.frame.midY))
        let to = user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: user.app.frame.maxX - 40, dy: last.frame.midY + 12))
        from.press(forDuration: 0.7, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.5); user.settle()
        XCTAssertGreaterThan(first.frame.minY, last.frame.minY, "Das Getränk ist nicht ans Ende gewandert")
        user.tap(exact("Glas entfernen", user)); user.expect("Was du schon eingetragen hast, bleibt"); user.settle(); user.photograph("getraenke-entfernt", in: self)
        user.tap(exact("Fertig", user)); user.settle()
        user.expectBelow("Auf Vorgabe zurücksetzen"); close("Wasser", with: "Sichern", user)

        user = Bediener("heute", options: Self.own + ["-meldung-steht"])
        user.open(tab: "Eintragen"); XCTAssertTrue(exact("750 ml Wasser eintragen", user).waitForExistence(timeout: 10), "Nach dem Neustart fehlt das eigene Getränk"); user.settle()
        user.photograph("getraenke-plus", in: self)
        for amount in ["250", "500"] { XCTAssertFalse(exact("\(amount) ml Wasser eintragen", user).exists, "\(amount) ml steht noch im Menü") }
        user.tap(exact("750 ml Wasser eintragen", user)); user.expect("750 ml Wasser eingetragen"); Bediener.release(.meldung); user.settle()

        user.openEntry("Wasser"); user.settle(); user.photograph("getraenke-blatt", in: self)
        user.tap("Anpassen"); XCTAssertTrue(user.app.navigationBars["Wasser"].waitForExistence(timeout: 10), "„Anpassen“ öffnet die Seite nicht"); user.settle()
        // Drei Blätter übereinander: Das neue Getränk muss im Entwurf darunter ankommen.
        add("Krug", user); XCTAssertTrue(drink("Krug", user).exists, "Das neue Getränk fehlt auf der Seite")
        user.tap("Auf Vorgabe zurücksetzen"); user.expect("Dein Ziel und deine Einträge bleiben"); user.settle(); user.photograph("getraenke-zuruecksetzen", in: self)
        user.tap(user.app.alerts.buttons["Zurücksetzen"].firstMatch); user.settle()
        user.tap(user.app.navigationBars["Wasser"].buttons.firstMatch); user.expect("Deine Getränke sind noch nicht gesichert"); user.settle(); user.photograph("getraenke-verwerfen", in: self)
        user.tap(user.app.alerts.buttons["Abbrechen"].firstMatch); user.settle()
        user.tap(exact("Sichern", user)) { user.app.navigationBars["Wasser"].waitForNonExistence(timeout: 10) }
        user.settle(); user.expect("250 ml"); user.expect("Letzten Eintrag löschen")
        XCTAssertFalse(user.element("Trinkflasche").exists, "Nach dem Zurücksetzen steht das eigene Getränk noch da")
    }

    /// Sechs Getränke sind das Ende, ohne eines führt das Blatt zum Anlegen, und das Menü hinter dem Plus lässt die Kapsel weg.
    func testGetraenkeLeerUndVoll() {
        var user = Bediener("einstellungen", options: Self.own + ["-frisch"])
        openDrinks("Koffein", user)
        user.expect("Orientierung für gesunde Erwachsene"); user.photograph("getraenke-koffein", in: self)
        for name in ["Matcha", "Mate"] { add(name, user) }
        user.expectBelow("Mehr als sechs passen nicht"); user.settle(); user.photograph("getraenke-voll", in: self)
        XCTAssertFalse(user.element("Getränk hinzufügen").exists, "Ein siebtes Getränk lässt sich anlegen")
        close("Koffein", with: "Sichern", user)

        user = Bediener("heute", options: Self.own)
        user.openEntry("Koffein"); user.settle(); user.photograph("getraenke-blatt-sechs", in: self)
        user.tap("Erklärung zu Koffein"); user.expect("Ein eigenes Ziel ist das nicht"); user.settle(); user.photograph("getraenke-koffein-erklaerung", in: self)
        // Beide Blätter haben ein X namens „Schließen“, gemeint ist das obere.
        guard let top = user.front(user.app.buttons.matching(identifier: "Schließen")) else { return XCTFail("Die Erklärung hat kein erreichbares X") }
        user.tap(top) { user.element("Ein eigenes Ziel ist das nicht").waitForNonExistence(timeout: 10) }
        user.settle(); user.tap("Anpassen"); XCTAssertTrue(user.app.navigationBars["Koffein"].waitForExistence(timeout: 10), "„Anpassen“ öffnet die Seite nicht"); user.settle()
        user.tap("Bearbeiten"); user.settle()
        for name in ["Mate", "Matcha", "Energydrink", "Schwarztee", "Filterkaffee", "Espresso"] { user.tap(exact("\(name) entfernen", user)); user.settle() }
        user.expect("Keine Standardgetränke"); user.photograph("getraenke-leer", in: self)
        user.tap(exact("Sichern", user)) { user.app.navigationBars["Koffein"].waitForNonExistence(timeout: 10) }
        user.settle(); user.expect("Standardgetränke anlegen"); user.photograph("getraenke-blatt-leer", in: self)

        user = Bediener("heute", options: Self.own)
        user.open(tab: "Eintragen"); XCTAssertTrue(exact("250 ml Wasser eintragen", user).waitForExistence(timeout: 10), "Das Wasser fehlt im Menü"); user.settle()
        XCTAssertFalse(user.element("Koffein eintragen").exists, "Ein entferntes Getränk steht noch im Menü"); user.photograph("getraenke-plus-ohne-koffein", in: self)
    }

    /// Seite, Blatt und Bearbeiten in größter Schrift: alles zu erreichen, nichts abgeschnitten.
    func testGetraenkeGross() {
        let user = Bediener("einstellungen", options: Self.own + ["-frisch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-umbruch"])
        for page in ["Wasser", "Koffein"] {
            if page == "Wasser" { openDrinks(page, user) } else {
                let row = drink(page, user); XCTAssertTrue(user.reach(row), "Die Zeile „\(page)“ fehlt im Profil"); user.tap(row) { user.sheetTitle(page).waitForExistence(timeout: 10) }; user.settle()
            }
            user.photograph("getraenke-\(page)-riesig", pages: 6, in: self)
            let new = exact("Getränk hinzufügen", user); XCTAssertTrue(user.reach(new), "\(page): „Getränk hinzufügen“ ist nicht zu erreichen"); user.tap(new)
            user.expect("Neues Getränk"); user.settle(); user.photograph("getraenk-\(page)-riesig", pages: 5, in: self)
            XCTAssertTrue(user.smallTargets().isEmpty, "\(page): Zu kleine Knöpfe: \(user.smallTargets().joined(separator: ", "))")
            user.tap(exact("Abbrechen", user)) { user.sheetTitle("Neues Getränk").waitForNonExistence(timeout: 10) }
            user.settle()
            // Der Knopf steht über der Liste und ist unten auf der Seite nicht geladen.
            let edit = exact("Bearbeiten", user); for _ in 0..<8 where !edit.exists { user.drag(from: 0.4, to: 0.65) }
            XCTAssertTrue(user.reach(edit), "\(page): „Bearbeiten“ ist nicht zu erreichen"); user.tap(edit); user.settle()
            user.photograph("getraenke-\(page)-bearbeiten-riesig", pages: 5, in: self)
            user.tap(user.app.navigationBars[page].buttons.firstMatch) { user.app.navigationBars[page].waitForNonExistence(timeout: 10) }
            user.settle()
        }
    }

    /// Auch ohne eingeschaltete Einträge steht „Nacht“ da und führt zur Auswahl. „Gefühl am Morgen“ allein zählt heute nicht.
    func testJournalOhneNacht() {
        let user = Bediener("tagebuch")
        user.expect("Heutige Einträge", timeout: 30); user.settle()
        user.tap("Einträge verwalten"); user.settle()
        for name in ["Spät gegessen", "Spät trainiert", "Bildschirm im Bett"] { user.toggle("\(name) anzeigen") }
        user.tap("Schließen"); user.settle()
        let choose = user.element("Einträge auswählen", in: .button)
        XCTAssertTrue(choose.exists, "Unter „Nacht“ fehlt der Weg zur Auswahl")
        for _ in 0..<6 where !user.isReachable(choose) { user.app.swipeDown() }
        user.expect(exactly: "Nacht"); user.photograph("journal-ohne-nacht", in: self)
        user.tap(choose); user.expectBelow("Eigenen Eintrag anlegen")
    }

    /// Ein Eintrag wandert in die andere Gruppe und bleibt dort.
    func testJournalVerschieben() {
        let user = Bediener("verwalten")
        user.tap("Muskelkater: Aktionen"); user.settle(); user.photograph("verwalten-aktionen", in: self)
        user.tap("Zu „Nacht“ verschieben"); user.settle()
        user.expectBelow("Muskelkater: Aktionen")
        user.tap("Muskelkater: Aktionen"); user.expect("Zu „Alltag“ verschieben")
    }

    /// Ohne Ergebnisse öffnet „Einblicke“ ein Blatt, das sagt, was kommt und was fehlt. Mit Ergebnissen öffnet der Knopf die Seite.
    func testEinblickeOhneErgebnisse() {
        let empty = ["-eigene", "-frisch"], large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-umbruch"]
        let cases: [(name: String, options: [String], texts: [String])] = [
            ("ohne-zugriff", empty, ["Zugriff anfragen", "Mindestens 5 Tage ohne"]),
            ("ohne-eintrag", empty + ["-zugriffgefragt"], ["Mindestens 5 Tage mit", "Mindestens 5 Tage ohne", "Die Nacht danach"]),
            ("fortschritt", ["-einblicke-leer", "fortschritt"], ["Das fehlt noch", "von 5 Tagen", "Hoher Wert"]),
            ("unklar", ["-einblicke-leer", "unklar"], ["Noch kein klarer Unterschied"]),
            ("naechte", ["-einblicke-leer", "naechte"], ["Es fehlen Messwerte"])
        ]
        for (suffix, size) in [("", [String]()), ("-riesig", large)] {
            for (name, options, texts) in cases {
                let user = openInsights(options + size)
                user.expect("Verstanden"); user.settle()
                XCTAssertTrue(user.app.staticTexts["Beispiel"].exists, "\(name)\(suffix): Die Karte heißt nicht Beispiel")
                let small = user.smallTargets()
                XCTAssertTrue(small.isEmpty, "\(name)\(suffix): Zu kleine Knöpfe: \(small.joined(separator: ", "))")
                user.photograph("einblicke-\(name)\(suffix)", pages: suffix.isEmpty ? 2 : 6, in: self)
                for text in texts { user.expect(text) }
                user.tap("Verstanden")
                XCTAssertTrue(user.element("Verstanden").waitForNonExistence(timeout: 10), "\(name)\(suffix): Das Blatt bleibt offen")
            }
            // Die Seite ohne Ergebnisse, wie sie sieht, wer sie schon beim Laden geöffnet hat. Dort steht dasselbe.
            let page = Bediener("einblicke", options: ["-einblicke-leer", "fortschritt"] + size)
            page.expect("Das fehlt noch", timeout: 20); page.settle()
            page.photograph("einblicke-seite\(suffix)", pages: suffix.isEmpty ? 3 : 6, in: self)
        }
    }

    /// Kommen Ergebnisse, während das Blatt offen ist, führt sein Knopf auf die Seite.
    func testEinblickeKommenImBlatt() {
        let user = openInsights(["-einblicke-leer", "kommt"])
        user.expect("Verstanden"); user.expect("Das fehlt noch"); user.settle()
        let button = user.element("Einblicke ansehen", in: .button)
        // Beim Rechnen gilt ein Ruf nur für das, was schon wartet.
        for _ in 0..<10 where !button.exists { Bediener.release(.rechnen); _ = button.waitForExistence(timeout: 2) }
        user.expect("Deine Einblicke sind da"); user.settle()
        XCTAssertFalse(user.element("Das fehlt noch").exists, "Ergebnisse da, aber es fehlt noch etwas")
        user.photograph("einblicke-kommen", in: self)
        user.tap("Einblicke ansehen")
        user.expect("Gute Einflüsse"); user.settle()
        XCTAssertFalse(user.element("Einblicke ansehen").exists, "Das Blatt liegt noch über der Seite")
        user.photograph("einblicke-nach-blatt", in: self)
    }

    func testEinblickeMitErgebnissen() {
        let user = openInsights([])
        user.expect("Gute Einflüsse"); user.settle(); user.photograph("einblicke-ergebnisse", in: self)
        XCTAssertFalse(user.element("Verstanden").exists, "Mit Ergebnissen kommt kein Blatt")
        user.tap("Erklärung zu Einblicke"); user.expect("Ob es die Ursache ist"); user.settle(); user.photograph("einblicke-erklaerung", in: self)
        // Nach einem Ladefehler erklärt die Seite, was los ist, nicht das Blatt.
        let failed = openInsights(["-eigene", "-frisch", "-ladefehler"])
        failed.expect("Laden hat nicht geklappt")
        XCTAssertTrue(failed.app.navigationBars.buttons["Einblicke"].waitForNonExistence(timeout: 10), "Der Knopf öffnet die Seite nicht")
        XCTAssertFalse(failed.element("Verstanden").exists, "Nach einem Ladefehler kommt kein Blatt")
    }

    private func openInsights(_ options: [String]) -> Bediener {
        let user = Bediener("tagebuch", options: options)
        user.settle()
        XCTAssertTrue(user.element("Einträge werden geladen").waitForNonExistence(timeout: 30), "Das Journal lädt endlos")
        user.tap("Einblicke")
        return user
    }

    /// Zeichnet die Widgets in echter Größe, ohne sie auf einen Home-Bildschirm zu legen.
    func testWidgets() throws {
        let full = StandEntry.sample(Date()), empty = StandEntry(date: Date(), snapshot: nil)
        for (name, stand) in [("voll", full), ("leer", empty)] {
            try draw("widgets-\(name)") {
                HStack {
                    self.home(170, .recovery) { EinWertView(entry: WertEntry(stand: stand, metric: .recovery)) }
                    self.home(170, .load) { EinWertView(entry: WertEntry(stand: stand, metric: .load)) }
                }
                self.home(364, .recovery) { DreiWerteView(stand: stand) }
                self.home(364, .energy) { EnergieView(entry: stand) }
                HStack {
                    self.home(170, .sleep, isNight: true) { NachtView(entry: stand) }
                    self.home(170, .stress) { WasserView(entry: stand) }
                }
                HStack {
                    self.home(170, .stress) { EinWertView(entry: WertEntry(stand: stand, metric: .stress)) }
                    self.home(170, .load) { TagesringeView(entry: stand) }
                }
            }
            try draw("klein-\(name)") {
                HStack(spacing: 14) {
                    ForEach([Metric.recovery, .load, .sleep], id: \.self) { SperrRundView(entry: WertEntry(stand: stand, metric: $0)).frame(width: 72, height: 72).clipShape(.circle) }
                }
                SperrRechteckView(stand: stand).frame(width: 172, height: 76)
                Text("Uhr").font(.caption)
                HStack(spacing: 14) {
                    ForEach([Metric.recovery, .energy, .stress], id: \.self) { KomplikationRund(metric: $0, snapshot: stand.today).frame(width: 47, height: 47).clipShape(.circle) }
                }
                ForEach([Metric.recovery, .energy, .stress], id: \.self) { KomplikationRechteck(metric: $0, snapshot: stand.today).frame(width: 162, height: 69) }
            }
        }
    }

    /// Zeichnet die Live-Aktivität des Krafttrainings in jedem Zustand, auf dem Sperrbildschirm und in der Dynamic Island, und misst ihre Höhe.
    func testLiveAktivitaet() throws {
        let pictures = liveStates()
        XCTAssertEqual(Set(pictures.map { $0.picture.stand.phase }), Set(KraftStand.Phase.allCases), "Ein Zustand fehlt in den Bildern")
        for (name, picture) in pictures {
            try draw("live-\(name)") {
                self.lock(picture)
                self.lock(picture).environment(\.isLuminanceReduced, true)
                self.lock(picture).environment(\.dynamicTypeSize, .xxxLarge)
                self.lock(picture).environment(\.dynamicTypeSize, .accessibility5)
                HStack(spacing: 60) { KraftInselLinks(picture: picture); KraftInselRechts(picture: picture) }.padding(.horizontal, 12).frame(height: 37).background(.black, in: .capsule)
                KraftInselMinimal(picture: picture).frame(width: 31, height: 31).padding(3).background(.black, in: .circle)
                VStack(spacing: 0) { HStack { KraftInselTitel(picture: picture); Spacer(); KraftInselWerte(picture: picture) }.frame(height: 37); KraftInselInhalt(picture: picture) }
                    .padding(EdgeInsets(top: 0, leading: 20, bottom: KraftInselInhalt.bottom, trailing: 20)).frame(width: 371).background(.black, in: .rect(cornerRadius: 40))
            }
            // Ab 160 Punkt schneidet iOS unten ab, dort stehen die Knöpfe.
            for size in DynamicTypeSize.allCases {
                let card = UIHostingController(rootView: KraftAktivitaetAnsicht(picture: picture).environment(\.dynamicTypeSize, size))
                let height = card.sizeThatFits(in: CGSize(width: 350, height: CGFloat.greatestFiniteMagnitude)).height
                XCTAssertLessThanOrEqual(height, 160, "\(name) ist in Schriftgröße \(size) zu hoch")
                // Die Reihe neben der Kamera baut iOS, messen lässt sich nur der Teil darunter.
                let island = UIHostingController(rootView: KraftInselInhalt(picture: picture).environment(\.dynamicTypeSize, size))
                let lower = island.sizeThatFits(in: CGSize(width: 331, height: CGFloat.greatestFiniteMagnitude)).height
                XCTAssertLessThanOrEqual(lower, KraftInselInhalt.highest, "\(name) ist in der Insel in Schriftgröße \(size) zu hoch")
            }
        }
        // Schlummernder und klingelnder Wecker
        try draw("live-wecker") {
            ForEach([Date().addingTimeInterval(9 * 60), nil], id: \.self) { fires in
                WeckerAktivitaetAnsicht(fires: fires).frame(width: 364).background(Theme.page).clipShape(.rect(cornerRadius: 26))
            }
        }
    }

    private func lock(_ picture: KraftBild) -> some View {
        KraftAktivitaetAnsicht(picture: picture).frame(width: 371).background(Theme.Fitness.lockGround).clipShape(.rect(cornerRadius: 30))
    }

    /// Jeder Zustand entsteht wie in der App aus einem Training, keiner ist von Hand zusammengesetzt.
    private func liveStates() -> [(name: String, picture: KraftBild)] {
        let now = Date(), start = now.addingTimeInterval(-1500)
        func training() -> StrengthSession {
            StrengthSession(title: "Ganzkörper A", start: start, blocks: [
                ExerciseBlock(exerciseID: "Schrägbankdrücken mit Kurzhanteln", sets: (0..<4).map { _ in StrengthSet(weightKg: 60, reps: 8) }, restSeconds: 90),
                ExerciseBlock(exerciseID: "Unterarmstütz", sets: [StrengthSet(seconds: 40)]),
            ])
        }
        func picture(_ session: StrengthSession, pulse: Int? = nil, isStale: Bool = false) -> KraftBild {
            let stand = session.activityState(at: now, pulse: pulse.flatMap { TrainingPulse(bpm: $0, measuredAt: now) }) { block, set in
                KraftStand.SetLine(exercise: block.exerciseID, title: "Satz \((block.sets.firstIndex { $0.id == set.id } ?? 0) + 1)",
                                   amount: set.seconds.map { "\($0) s" } ?? (set.reps > 0 ? "62,5 kg × \(set.reps)" : nil))
            }
            return KraftBild(id: session.id, title: session.title, stand: stand, isStale: isStale, now: now)
        }
        func lift(_ session: inout StrengthSession, _ index: Int, from: TimeInterval, to: TimeInterval?) {
            session.startSet(session.blocks.flatMap(\.sets)[index].id, at: now.addingTimeInterval(from))
            // Eine Halteübung zählt nur nach Zeit als geschafft.
            if let to { session.finishSet(isTimed: session.blocks.flatMap(\.sets)[index].isTimed, at: now.addingTimeInterval(to)) }
        }
        let ready = training()
        var working = training(); lift(&working, 0, from: -300, to: -260); lift(&working, 1, from: -42, to: nil)
        var resting = training(); lift(&resting, 0, from: -70, to: -28)
        var paused = working; paused.pauseTraining(at: now.addingTimeInterval(-10))
        var hold = training(); for index in 0..<4 { lift(&hold, index, from: -600 + 100 * Double(index), to: -560 + 100 * Double(index)) }
        var done = hold; lift(&done, 4, from: -80, to: -40); lift(&hold, 4, from: -12, to: nil)
        var over = done; over.reopen(over.blocks[1].sets[0].id, at: now.addingTimeInterval(-60)); lift(&over, 4, from: -52, to: nil)
        var open = training(); open.blocks[0].sets[0].reps = 0; lift(&open, 0, from: -30, to: nil)
        return [("bereit", picture(ready)), ("satz", picture(working)), ("satz-puls", picture(working, pulse: 131)), ("ohne-wiederholungen", picture(open)), ("halten", picture(hold, pulse: 131)), ("halten-drueber", picture(over)),
                ("pause", picture(resting)), ("pause-puls", picture(resting, pulse: 118)), ("pause-vorbei", picture(resting, isStale: true)), ("pausiert", picture(paused, pulse: 96)),
                ("erledigt", picture(done)), ("leer", picture(StrengthSession(title: "Freies Training", start: start, blocks: [])))]
    }

    private func home(_ width: CGFloat, _ metric: Metric, isNight: Bool = false, @ViewBuilder _ content: () -> some View) -> some View {
        content().padding(16).frame(width: width, height: 170)
            .background { if isNight { WidgetHimmel() } else { WidgetNight(color: metric.color) } }.clipShape(.rect(cornerRadius: 26))
    }

    private func draw(_ name: String, @ViewBuilder _ content: @escaping () -> some View) throws {
        let renderer = ImageRenderer(content: VStack(spacing: 14) { content() }.padding(20).background(Color(white: 0.16)).environment(\.colorScheme, .dark))
        renderer.scale = 2
        let picture = XCTAttachment(image: try XCTUnwrap(renderer.uiImage, "\(name) lässt sich nicht zeichnen"), quality: .original)
        picture.name = name; picture.lifetime = .keepAlways
        add(picture)
    }
}
