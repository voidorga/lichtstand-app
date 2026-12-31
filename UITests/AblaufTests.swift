import UIKit
import XCTest

/// Bedient die wichtigsten Wege wie ein Nutzer.
@MainActor
final class AblaufTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Der ganze Weg mit Antworten auf jeder Seite, beim Berechnen mit dem Finger. Zurück behält, was eingetragen ist, und danach steht alles dort, wo es hingehört.
    func testEinrichtung() throws {
        let user = Bediener(options: ["-ohne-dialog", "-zugriffgefragt", "-nacht", "-bewegung", "-rechenweg-haelt", "-flug-haelt", "-schreiben-abgelehnt", "-meldung-steht", "-umbruch"])
        user.expect("klar gelesen", timeout: 20); user.settle(); user.photograph("einrichtung-01-start", in: self)
        user.tap("Los geht"); user.expect("Schritt 2 von 12")
        // Getippt wird auf den Rand der Karte, nicht auf das Feld.
        let name = user.app.textFields["Name"], height = user.app.textFields["Größe in cm"], weight = user.app.textFields["Gewicht in kg"]
        user.type(" Kim ", into: name, at: cardEdge(beside: name, user))
        user.photograph("einrichtung-02-name-tastatur", in: self)
        user.app.typeText("\n")
        XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 10), "Die Tastatur bleibt offen")
        see("02-name", user)
        // Ein Doppeltipp darf den Startwert des Rads auf der nächsten Seite nicht bestätigen.
        user.app.buttons["Weiter"].firstMatch.doubleTap(); user.settle(); user.expect("Schritt 3 von 12"); see("03-geburtstag", user)
        user.tap("Weiter"); user.expect("Schritt 4 von 12"); user.settle()
        XCTAssertFalse(user.app.buttons["Weiter"].firstMatch.isEnabled, "„Weiter“ geht ohne Wahl")
        user.tap("Männlich"); see("04-geschlecht", user)
        user.tap("Weiter"); user.expect("Schritt 5 von 12")
        user.type("180", into: height, at: cardEdge(beside: height, user))
        user.type("80", into: weight, at: cardEdge(beside: weight, user))
        user.photograph("einrichtung-05-koerper-tastatur", in: self)
        user.tap(user.app.buttons["Fertig"].firstMatch); see("05-koerper", user)
        user.tap("Weiter"); user.expect("Schritt 6 von 12")
        user.tap("Zurück"); user.expect("Schritt 5 von 12"); user.settle()
        XCTAssertEqual(height.value as? String, "180", "Zurück vergisst die Größe"); XCTAssertEqual(weight.value as? String, "80", "Zurück vergisst das Gewicht")
        user.tap("Weiter"); user.expect("Schritt 6 von 12"); user.tap("Etwas unterwegs"); see("06-aktivitaet", user)
        user.tap("Weiter"); user.expect("Schritt 7 von 12"); user.tap("Schlaf"); see("07-schwerpunkt", user)
        user.tap("Weiter"); user.expect("Schritt 8 von 12"); see("08-erinnerungen", user)
        user.tap("Weiter"); user.expect("Schritt 9 von 12"); see("09-health", user)
        for other in ["Später", "Überspringen"] { XCTAssertFalse(user.element(other).exists, "Neben dem Knopf zum Dialog von Apple Health steht „\(other)“") }
        user.tap("Erklärung zu Apple Health"); user.expect("Geschrieben werden"); user.settle(); user.photograph("einrichtung-09-health-erklaerung", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle()
        user.tap("Weiter"); user.expect("Schritt 10 von 12", timeout: 20); user.expect("Deine Daten sind da"); see("10-berechnen", user)
        // Zwei Wochen Verbrauch sind da, dann zählen Stufe und Schritte nicht und stehen auch nicht da.
        for used in ["30 Jahre", "Männlich", "180 cm", "80 kg", "Bewegung aus Apple Health"] { user.expect(used) }
        for unused in ["Etwas unterwegs", "Schritte"] { XCTAssertFalse(user.element(unused, in: .staticText).exists, "„\(unused)“ steht da, obwohl es nicht zählt") }
        user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.49)).press(forDuration: 4)
        seeSteps(user, prefix: "einrichtung-10-", basal: "1.780 kcal", movement: "+ 620 kcal", source: "Bewegung aus Apple Health", goal: "2.400")
        user.expect("Berechnet aus deinen Angaben und Apple Health."); user.expect("128 g"); see("11-ziele", user)
        user.toggle("Jeden Tag anpassen", turnsOn: true); user.expect("Kalorien heute"); user.settle(); user.photograph("einrichtung-11-ziele-taeglich", in: self)
        user.tap("Weiter"); user.expect("Alles bereit, Kim", timeout: 20)
        // Aus der einen Nacht gibt es einen Schlafwert, für die Erholung fehlt der Vergleich.
        user.expect("Deine ersten Werte sind da", timeout: 30); user.settle()
        XCTAssertTrue(ring("Schlaf", user).contains("Prozent"), "Der Ring „Schlaf“ ist trotz der Nacht leer: \(ring("Schlaf", user))")
        XCTAssertFalse(ring("Erholung", user).contains("Prozent"), "Erholung ohne HRV: \(ring("Erholung", user))")
        user.photograph("einrichtung-12-fertig", pages: 2, in: self)
        let landed = seeFlight(user)
        user.expect("Guten Tag, Kim!", timeout: 20); user.settle(); user.photograph("einrichtung-13-uebersicht", in: self)
        let rings = overviewRings(user)
        for (name, place) in landed {
            let ring = try XCTUnwrap(rings[name], "Der Ring „\(name)“ fehlt in der Übersicht")
            XCTAssertTrue(abs(place.midX - ring.midX) < 3 && abs(place.minY - ring.minY) < 3, "„\(name)“ landet neben seinem Platz: \(place) statt \(ring)")
        }
        XCTAssertFalse(user.element("Schritt 12 von 12").exists, "Die Einrichtung liegt noch über der Übersicht")
        XCTAssertFalse(user.element("Wie heißt du?").exists, "Die App fragt, obwohl der Name da ist")
        XCTAssertTrue(user.app.buttons["schwerpunkt"].firstMatch.waitForExistence(timeout: 20), "Nach dem Öffnen fehlt der Schwerpunkt")
        // Das Gewicht nahm Apple Health nicht an. Dazu kommt hier nichts, erst beim nächsten eigenen Eintrag.
        XCTAssertFalse(user.app.alerts.firstMatch.exists, "Nach der Einrichtung erscheint ein Hinweis")
        user.open(tab: "Eintragen"); user.tap("250 ml"); user.expect("Der Eintrag ist gespeichert, aber nur in Lichtstand.", timeout: 20); user.settle(); user.photograph("einrichtung-hinweis-danach", in: self)
        let food = Bediener("ernaehrung", options: ["-eigene", "-zugriffgefragt"])
        food.expectBelow("128"); food.settle(); food.photograph("einrichtung-ziele-danach", in: self)
        let home = Bediener("heute", options: ["-eigene", "-zugriffgefragt", "-nacht"]), focus = home.app.buttons["schwerpunkt"].firstMatch
        XCTAssertTrue(focus.waitForExistence(timeout: 30), "Der Schwerpunkt fehlt in der Übersicht"); home.settle()
        XCTAssertTrue(focus.label.contains("Schwerpunkt Schlaf"), "Falscher Schwerpunkt: \(focus.label)")
        XCTAssertLessThan(focus.frame.minY, home.app.staticTexts["Stress und Energie"].firstMatch.frame.minY, "Der Schwerpunkt steht nicht vorn")
        home.photograph("einrichtung-schwerpunkt-danach", in: self)
        // Die Zeile der Ringe entstand leer. Behält sie diese Höhe, wird ein Ring mit „geschätzt“ darunter kleiner, bis die App neu startet.
        let later = overviewRings(home)
        XCTAssertEqual(later.count, 3, "Nach dem Neustart fehlen Ringe: \(later)")
        for (name, ring) in later {
            let first = try XCTUnwrap(rings[name], "Der Ring „\(name)“ fehlt nach der Einrichtung")
            XCTAssertEqual(first.height, ring.height, accuracy: 1, "„\(name)“ ist direkt nach der Einrichtung anders groß als nach einem Neustart")
        }
    }

    /// Tippt auf „Lichtstand öffnen“ und sieht die Ringe an drei Stellen des Flugs stehen. Zurück kommt, wo sie ankommen.
    private func seeFlight(_ user: Bediener) -> [String: CGRect] {
        let names = ["Belastung", "Erholung", "Schlaf"]
        // Die Seite ist fürs Bild nach unten gerollt, von dort fliegen sie los.
        let start = names.map { name in user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch.frame }
        user.tap("Lichtstand öffnen")
        var places: [[CGRect]] = []
        for stop in 1...3 {
            let copies = names.map { user.app.descendants(matching: .any).matching(identifier: "flug-\(stop)-\($0)").firstMatch }
            XCTAssertTrue(copies[0].waitForExistence(timeout: 30), "Der Flug kommt nicht zu Stelle \(stop)")
            XCTAssertFalse(user.app.alerts.firstMatch.exists, "Mitten im Flug erscheint ein Hinweis")
            places.append(copies.map { $0.frame }); user.photograph("einrichtung-flug-\(stop)", in: self)
            Bediener.release(.flug)
        }
        XCTAssertGreaterThan(places[0][0].midY, start[0].midY + 20, "„Belastung“ schwingt nicht nach unten: \(start[0]), \(places[0][0])")
        XCTAssertLessThan(places[1][0].midY, places[0][0].midY - 20, "„Belastung“ fliegt nicht nach oben: \(places[0][0]), \(places[1][0])")
        // Sie starten nacheinander.
        XCTAssertGreaterThan(places[0][0].midY - start[0].midY, places[0][2].midY - start[2].midY + 5, "Die Ringe fliegen im Gleichschritt")
        return Dictionary(uniqueKeysWithValues: zip(names, places[2]))
    }

    /// Wo die drei Ringe in der Übersicht stehen. Daneben liegen die der Nachbartage.
    private func overviewRings(_ user: Bediener) -> [String: CGRect] {
        var found: [String: CGRect] = [:]
        for name in ["Belastung", "Erholung", "Schlaf"] {
            found[name] = user.app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.map { $0.frame }.first { user.app.frame.contains($0) }
        }
        return found
    }

    /// Früh loslassen bricht ab, „Ohne Halten berechnen“ führt ohne Finger zum selben Ergebnis, und mit „Bewegung reduzieren“ geht alles ruhig.
    func testBerechnen() {
        let user = Bediener(options: ["-ohne-dialog", "-umbruch"]); answerBody(user, wrongWeight: true)
        // Ohne Werte aus Apple Health zählt die Stufe.
        user.expect("Deine Angaben sind da"); user.expect("Etwas unterwegs"); XCTAssertFalse(user.element("Bewegung aus Apple Health").exists)
        let orb = user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.49)), button = user.app.buttons["Ohne Halten berechnen"].firstMatch
        user.settle(); orb.press(forDuration: 0.9); user.settle()
        user.expect("Schritt 10 von 12"); user.expect("80 kg"); XCTAssertTrue(button.isEnabled && user.isReachable(button), "Nach dem Loslassen geht es nicht von vorn los")
        user.photograph("berechnen-losgelassen", in: self)
        user.tap(button); film("berechnen-ohne-halten", 24)
        user.expect("Schritt 11 von 12", timeout: 30); user.expect("Berechnet aus deinen Angaben."); user.settle(); user.photograph("berechnen-ziele", in: self)
        XCTAssertTrue(user.isReachable(user.app.buttons["Weiter"].firstMatch), "„Weiter“ fehlt nach dem Berechnen")
        // Zurück rechnet noch einmal, auch mit dem Finger.
        user.tap("Zurück"); user.expect("Schritt 10 von 12"); user.settle(); orb.press(forDuration: 4)
        user.expect("Schritt 11 von 12", timeout: 30)

        let calm = Bediener(options: ["-ohne-dialog", "-bewegung", "-bewegung-reduziert", "-rechenweg-haelt", "-umbruch"]); answerBody(calm)
        calm.settle(); calm.photograph("berechnen-ruhig", in: self)
        calm.tap("Ohne Halten berechnen")
        seeSteps(calm, prefix: "berechnen-ruhig-", basal: "1.780 kcal", movement: "+ 620 kcal", source: "Bewegung aus Apple Health", goal: "2.400")
        calm.settle(); calm.photograph("berechnen-ruhig-ziele", in: self)
        calm.tap("Weiter"); calm.expect("Schritt 12 von 12"); calm.settle(); calm.photograph("berechnen-ruhig-fertig", in: self)
        calm.tap("Lichtstand öffnen"); calm.expect("Guten Tag", timeout: 20)
    }

    /// Bis zur Seite „Berechnen“ mit Geburtstag, Geschlecht, Körper und Aktivität.
    private func answerBody(_ user: Bediener, wrongWeight: Bool = false, reminders: () -> Void = {}) {
        user.tap("Los geht"); user.expect("Schritt 2 von 12"); user.tap("Überspringen"); user.expect("Schritt 3 von 12"); user.tap("Weiter")
        user.expect("Schritt 4 von 12"); user.tap("Männlich"); user.tap("Weiter"); user.expect("Schritt 5 von 12")
        let height = user.app.textFields["Größe in cm"], weight = user.app.textFields["Gewicht in kg"], end = CGVector(dx: 0.98, dy: 0.5)
        user.type("180", into: height)
        // Auf dem kleinen iPhone lag das zweite Feld über der Tastatur unter dem Knopf, und ein Tipp darauf ging zur nächsten Seite.
        if wrongWeight { user.settle(); XCTAssertLessThanOrEqual(weight.frame.maxY, user.app.buttons["Weiter"].firstMatch.frame.minY, "„Gewicht“ liegt beim Tippen unter „Weiter“") }
        else { user.tap(user.app.buttons["Fertig"].firstMatch); user.settle(); XCTAssertTrue(user.reach(weight), "„Gewicht“ ist nicht zu erreichen") }
        user.type(wrongWeight ? "705" : "80", into: weight); user.tap(user.app.buttons["Fertig"].firstMatch); user.settle()
        if wrongWeight {
            // Aus „70,5“ ohne Komma. Davon darf nicht still die 70 gelten.
            user.expect("Bitte einen Wert von 20 bis 350 eintragen."); user.photograph("berechnen-gewicht-falsch", in: self)
            user.tap("Weiter"); user.settle(); user.expect("Schritt 5 von 12")
            user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "80", into: weight, at: weight.coordinate(withNormalizedOffset: end))
            user.tap(user.app.buttons["Fertig"].firstMatch); user.settle(); XCTAssertEqual(weight.value as? String, "80")
        }
        user.tap("Weiter"); user.expect("Schritt 6 von 12"); user.tap("Etwas unterwegs"); user.tap("Weiter")
        user.expect("Schritt 7 von 12"); user.tap("Überspringen"); user.expect("Schritt 8 von 12"); reminders()
        user.tap("Überspringen"); user.expect("Schritt 9 von 12")
        user.tap("Weiter"); user.expect("Schritt 10 von 12", timeout: 40)
    }

    /// Was dazwischenkommt, in der größten Schrift ohne Bedienungshilfen: Mitteilungen abgelehnt, Apple Health liest länger als die Einrichtung wartet, Home und „Zurück“ mitten im Berechnen.
    func testEinrichtungMitHindernissen() {
        let user = Bediener(options: ["-ohne-dialog", "-bewegung", "-lesen-haelt", "-werte-halten", "-rechenweg-haelt", "-mitteilungen-abgelehnt", "-umbruch",
                                      "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        answerBody(user) {
            user.toggle("Morgenbericht"); user.expect("iOS zeigt keine Mitteilungen von Lichtstand"); user.settle(); user.photograph("hindernisse-mitteilungen", in: self)
            XCTAssertEqual(user.element("Morgenbericht", in: .switch).value as? String, "0", "Der Schalter ist an, obwohl iOS nichts zeigt")
            let settings = user.app.buttons["iPhone-Einstellungen öffnen"].firstMatch
            XCTAssertTrue(user.isReachable(settings), "„iPhone-Einstellungen öffnen“ ist nicht zu sehen")
            XCTAssertLessThanOrEqual(settings.frame.maxY, user.app.buttons["Weiter"].firstMatch.frame.minY, "„iPhone-Einstellungen öffnen“ liegt unter „Weiter“")
        }
        // Auf dem kleinen iPhone stehen die Angaben in dieser Schrift untereinander.
        let start = user.app.frame.height < 740 ? "Ziele berechnen" : "Ohne Halten berechnen"
        user.expect("Deine Angaben sind da"); seeApart(["Deine Angaben sind da", "30 Jahre", "Männlich", "180 cm", "80 kg", "Etwas unterwegs"], "hindernisse-angaben", user)
        // Beim ersten Wert zum Home-Bildschirm, dann zurück: Es geht auf die Seite davor und von dort wieder von vorn.
        user.tap(start); XCUIDevice.shared.press(.home); user.app.activate(); user.expect("Schritt 10 von 12", timeout: 20)
        user.tap("Zurück"); user.expect("Schritt 9 von 12"); user.tap("Weiter"); user.expect("Schritt 10 von 12", timeout: 40)
        user.expect("Etwas unterwegs"); user.settle(); user.tap(start)
        // Jetzt ist Apple Health fertig. Bis zu den Zielen zählt weiter, womit das Rechnen begonnen hat.
        Bediener.release(.lesen); user.settle(); Bediener.release(.werte)
        user.expect("Dein Ziel wird berechnet", timeout: 20); user.expect("Grundbedarf, 1.780 kcal"); Bediener.release(.rechenweg); user.expect("Bewegung, + 8")
        XCTAssertTrue(user.element("Bewegung, + 8").label.contains("Etwas unterwegs"), "Der Rechenweg wechselt mittendrin: \(user.element("Bewegung, + 8").label)")
        user.settle(); user.photograph("hindernisse-rechenweg", in: self); Bediener.release(.rechenweg)
        user.expect("Kalorienziel, 2.6"); Bediener.release(.rechenweg); user.expect("Dein Ziel ist fertig"); user.settle(); user.photograph("hindernisse-ergebnis", in: self)
        Bediener.release(.rechenweg); user.expect("Schritt 11 von 12", timeout: 20)
        // Auf der Karte „Ziele“ zählt dann der gemessene Verbrauch, sichtbar und mit seiner Herkunft.
        user.expect("Berechnet aus deinen Angaben und Apple Health.", timeout: 20); user.expect("2.400"); user.settle(); user.photograph("hindernisse-ziele", in: self)
        // Ist die Karte schmaler, steht der Name viel kleiner da als „Protein“ und „Fett“ oder endet mit „…“.
        let size = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: UITraitCollection(preferredContentSizeCategory: .extraExtraExtraLarge)).pointSize
        let needed = ("Kohlenhydrate" as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold)]).width * 0.8 + 28
        let carbs = user.app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Kohlenhydrate' AND label CONTAINS '292'")).firstMatch
        XCTAssertTrue(carbs.exists, "Die Karte „Kohlenhydrate“ fehlt"); XCTAssertGreaterThanOrEqual(carbs.frame.width, needed, "„Kohlenhydrate“ ist abgeschnitten")
        user.tap("Zurück"); user.expect("Deine Daten sind da")
        seeApart(["Deine Daten sind da", "30 Jahre", "Männlich", "180 cm", "80 kg", "Bewegung aus Apple Health"], "hindernisse-daten", user)
    }

    /// Apple Health lässt sich in der Einrichtung nicht lesen, danach schon: „Weiter“ hat die Schätzung nicht festgeschrieben, es gilt der gemessene Verbrauch.
    func testEinrichtungNachLesefehler() {
        let user = Bediener(options: ["-ohne-dialog", "-zugriffgefragt", "-bewegung", "-ladefehler-einmal"]); answerBody(user)
        user.expect("Deine Angaben sind da"); user.settle(); user.tap("Ohne Halten berechnen")
        user.expect("Schritt 11 von 12", timeout: 30); user.expect("Berechnet aus deinen Angaben."); user.expect("2.6"); user.settle(); user.tap("Weiter")
        user.expect("Schritt 12 von 12"); user.settle(); user.tap("Lichtstand öffnen"); Bediener.release(.laden); user.expect("Wie heißt du?", timeout: 30)
        let food = Bediener("ernaehrung", options: ["-eigene", "-zugriffgefragt", "-bewegung"])
        food.expectBelow("2.400"); food.settle(); food.photograph("einrichtung-lesefehler-danach", in: self)
    }

    /// Bild der Seite „Berechnen“. Zwischen Überschrift und Karten bleiben überall mindestens 4 Punkt. Der Rahmen einer Karte ist schon die ganze Kapsel.
    private func seeApart(_ texts: [String], _ picture: String, _ user: Bediener) {
        user.settle(); user.photograph(picture, in: self)
        let places = texts.map { ($0, user.app.staticTexts.matching(NSPredicate(format: "label == %@", $0)).firstMatch.frame.insetBy(dx: -2, dy: -2)) }
        for (index, one) in places.enumerated() {
            for other in places.dropFirst(index + 1) { XCTAssertFalse(one.1.intersects(other.1), "„\(one.0)“ und „\(other.0)“ liegen zu dicht: \(one.1), \(other.1)") }
        }
    }

    /// Der Rechenweg an seinen vier Haltepunkten, danach die Ziele mit derselben Zahl.
    private func seeSteps(_ user: Bediener, prefix: String, pages: Int = 1, basal: String, movement: String, source: String, goal: String) {
        user.expect("Dein Ziel wird berechnet", timeout: 20)
        user.expect("Grundbedarf, \(basal), 30 Jahre, männlich, 180 cm, 80 kg"); user.settle()
        let first = user.element("Grundbedarf, \(basal)").frame
        XCTAssertTrue(first.minY >= 0 && first.maxY <= user.app.frame.maxY, "„Grundbedarf“ ist nicht ganz zu sehen: \(first)")
        user.photograph(prefix + "rechenweg-anfang", in: self); Bediener.release(.rechenweg)
        user.expect("Bewegung, \(movement), \(source)")
        user.settle(); user.photograph(prefix + "rechenweg", pages: pages, in: self); Bediener.release(.rechenweg)
        user.expect("Kalorienziel, \(goal) kcal"); user.settle(); user.photograph(prefix + "rechenweg-voll", pages: pages, in: self); Bediener.release(.rechenweg)
        user.expect("Dein Ziel ist fertig"); user.settle(); user.photograph(prefix + "ergebnis", pages: pages, in: self); Bediener.release(.rechenweg)
        user.expect("Schritt 11 von 12", timeout: 20); user.expect(goal); user.settle()
    }

    /// Bilder kurz nacheinander von etwas, das von selbst abläuft. Nur zum Ansehen, geprüft wird danach.
    private func film(_ name: String, _ count: Int) {
        for index in 1...count {
            let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            picture.name = String(format: "%@-%02d", name, index); picture.lifetime = .keepAlways
            add(picture)
        }
    }

    /// Was ein Ring auf der letzten Seite der Einrichtung vorliest.
    private func ring(_ name: String, _ user: Bediener) -> String {
        user.app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.compactMap { $0.value as? String }.first { !$0.isEmpty } ?? "fehlt"
    }

    /// Bild einer Seite der Einrichtung, dazu die Größe ihrer Knöpfe.
    private func see(_ name: String, _ user: Bediener, pages: Int = 1, prefix: String = "einrichtung-") {
        // Weiter unten läge der Finger in größter Schrift auf den Knöpfen, und die Seite rollte nicht.
        user.settle(); user.photograph(prefix + name, pages: pages, from: 0.6, in: self)
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "\(prefix)\(name): Zu kleine Knöpfe: \(small.joined(separator: ", "))")
    }

    /// „Überspringen“ auf jeder Frage, bis zur Seite von Apple Health.
    private func skipQuestions(_ user: Bediener) {
        user.tap("Los geht")
        for next in 3...9 { user.tap("Überspringen"); user.expect("Schritt \(next) von 12") }
    }

    /// Alles überspringen erfindet nichts: kein Name, kein Geburtstag, kein Schwerpunkt, und die Seiten der App bleiben ohne Fehler leer.
    func testErsterStartOhneDaten() {
        let user = Bediener(options: ["-ohne-dialog"])
        skipQuestions(user); user.tap("Weiter")
        // Zu berechnen gibt es nichts, die Seite fällt weg.
        user.expect("Schritt 11 von 12", timeout: 20); user.expect("Nur ein Richtwert, weil Angaben fehlen."); user.expect("Noch keine Bewegung aus Apple Health")
        user.settle(); user.photograph("einrichtung-leer-ziele", in: self)
        user.tap("Überspringen")
        user.expect("Alles bereit", timeout: 20); user.expect("Noch fehlen Messwerte", timeout: 30)
        for score in ["Belastung", "Erholung", "Schlaf"] { XCTAssertFalse(ring(score, user).contains("Prozent"), "\(score) hat ohne Daten einen Wert: \(ring(score, user))") }
        user.settle(); user.photograph("einrichtung-leer-fertig", pages: 2, in: self)
        user.tap("Lichtstand öffnen"); user.expect("Wie heißt du?", timeout: 20)
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("leer-\(tab)", pages: 4, in: self)
        }
        let settings = Bediener("einstellungen", options: ["-eigene"])
        settings.tap("Profil, "); settings.expect("Eintragen"); settings.settle(); settings.photograph("einrichtung-leer-profil", in: self)
        XCTAssertFalse(settings.element("Geburtsdatum entfernen").exists, "Der Startwert des Rads gilt als Geburtstag")
        let home = Bediener("heute", options: ["-eigene", "-zugriffgefragt", "-nacht"])
        home.expect("Stress und Energie", timeout: 30)
        XCTAssertFalse(home.app.buttons["schwerpunkt"].exists, "Ohne Wahl steht ein Schwerpunkt da")
    }

    /// In größter Schrift ist jede Seite ganz zu lesen und „Weiter“ immer zu erreichen.
    func testEinrichtungGroessteSchrift() {
        continueAfterFailure = true
        let user = Bediener(options: ["-ohne-dialog", "-bewegung", "-rechenweg-haelt", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.expect("klar gelesen", timeout: 20); see("01-start", user, pages: 2, prefix: "einrichtung-gross-"); user.tap("Los geht")
        let height = user.app.textFields["Größe in cm"], weight = user.app.textFields["Gewicht in kg"]
        for (step, name) in [(2, "02-name"), (3, "03-geburtstag"), (4, "04-geschlecht"), (5, "05-koerper"), (6, "06-aktivitaet"), (7, "07-schwerpunkt"), (8, "08-erinnerungen")] {
            user.expect("Schritt \(step) von 12")
            see(name, user, pages: 3, prefix: "einrichtung-gross-")
            // Eine Zeile ist rund 64 Punkt hoch. Höher heißt, das Wort ist mitten drin getrennt.
            if step == 5 { XCTAssertLessThan(user.app.staticTexts["Gewicht"].firstMatch.frame.height, 90, "„Gewicht“ ist mitten im Wort getrennt") }
            XCTAssertTrue(user.isReachable(user.app.buttons["Weiter"].firstMatch), "\(name): „Weiter“ ist nicht zu sehen")
            switch step {
            case 3: user.tap("Weiter")
            case 4: user.tap("Männlich"); user.tap("Weiter")
            case 5:
                for (field, text) in [(height, "180"), (weight, "80")] { XCTAssertTrue(user.reach(field)); user.type(text, into: field); user.tap(user.app.buttons["Fertig"].firstMatch); user.settle() }
                user.tap("Weiter")
            default: user.tap("Überspringen")
            }
        }
        user.expect("Schritt 9 von 12"); see("09-health", user, pages: 2, prefix: "einrichtung-gross-"); user.tap("Weiter")
        user.expect("Schritt 10 von 12", timeout: 20); see("10-berechnen", user, pages: 4, prefix: "einrichtung-gross-")
        XCTAssertFalse(user.element("Ohne Halten").exists, "In größter Schrift muss niemand halten")
        XCTAssertLessThanOrEqual(user.element("Bewegung aus Apple Health").frame.maxY, user.app.buttons["Ziele berechnen"].firstMatch.frame.minY, "Die letzte Angabe liegt unter dem Knopf")
        user.tap("Ziele berechnen")
        seeSteps(user, prefix: "einrichtung-gross-10-", pages: 4, basal: "1.780 kcal", movement: "+ 620 kcal", source: "Bewegung aus Apple Health", goal: "2.400")
        see("11-ziele", user, pages: 6, prefix: "einrichtung-gross-")
        XCTAssertLessThan(user.app.staticTexts["Zielgewicht"].firstMatch.frame.height, 90, "„Zielgewicht“ ist mitten im Wort getrennt")
        user.tap("Weiter")
        user.expect("Alles bereit", timeout: 20); see("12-fertig", user, pages: 8, prefix: "einrichtung-gross-")
        user.tap("Lichtstand öffnen"); user.expect("Wie heißt du?", timeout: 20)
    }

    /// Geht durch den echten Rechte-Dialog von iOS und lädt danach aus Apple Health.
    func testAppleHealthVerbinden() {
        let user = Bediener()
        skipQuestions(user); user.tap("Weiter")
        // Der Dialog gehört iOS und folgt der Sprache des Geräts, nicht der App.
        user.tapFirst(["Turn On All", "Alle aktivieren", "Alles aktivieren"], timeout: Bediener.healthDialog, picture: ("health-dialog", self))
        user.tapFirst(["Allow", "Erlauben"])
        user.expect("Schritt 11 von 12", timeout: 60); user.tap("Überspringen")
        user.expect("Alles bereit", timeout: 20); user.expect("Noch fehlen Messwerte", timeout: 60)
        user.settle(); user.photograph("health-danach", in: self)
        user.tap("Lichtstand öffnen")
        for tab in ["Übersicht", "Journal", "Fitness", "Biologie"] {
            user.open(tab: tab)
            Thread.sleep(forTimeInterval: 1)
            XCTAssertFalse(user.element("nicht geklappt").exists || user.element("fehlgeschlagen").exists, "\(tab) meldet einen Ladefehler")
            user.photograph("health-\(tab)", in: self)
        }
    }

    /// Ohne Apple Health auf dem Gerät geht es trotzdem in die App.
    func testEinrichtungOhneAppleHealth() {
        let user = Bediener(options: ["-ohnehealth", "-mitteilungen-erlaubt"])
        user.tap("Los geht"); for next in 3...8 { user.tap("Überspringen"); user.expect("Schritt \(next) von 12") }
        user.toggle("Morgenbericht", turnsOn: true); user.tap("Weiter"); user.expect("Schritt 9 von 12")
        user.expect("gibt es kein Apple Health", timeout: 20); user.settle(); user.photograph("einrichtung-ohne-health", in: self)
        user.tap("Weiter"); user.expect("Schritt 11 von 12"); user.expect("Braucht Apple Health"); user.settle(); user.photograph("einrichtung-ohne-health-ziele", in: self)
        user.tap("Überspringen"); user.expect("Schritt 12 von 12"); user.expect("Belastung zählt ab deinem ersten Training"); user.settle()
        // Ohne Apple Health gibt es nie eine ausgewertete Nacht.
        XCTAssertFalse(user.element("erste Nacht").exists, "Der Hinweis auf die erste Nacht steht auch ohne Apple Health da")
        user.photograph("einrichtung-ohne-health-fertig", in: self)
        user.tap("Lichtstand öffnen"); user.expect("Wie heißt du?", timeout: 20); user.settle()
        XCTAssertFalse(user.element("Schritt 12 von 12").exists, "Die Einrichtung liegt noch über der Übersicht"); user.photograph("einrichtung-ohne-health-danach", in: self)
    }

    /// Der Schwerpunkt lässt sich in den Einstellungen wechseln, die Karte steht danach einmal und vorn.
    func testSchwerpunktAendern() {
        let user = Bediener("heute"), food = user.app.staticTexts["Ernährung"], stress = user.app.staticTexts["Stress und Energie"].firstMatch
        user.expect("Stress und Energie", timeout: 30); user.settle()
        XCTAssertGreaterThan(food.firstMatch.frame.minY, stress.frame.minY, "Ohne Schwerpunkt steht Ernährung schon vorn")
        for (name, picture) in [("Essen", "essen"), ("Training", "training")] {
            user.tap("Einstellungen"); user.tap("Übersicht, "); XCTAssertTrue(user.app.navigationBars["Übersicht"].waitForExistence(timeout: 10), "Die Seite Übersicht öffnet sich nicht")
            let menu = user.app.buttons["Schwerpunkt"].firstMatch
            XCTAssertTrue(user.scroll(to: menu), "Der Schwerpunkt fehlt in den Einstellungen"); user.settle()
            if name == "Essen" { user.photograph("schwerpunkt-einstellung", in: self) }
            user.tap(menu); user.tap(user.app.buttons[name].firstMatch); user.settle()
            user.tap(user.app.navigationBars["Übersicht"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
            user.tap(user.app.navigationBars["Einstellungen"].buttons["Schließen"]); user.settle()
            user.photograph("schwerpunkt-\(picture)", in: self)
            if name == "Essen" {
                XCTAssertLessThan(food.firstMatch.frame.minY, stress.frame.minY, "„Essen“ steht nicht vorn")
                XCTAssertEqual(user.app.staticTexts.matching(identifier: "Ernährung").count, 1, "Die Karte Ernährung steht doppelt da")
            }
        }
        let focus = user.app.buttons["schwerpunkt"].firstMatch
        XCTAssertTrue(focus.waitForExistence(timeout: 10) && focus.label.contains("Schwerpunkt Training"), "Die Karte für das Training fehlt")
        user.tap(focus) { user.app.navigationBars["Belastung"].waitForExistence(timeout: 10) }
    }

    /// Der Mitteilungsdienst von iOS antwortet nie. Start und Bedienung warten nicht darauf.
    func testStartOhneMitteilungsdienst() {
        let user = Bediener("heute", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.expect("Erholung", timeout: 20)
        user.open(tab: "Eintragen")
        user.tap("250 ml")
        user.expect("250 ml Wasser eingetragen")
    }

    /// Dasselbe beim Training: Pause beginnen, überspringen und beenden.
    func testTrainingspauseOhneMitteilungsdienst() {
        let user = Bediener("training", options: ["-mitteilungen-haengen", "-meldung-steht"])
        user.tap("Ganzkörper A starten")
        user.tap("Satz 1 erledigt")
        user.tap("Pause überspringen")
        XCTAssertTrue(user.element("Pause überspringen").waitForNonExistence(timeout: 8), "Die Pause läuft weiter")
        user.tap("Beenden")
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
        for (name, title, close) in [("Wasser", "Wasser", "Schließen"), ("Koffein", "Koffein", "Schließen"), ("Mahlzeit", "Essen eintragen", "Fertig"), ("Training", "Training eintragen", "Abbrechen")] {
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
        let user = Bediener(options: ["-meldung-steht", "-start-fertig"])
        user.tap("Lichtstand öffnen")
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
        let user = Bediener(options: ["-meldung-steht", "-start-fertig"])
        user.tap("Lichtstand öffnen")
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
        let user = Bediener(options: ["-meldung-steht", "-start-fertig"])
        user.tap("Lichtstand öffnen")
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
        var user = Bediener(options: ["-start-fertig"])
        user.tap("Lichtstand öffnen")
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
        let user = Bediener("training", options: ["-eigene", "-frisch"]), new = user.app.buttons["Neue Routine anlegen"]
        XCTAssertTrue(user.scroll(to: new), "Der Platz für eine neue Routine fehlt")
        XCTAssertFalse(user.element("Ganzkörper").exists, "Eine Routine, die niemand angelegt hat")
        user.settle(); user.photograph("routinen-leer", in: self)
        user.tap(new)
        user.type("Mein Rumpf", into: user.app.textFields["Name der Routine"])
        user.tap("Fertig"); user.tap("Übungen hinzufügen")
        let field = user.app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        user.tap(field); field.typeText("trap bar")
        user.tap("Kreuzheben mit der Trap Bar"); user.tap("1 hinzufügen"); user.tap("Sichern")
        user.expect("Mein Rumpf starten"); user.settle()
        XCTAssertFalse(new.exists, "Der leere Platz bleibt neben der eigenen Routine stehen")
        user.photograph("routinen-eigene", in: self)
    }

    /// Ein Plan Woche für Woche: Er öffnet in der laufenden, eine andere ist einen Tipp entfernt. Im Editor dasselbe, mit einer neuen Einheit.
    func testPlanWocheFuerWoche() {
        let user = Bediener("plan")
        user.expect("Woche 3 von 8")
        func week(_ number: Int) -> XCUIElement { user.app.buttons["Woche \(number)"].firstMatch }
        XCTAssertTrue(user.scroll(to: week(3))); XCTAssertTrue(week(3).isSelected, "Der Plan öffnet nicht in der laufenden Woche")
        user.settle(); user.photograph("plan-woche-3", pages: 2, in: self)
        user.app.swipeDown(velocity: .fast)
        XCTAssertTrue(user.scroll(to: week(4))); user.tap(week(4)); user.settle()
        XCTAssertTrue(week(4).isSelected && !week(3).isSelected, "Die Woche wechselt nicht")
        user.photograph("plan-woche-4", in: self)
        user.tap("Optionen für den Plan"); user.expect("Pausieren"); user.tap("Bearbeiten")
        user.tap("Optionen für Woche 3"); user.tap("Woche duplizieren")
        user.expect("Optionen für Woche 4"); user.settle(); user.photograph("plan-editor", in: self)
        user.tap("Einheit am Sonntag hinzufügen"); user.expect("Neue Einheit"); user.tap(user.app.buttons["Samstag"].firstMatch)
        user.type("Probeeinheit", into: user.app.textFields["Titel"]); user.settle(); user.photograph("plan-einheit", in: self)
        user.tap("Fertig"); user.expect("Probeeinheit"); user.tap("Sichern")
        user.expect("Woche 3 von 9")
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
            ("Profil", "Profil", "Zielwerte", "profil"), ("Übersicht", "Übersicht", "Wetterdaten von Open-Meteo.com", "uebersicht"), ("Mitteilungen", "Mitteilungen", "Morgenbericht", "mitteilungen"),
            ("Wecker", "Wecker", "Klingelt spätestens", "wecker"), ("Zyklus", "Zyklus", "Zykluskalender", "zyklus"), ("Apple Health", "Apple Health", "", "health"),
            ("Kalender", "Kalender", "Geplante Trainings eintragen", "kalender"), ("Assistent", "Assistent", "Ohne Sprachmodell", "assistent"), ("Änderungen", "Änderungen", "", "aenderungen"),
            ("Daten sichern", "Daten sichern", "Enthält alles, was du in Lichtstand eingetragen hast", "sichern"), ("Wie wird gerechnet", "Wie wird gerechnet?", "Erholung", "rechnung"), ("Datenquellen und Lizenzen", "Datenquellen", "", "quellen")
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
        for (row, title, name) in [("Dein Profil", "Profil", "profil"), ("Übersicht", "Übersicht", "uebersicht"), ("Mitteilungen", "Mitteilungen", "mitteilungen"), ("Daten sichern", "Daten sichern", "sichern")] {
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

    /// Die Zielwerte öffnen die vorhandenen Blätter und zeigen danach den neuen Stand. Das Profil sichert beim Verlassen und nimmt sie nicht zurück.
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

        user.tap("Kalorien und Protein"); user.toggle("Automatisch aus dem Verbrauch"); user.settle()
        user.tap(user.app.navigationBars["Ziele"].buttons["Sichern"]) { user.app.navigationBars["Ziele"].waitForNonExistence(timeout: 10) }
        // Nur diese Zeile: „Maximalpuls automatisch“ steht weiter unten auf derselben Seite.
        user.settle(); let food = user.element("Kalorien und Protein", in: .button)
        XCTAssertFalse(food.label.contains("Automatisch"), "Das feste Kalorienziel steht nicht im Profil: \(food.label)"); user.photograph("zielwerte-kalorien", in: self)
        for row in ["Wasser", "Gewicht"] {
            user.tap(row); let bar = user.app.navigationBars["Ziele"]
            XCTAssertTrue(bar.waitForExistence(timeout: 10), "„\(row)“ öffnet die Ziele nicht")
            user.tap(bar.buttons["Abbrechen"]) { bar.waitForNonExistence(timeout: 10) }
        }
    }

    /// Aktivität und „Jeden Tag anpassen“ stehen im Blatt „Ziele“ und bleiben nach dem Sichern. Ohne Bewegung aus Apple Health lässt sich der Schalter nicht einschalten.
    func testJedenTagAnpassen() {
        let user = Bediener("ernaehrung"), bar = user.app.navigationBars["Ziele"], daily = user.element("Jeden Tag anpassen", in: .switch), level = user.element("Oft in Bewegung", in: .button)
        user.tap("Ziele anpassen"); user.expect("An aktiven Tagen mehr"); user.settle(); user.photograph("ziele-anpassen-aus", in: self)
        XCTAssertEqual(daily.value as? String, "0", "Der Schalter ist von sich aus an")
        user.toggle("Jeden Tag anpassen", turnsOn: true)
        user.tap(level) { level.isSelected }; user.settle(); user.photograph("ziele-anpassen-an", in: self)
        user.tap(bar.buttons["Sichern"]) { bar.waitForNonExistence(timeout: 10) }
        user.settle(); user.photograph("ziele-anpassen-ernaehrung", pages: 2, in: self)
        user.tap("Ziele anpassen"); XCTAssertTrue(daily.waitForExistence(timeout: 10)); XCTAssertEqual(daily.value as? String, "1", "Der Schalter ist nach dem Sichern wieder aus")
        XCTAssertTrue(user.reach(level) && level.isSelected, "Die Aktivität ist nach dem Sichern weg")

        for (options, reason) in [(["-eigene", "-frisch"], "Braucht Apple Health"), (["-eigene", "-frisch", "-zugriffgefragt"], "Noch keine Bewegung aus Apple Health")] {
            let own = Bediener("ziele", options: options), locked = own.element("Jeden Tag anpassen", in: .switch)
            own.expect(reason); own.settle()
            XCTAssertFalse(locked.isEnabled, "Ohne Bewegung lässt sich der Schalter bedienen"); XCTAssertEqual(locked.value as? String, "0")
            own.photograph("ziele-anpassen-gesperrt-\(options.count)", in: self)
        }
        let large = Bediener("ziele", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        large.settle(); large.photograph("ziele-anpassen-gross", pages: 5, in: self)
    }

    /// „Mein Ziel“ eintragen, ändern und löschen. Es steht im Profil und auf der Karte in den Einstellungen, auch nach dem Verlassen der Seite.
    func testMeinZiel() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch"])
        user.tap("Profil"); user.expect("Worauf arbeitest du hin?"); user.settle(); user.photograph("ziel-leer", in: self)
        user.tap("Worauf arbeitest du hin?"); let sheet = user.sheetTitle("Mein Ziel")
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "Das Blatt geht nicht auf")
        XCTAssertFalse(user.app.buttons["Sichern"].firstMatch.isEnabled, "Leer lässt sich nichts sichern"); XCTAssertFalse(user.app.buttons["Ziel löschen"].exists)
        user.expect("Sobald du hier einen Satz sicherst")
        user.type("Einen Halbmarathon laufen", into: goalField(user)); user.expect("Der Assistent kennt diesen Satz"); user.expect("25 von 120 Zeichen")
        user.settle(); user.photograph("ziel-eingabe", in: self)
        user.app.typeText("\n"); XCTAssertTrue(user.app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "Die Eingabetaste schließt die Tastatur nicht")
        user.expect("25 von 120 Zeichen"); save(sheet, user)
        user.expect("Einen Halbmarathon laufen"); user.settle(); user.photograph("ziel-profil", in: self)
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        user.expect("Einen Halbmarathon laufen"); user.settle(); user.photograph("ziel-einstellungen", in: self)

        // Ein geschützter Wert: Der Satz bleibt hier, und die App sagt es am Feld und auf der Karte.
        user.tap("Profil"); user.tap("Mein Ziel, ")
        user.type(", Ferritin über 100", into: goalField(user), at: endOfGoal(user)); user.expect("Der Assistent kennt diesen Satz nicht"); user.settle(); user.photograph("ziel-geschuetzt", in: self)
        save(sheet, user); user.expect("Bleibt auf deinem iPhone"); user.settle(); user.photograph("ziel-geschuetzt-profil", in: self)

        // Verworfen wird mit dem X, gelöscht erst nach der Rückfrage.
        user.tap("Mein Ziel, "); user.type(" und mehr", into: goalField(user), at: endOfGoal(user)); user.tap("Abbrechen")
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen"); user.settle()
        XCTAssertFalse(user.element("und mehr").exists, "Verworfenes wurde gesichert")
        user.tap("Mein Ziel, "); user.tap("Ziel löschen"); user.expect("Das lässt sich nicht rückgängig machen"); user.settle(); user.photograph("ziel-loeschen", in: self)
        user.tap(user.app.buttons["Löschen"].firstMatch); XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen")
        user.expect("Worauf arbeitest du hin?"); XCTAssertFalse(user.element("Halbmarathon").exists, "Das Ziel steht noch da")
    }

    /// Die Zustimmung zu Claude stammt aus der Zeit vor dem Ziel: Die App fragt beim Sichern. Ohne Ja bleibt der Satz da und wartet, danach fragt sie nicht mehr.
    func testZielAlteZustimmung() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch", "-server-nachgestellt", "text", "-zustimmung-ohne-ziel"]), sheet = user.sheetTitle("Mein Ziel")
        user.tap("Profil"); user.tap("Worauf arbeitest du hin?"); user.type("Zehn Kilometer am Stück", into: goalField(user)); user.expect("Claude kennt diesen Satz erst")
        user.tap(user.app.buttons["Sichern"].firstMatch); user.expect("Darf Claude dein Ziel kennen?"); user.settle(); user.photograph("ziel-zustimmung", in: self)
        user.tap("Nur auf dem iPhone"); XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen")
        user.expect("Claude kennt dein Ziel noch nicht"); user.settle(); user.photograph("ziel-wartet", in: self)
        user.tap("Mein Ziel, "); user.tap(user.app.buttons["Sichern"].firstMatch); user.tap("Zustimmen"); XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen")
        user.settle(); XCTAssertFalse(user.element("Claude kennt dein Ziel noch nicht").exists, "Nach dem Ja wartet es noch")
        user.tap("Mein Ziel, "); user.expect("Der Assistent kennt diesen Satz"); save(sheet, user)
    }

    /// Der längste Satz in größter Schrift, im Blatt, im Profil und in den Einstellungen.
    func testMeinZielGross() {
        let user = Bediener("einstellungen", options: ["-eigene", "-frisch", "-zugriffgefragt", "-umbruch", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        user.tap("Profil"); user.tap("Worauf arbeitest du hin?")
        // 125 Zeichen, bei 120 ist Schluss.
        user.type(String(repeating: "Jeden Tag etwas mehr laufen. ", count: 4) + "Und dann!", into: goalField(user)); user.settle(); user.photograph("ziel-gross-eingabe", in: self)
        // Beim Tippen steht „Sichern“ über der Tastatur, und die Eingabetaste schließt sie, statt einen Absatz zu schreiben.
        let button = user.app.buttons["Sichern"].firstMatch, keyboard = user.app.keyboards.firstMatch
        XCTAssertTrue(keyboard.exists, "Die Tastatur ist schon zu"); XCTAssertLessThanOrEqual(button.frame.maxY, keyboard.frame.minY, "„Sichern“ liegt unter der Tastatur")
        XCTAssertTrue(user.isReachable(button), "„Sichern“ ist verdeckt")
        user.app.typeText("\n"); XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5), "Die Eingabetaste schließt die Tastatur nicht")
        user.settle(); user.photograph("ziel-gross-fertig", pages: 3, in: self)
        user.expectBelow("120 von 120 Zeichen")
        let small = user.smallTargets(); XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe im Blatt: \(small.joined(separator: ", "))")
        user.tap("Sichern"); XCTAssertTrue(user.sheetTitle("Mein Ziel").waitForNonExistence(timeout: 10), "Das Blatt ist noch offen")
        user.expect("Jeden Tag etwas mehr"); user.settle(); user.photograph("ziel-gross-profil", pages: 3, in: self)
        user.tap(user.app.navigationBars["Profil"].buttons.firstMatch) { user.app.navigationBars["Einstellungen"].waitForExistence(timeout: 10) }
        user.settle(); user.photograph("ziel-gross-einstellungen", pages: 2, in: self)
    }

    /// Überschrift, Karte und Feld heißen gleich, gemeint ist das Feld.
    func goalField(_ user: Bediener) -> XCUIElement {
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Mein Ziel' AND elementType IN {49, 52}")).firstMatch
        XCTAssertTrue(field.isThere(within: 8), "Das Feld für das Ziel fehlt")
        return field
    }
    /// Das Feld steht unter Bild, Ziel und Zielwerten, je nach iPhone also unter dem Rand.
    func typeName(_ name: String, _ user: Bediener) {
        let field = user.app.textFields["Name"].firstMatch
        XCTAssertTrue(user.reach(field), "Das Feld für den Namen ist nicht zu erreichen"); user.type(name, into: field)
    }
    /// Hinter dem letzten Buchstaben, damit Getipptes dort landet.
    private func endOfGoal(_ user: Bediener) -> XCUICoordinate { goalField(user).coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.95)) }
    private func save(_ sheet: XCUIElement, _ user: Bediener) {
        user.tap(user.app.buttons["Sichern"].firstMatch); XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "Das Blatt ist noch offen")
    }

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

    /// Jeder Ring ist sicher, geschätzt oder leer. „geschätzt“ steht am Ring und auf seiner Seite, und wer einen leeren sieht, liest warum.
    func testRingzustaende() {
        let cases: [(name: String, load: String, recovery: String, sleep: String, text: String?)] = [
            ("wenige", "Prozent", "geschätzt", "Prozent", nil),
            ("dauer", "Prozent", "geschätzt", "geschätzt", nil),
            ("training", "geschätzt", "keine Daten", "keine Daten", "Schlaf und Erholung brauchen Apple Health."),
            ("leer", "keine Daten", "keine Daten", "keine Daten", "Noch keine Messwerte"),
            ("nacht", "keine Daten", "keine Daten", "keine Daten", "Für heute gibt es noch keine Werte"),
            ("frueher", "keine Daten", "keine Daten", "keine Daten", "Heute noch keine Belastung"),
        ]
        for item in cases {
            let user = Bediener("heute", options: ["-ringfall", item.name]); user.expect("Erholung", timeout: 20); user.settle()
            for (ring, state) in [("Belastung", item.load), ("Erholung", item.recovery), ("Schlaf", item.sleep)] {
                let shown = user.app.buttons.matching(NSPredicate(format: "label == %@", ring)).allElementsBoundByIndex.first { user.app.frame.contains($0.frame) }?.value as? String ?? "fehlt"
                XCTAssertTrue(shown.contains(state) && shown.contains("geschätzt") == (state == "geschätzt"), "\(item.name): \(ring) sagt „\(shown)“ statt „\(state)“")
            }
            if let text = item.text { user.expect(text) }
            user.photograph("ringe-" + item.name, in: self)
        }
        // Ohne Apple Health bleibt auch ein früherer Tag ohne Training nicht stumm.
        let past = Bediener("heute", options: ["-ringfall", "frueher"])
        openRing("Belastung", past); past.settle(); past.tap("Vorheriger Tag"); past.settle(); past.photograph("ringe-seite-frueher", in: self)
        closeSheet("Belastung", past); past.expect("Keine Belastung an diesem Tag"); past.settle(); past.photograph("ringe-frueherer-tag", in: self)
        for (page, item, text) in [("erholung", "wenige", "Geschätzt aus wenigen Nächten."), ("schlaf", "dauer", "nur die Schlafdauer bekannt"), ("belastung", "training", "Geschätzt nur aus deinem Training.")] {
            let user = Bediener(page, options: ["-ringfall", item]); user.expect(text, timeout: 20); user.settle()
            user.photograph("ringe-seite-" + page, pages: 3, in: self)
        }
    }

    /// Fehlt nur die Anstrengung, bittet der Assistent darum, statt nach Pulswerten zu fragen.
    func testAssistentBittetUmAnstrengung() {
        let user = Bediener("assistent", options: ["-ringfall", "ohneanstrengung"])
        user.tap("Wie hart darf ich heute trainieren?"); user.expect("wie anstrengend"); user.settle()
        XCTAssertFalse(user.element("sobald Pulswerte").exists, "Der Assistent verlangt Pulswerte")
        user.photograph("ringe-assistent-anstrengung", in: self)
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

    /// Das Polster links in der Karte: Sie beginnt 24 Punkt vom Rand, ihr Inhalt weitere 16 daneben.
    private func cardEdge(beside field: XCUIElement, _ user: Bediener) -> XCUICoordinate {
        _ = field.waitForExistence(timeout: 8); user.settle()
        return user.app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 31, dy: field.frame.midY))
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
