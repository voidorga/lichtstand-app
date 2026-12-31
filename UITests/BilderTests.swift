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
    func testWetter() {
        showScreens(["heute", "training"], pages: 2, prefix: "wetter-", options: ["-wetter"])
        // Die Sonne geht am Ort gleich unter: Der Himmel ist abendlich, die Begrüßung bleibt „Guten Tag“.
        showScreens(["heute"], pages: 1, prefix: "wetter-abend-", options: ["-wetterfall", "abend"])
    }
    func testBlaetter() { showScreens(["start", "assistent", "essen", "nachtragen"], pages: 2) }

    /// Der Start mit eigenen Daten, an beiden Stellen angehalten: erst das Logo, dann die App mit Platzhaltern, dann die Seiten. Mit Beispieldaten bleibt das Logo bis zum Ende.
    func testLaden() {
        let user = Bediener("heute", options: ["-eigene", "-laden-haelt"]), logo = user.app.otherElements["Lichtstand lädt"], grey = user.app.otherElements["Wird geladen"].firstMatch
        XCTAssertTrue(logo.waitForExistence(timeout: 30), "Der Ladebildschirm fehlt"); user.photograph("laden-logo", in: self)
        Bediener.release(.laden)
        XCTAssertTrue(grey.waitForExistence(timeout: 30), "Die Platzhalter fehlen, während Apple Health liest")
        XCTAssertTrue(logo.waitForNonExistence(timeout: 10), "Der Ladebildschirm bleibt über der App stehen")
        user.photograph("laden-heute", in: self)
        // Der Titel oben, nicht der gleichnamige Knopf unten.
        func title(_ format: String) -> CGRect { user.app.staticTexts.matching(NSPredicate(format: format)).allElementsBoundByIndex.map(\.frame).min { $0.minY < $1.minY } ?? .zero }
        func top(_ name: String) -> CGFloat { title("label == '\(name)'").midY }
        // Übersicht und Biologie haben beim Laden statt des Titels einen Balken, mit dem der Platzhalter beginnt.
        var tops = ["Übersicht": grey.frame.minY]
        for (tab, name) in [("Journal", "tagebuch"), ("Fitness", "training"), ("Biologie", "koerper")] {
            user.tap(user.app.tabBars.buttons[tab]); XCTAssertTrue(user.app.tabBars.buttons[tab].isSelected, "\(tab) öffnet sich beim Laden nicht")
            XCTAssertTrue(grey.waitForExistence(timeout: 10), "\(tab) zeigt keinen Platzhalter"); user.photograph("laden-\(name)", in: self)
            tops[tab] = tab == "Biologie" ? grey.frame.minY : top(tab); XCTAssertGreaterThan(tops[tab] ?? 0, 0, "\(tab): Der Titel fehlt beim Laden")
        }
        user.openEntry("Wasser", title: "Eintragen"); XCTAssertTrue(grey.waitForExistence(timeout: 10), "Das Blatt für Wasser zeigt keinen Platzhalter")
        XCTAssertFalse(user.element("0 ml").exists, "Vor den ersten Werten steht dort eine falsche Summe"); user.photograph("laden-eintrag", in: self)
        Bediener.release(.laden)
        XCTAssertTrue(grey.waitForNonExistence(timeout: 30), "Die Platzhalter bleiben stehen")
        user.settle(); user.photograph("laden-eintrag-fertig", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.settle(); user.photograph("laden-koerper-fertig", in: self)
        XCTAssertEqual(title("label == 'Biologie'").minY, tops["Biologie"] ?? 0, accuracy: 2, "Biologie: Der Inhalt springt, wenn die Werte da sind")
        for (tab, name) in [("Journal", "tagebuch"), ("Fitness", "training")] {
            user.tap(user.app.tabBars.buttons[tab]); user.settle(); user.photograph("laden-\(name)-fertig", in: self)
            XCTAssertEqual(top(tab), tops[tab] ?? 0, accuracy: 2, "\(tab): Der Inhalt springt, wenn die Werte da sind")
        }

        user.tap(user.app.tabBars.buttons["Übersicht"]); user.settle(); user.photograph("laden-heute-fertig", in: self)
        XCTAssertEqual(title("label BEGINSWITH 'Guten' OR label BEGINSWITH 'Gute ' OR label BEGINSWITH 'Hallo'").minY, tops["Übersicht"] ?? 0, accuracy: 2, "Übersicht: Der Inhalt springt, wenn die Werte da sind")

        let sample = Bediener("heute", options: ["-laden-haelt", "-zugriffgefragt"])
        XCTAssertTrue(sample.app.otherElements["Lichtstand lädt"].waitForExistence(timeout: 30)); XCTAssertFalse(grey.exists, "Beispieldaten zeigen keine Platzhalter")
        Bediener.release(.laden); sample.settle(); sample.photograph("laden-vergleich-heute", in: self)

        let pages = Bediener("platzhalter")
        XCTAssertTrue(grey.waitForExistence(timeout: 30)); pages.photograph("laden-unterseiten", in: self)
        for options in [["-eigene", "-startzeiten"], ["-startzeiten"]] {
            let timed = Bediener("heute", options: options), times = timed.element("Beim Start:")
            XCTAssertTrue(times.waitForExistence(timeout: 30)); XCTContext.runActivity(named: "ZEITEN \(options.count == 2 ? "eigene Daten" : "Beispieldaten"): \(times.label)") { _ in }
        }
    }

    /// „Übernehmen“, während Apple Health noch liest: Die Änderung wartet, geht nicht verloren, und der Lauf von dort ist danach abgehakt.
    func testPlanBeimLaden() {
        let user = Bediener("heute", options: ["-frisch", "-eigene", "-zugriffgefragt", "-laden-haelt", "-plan-wartet"]), grey = user.app.otherElements["Wird geladen"].firstMatch
        Bediener.release(.laden)
        XCTAssertTrue(grey.waitForExistence(timeout: 30), "Die Platzhalter fehlen, während Apple Health liest")
        user.tap(user.app.buttons["Frag Lichtstand etwas"])
        let accept = user.app.buttons["Übernehmen"]
        XCTAssertTrue(accept.waitForExistence(timeout: 10), "Der Vorschlag fehlt im Gespräch"); user.tap(accept)
        user.expect("liest gerade noch deine Trainings"); user.photograph("laden-uebernehmen", in: self)
        Bediener.release(.laden)
        XCTAssertTrue(user.element("liest gerade noch deine Trainings").waitForNonExistence(timeout: 30), "Der Vorschlag wartet weiter, obwohl alles gelesen ist")
        user.expect("Rückgängig"); user.settle(); user.photograph("laden-uebernommen", in: self)
        user.tap(user.app.buttons["Schließen"].firstMatch); user.open(tab: "Fitness"); user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Pläne"])
        user.expect("Pausiert, 1 von 2 Einheiten erledigt"); user.settle(); user.photograph("laden-plan-haken", in: self)
        // Räumt Plan und Vorschlag für die anderen Tests weg.
        Bediener("heute", options: ["-frisch", "-eigene"]).settle()
    }

    /// Das erste Lesen scheitert, ein zweites läuft: „Pausieren“ auf der Planseite wartet auch dann, und der Lauf von dort ist danach abgehakt.
    func testPlanNachLadefehler() {
        let user = Bediener("heute", options: ["-frisch", "-eigene", "-zugriffgefragt", "-plan-wartet", "-ladefehler-einmal"])
        user.expect("Laden hat nicht geklappt", timeout: 30); user.tap("Erneut versuchen")
        user.open(tab: "Fitness"); user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Pläne"])
        user.tap("Laufplan"); user.tap("Optionen für den Plan"); user.tap("Pausieren")
        user.expect("liest gerade noch deine Trainings"); user.photograph("ladefehler-pausieren", in: self)
        user.tap("Optionen für den Plan"); user.expect("Pausieren"); user.settle()
        XCTAssertFalse(user.element("Pausieren", in: .button).isEnabled, "„Pausieren“ geht ein zweites Mal")
        // Ein Tipp neben das Menü schließt es.
        user.tap(user.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))); user.settle()
        Bediener.release(.laden)
        XCTAssertTrue(user.element("liest gerade noch deine Trainings").waitForNonExistence(timeout: 30), "Das Pausieren wartet weiter, obwohl alles gelesen ist")
        user.expect("Fortsetzen"); user.settle(); user.photograph("ladefehler-pausiert", in: self)
        user.tap(user.app.navigationBars.buttons.firstMatch); user.expect("Pausiert, 1 von 2 Einheiten erledigt")
        Bediener("heute", options: ["-frisch", "-eigene"]).settle()
    }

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

        // Danach führt nur noch „Schlafbedarf“ zum Ziel.
        user = Bediener("schlaf", options: own + ["-nacht"]); user.expect("Schlafbedarf letzte Nacht", timeout: 20); user.settle()
        user.tap("Schlafbedarf letzte Nacht"); user.expect("Schlafkonto aus 7 Tagen"); user.settle(); user.photograph("schlafbedarf-eigene", in: self)
        user.tap("Schlafziel ändern"); user.expect("Empfohlen für Erwachsene"); user.expect("8 Std. 15 Min."); user.settle(); user.photograph("schlafziel-aus-bedarf", in: self)
        user.tap(user.app.buttons["Mehr"].firstMatch); user.expect("8 Std. 30 Min."); user.tap("Übernehmen"); user.settle()
        user.expect("8 Std. 30 Min.")

        // Mit Beispieldaten gibt es einen Vorschlag, und der Bedarf nennt die Empfehlung.
        user = Bediener("schlafziel"); user.expect("Vorschlag aus 90 Tagen", timeout: 20); user.settle(); user.photograph("schlafziel-vorschlag", in: self)
        user = Bediener("schlaf"); user.expect("Schlafphasen", timeout: 20); user.settle()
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
                    guard var load = user.load() else { XCTFail("\(screen) \(place): Die App antwortet nicht"); continue }
                    // Mit und ohne Motiv schwankt es manchmal um 30 %. Deshalb zählt der kleinste von bis zu drei Werten, was dauernd rechnet, fällt auch dann auf.
                    for _ in 0..<2 where load >= 0.1 {
                        XCTContext.runActivity(named: "RECHENZEIT \(screen) \(place) \(hides ? "ohne" : "mit") Motiv noch einmal nach \(Int(load * 100)) %") { _ in }
                        load = min(load, user.load() ?? load)
                    }
                    XCTContext.runActivity(named: "RECHENZEIT \(screen) \(place) \(hides ? "ohne" : "mit") Motiv: \(Int(load * 100)) %") { _ in }
                    XCTAssertLessThan(load, 0.5, "\(screen) \(place): Die App rechnet dauernd")
                    if hides { plain[place] = load } else if let before = plain[place] { XCTAssertLessThan(load - before, 0.15, "\(screen) \(place): Das Motiv kostet dauernd Rechenzeit") }
                }
            }
        }
    }

    /// Beim Rollen wird nur verschoben. Vorher ruckelten diese Seiten: Kippte die Hand, malte SwiftUI bis zu 300 Glaskanten in der Sekunde neu, und manche Blöcke des Motivs bei jedem Schritt.
    /// Zählen statt Zeit messen, denn wie schnell der Mac zeichnet, sagt nichts über ein iPhone.
    /// Beide Regler unter Appearance stehen dabei ganz oben: Mehr Stärke darf nichts zusätzlich malen.
    func testRollen() {
        for (screen, sign) in [("schlaf", "Schlafphasen"), ("erholung", "Heute, "), ("belastung", "Heute, "), ("stress", "Heute, ")] {
            let user = Bediener(screen, options: ["-wackeln"] + Self.strongest); user.expect(sign, timeout: 20); user.settle()
            guard let before = user.drawings() else { XCTFail("\(screen): Die App antwortet nicht"); continue }
            for _ in 0..<3 { user.app.swipeUp() }
            for _ in 0..<3 { user.app.swipeDown() }
            for _ in 0..<2 { user.app.swipeUp() }
            guard let after = user.drawings() else { XCTFail("\(screen): Die App antwortet nach dem Rollen nicht"); continue }
            let tilts = after.tilts - before.tilts, rims = after.rims - before.rims
            XCTContext.runActivity(named: "ROLLEN \(screen): \(tilts) Neigungen, \(rims) Kanten, \(after.blocks) Blöcke, derselbe höchstens \(after.most)-mal, \(after.charts - before.charts) Diagramme, \(after.pictures - before.pictures) Bilder") { _ in }
            XCTAssertGreaterThan(tilts, 30, "\(screen): Die Seite rollte kaum, so prüft der Test nichts")
            XCTAssertLessThan(rims, 10, "\(screen): Die Glaskanten zeichnen sich beim Rollen neu")
            // Bis das Bild steht, rechnet ein Diagramm noch ein paarmal mit.
            XCTAssertLessThan(after.charts - before.charts, 60, "\(screen): Ein Diagramm rechnet beim Rollen mit, statt als Bild dazustehen")
            XCTAssertLessThan(after.pictures - before.pictures, 10, "\(screen): Die Bilder der Diagramme entstehen beim Rollen immer wieder neu")
            // Auf langen Seiten darf der Speicher einen Block vergessen, bis die Seite zurückrollt.
            XCTAssertGreaterThanOrEqual(after.blocks, 4, "\(screen): Das Motiv wird nicht mitgezählt")
            XCTAssertLessThanOrEqual(after.most, 3, "\(screen): Das Motiv entsteht beim Rollen immer wieder neu")
        }
        // Gegenprobe: Ohne Bilder rechnen die Diagramme bei jedem Schritt mit, sonst merkte der Test es nicht.
        let user = Bediener("belastung", options: ["-diagramm-lebendig"]); user.expect("Heute, ", timeout: 20); user.settle()
        guard let before = user.drawings() else { XCTFail("Gegenprobe: Die App antwortet nicht"); return }
        for _ in 0..<3 { user.app.swipeUp() }
        for _ in 0..<3 { user.app.swipeDown() }
        for _ in 0..<2 { user.app.swipeUp() }
        guard let after = user.drawings() else { XCTFail("Gegenprobe: Die App antwortet nach dem Rollen nicht"); return }
        XCTContext.runActivity(named: "ROLLEN Gegenprobe: \(after.charts - before.charts) Diagramme") { _ in }
        XCTAssertGreaterThan(after.charts - before.charts, 500, "Gegenprobe: Lebendige Diagramme fallen nicht auf")
    }

    /// Das Bild, das beim Rollen statt eines Diagramms dasteht, sieht genauso aus: jede Seite oben, am Ende und am Tag davor, einmal lebendig und einmal als Bild.
    func testDiagrammbild() {
        for (screen, sign) in [("schlaf", "Schlafphasen"), ("erholung", "Heute, "), ("belastung", "Heute, "), ("stress", "Heute, ")] {
            var shots: [[CGImage]] = []
            for (options, name) in [([], "lebendig"), (["-diagramm-bild"], "bild")] as [([String], String)] {
                let user = Bediener(screen, options: options); user.expect(sign, timeout: 20); user.settle()
                for _ in 0..<10 where (user.drawings()?.pictures ?? 0) == 0 { user.settle() }
                XCTAssertGreaterThan(user.drawings()?.pictures ?? 0, 0, "\(screen): Kein Diagramm hat ein Bild"); user.settle()
                var pictures = [user.app.screenshot().image.cgImage].compactMap { $0 }
                user.photograph("diagramm-\(screen)-\(name)-oben", in: self)
                let before = user.drawings()?.charts ?? 0
                for _ in 0..<6 { user.app.swipeUp() }
                if name == "bild" { XCTAssertLessThan((user.drawings()?.charts ?? .max) - before, 5, "\(screen): Hier steht kein Bild, der Vergleich prüfte nichts") }
                user.settle(); pictures += [user.app.screenshot().image.cgImage].compactMap { $0 }
                user.photograph("diagramm-\(screen)-\(name)-unten", in: self)
                // Nach dem Rollen auf den Tag davor: Danach darf nirgends das Bild von heute stehen bleiben.
                for _ in 0..<7 { user.app.swipeDown() }
                user.tap(user.app.buttons["Vorheriger Tag"].firstMatch); user.expect("Gestern, "); user.settle(); user.settle()
                pictures += [user.app.screenshot().image.cgImage].compactMap { $0 }
                user.photograph("diagramm-\(screen)-\(name)-gestern", in: self)
                shots.append(pictures)
            }
            for (place, pair) in zip(["oben", "unten", "gestern"], zip(shots[0], shots[1])) {
                guard let share = difference(pair.0, pair.1) else { XCTFail("\(screen) \(place): Die Bilder lassen sich nicht vergleichen"); continue }
                XCTContext.runActivity(named: "DIAGRAMMBILD \(screen) \(place): \(String(format: "%.4f", share * 100)) % anders") { _ in }
                XCTAssertLessThan(share, 0.0005, "\(screen) \(place): Das Bild sieht anders aus als das Diagramm")
            }
        }
    }

    /// Jede Kulisse sieht hinter der Übersicht anders aus, auch in größter Schrift. Verglichen wird der Streifen neben und über den Ringen.
    func testKulissen() {
        var shots: [(name: String, image: CGImage)] = []
        for name in ["weather", "dunes", "sky", "none"] {
            let user = Bediener("heute", options: ["-wetter", "-kulisse", name]); user.expect("Heute", timeout: 20); user.settle()
            guard let image = user.app.screenshot().image.cgImage else { XCTFail("\(name): Kein Bild"); continue }
            shots.append((name, image)); user.photograph("kulisse-\(name)", in: self)
        }
        for (index, one) in shots.enumerated() {
            for other in shots.dropFirst(index + 1) {
                guard let share = difference(one.image, other.image, rows: 0.1...0.45, by: 6) else { XCTFail("Die Bilder lassen sich nicht vergleichen"); continue }
                XCTContext.runActivity(named: "KULISSE \(one.name) und \(other.name): \(Int(share * 100)) % anders") { _ in }
                XCTAssertGreaterThan(share, 0.2, "\(one.name) und \(other.name) sehen gleich aus")
            }
        }
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for name in ["dunes", "sky", "none"] { showScreens(["heute"], pages: 2, prefix: "riesig-kulisse-\(name)-", options: largest + ["-wetter", "-kulisse", name]) }
    }

    /// Ohne Glas: Seiten, Tagesblatt, Gespräch und das Menü hinter dem Plus mit festen Flächen.
    func testOhneGlas() {
        showScreens(["heute", "tagebuch", "training", "koerper", "schlaf", "belastung", "assistent", "blutalter", "dokumente"], pages: 2, prefix: "ohneglas-", options: ["-wetter", "-ohneglas"])
        showScreens(["heute", "assistent"], pages: 2, prefix: "riesig-ohneglas-", options: ["-ohneglas", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let user = Bediener("heute", options: ["-ohneglas"]); user.expect("Heute", timeout: 20); user.settle()
        // Ohne das Glas von iOS teilen sich beide einen Platz in der Kopfleiste, die `smallTargets` auslässt.
        for name in ["Zur Seite Fitness", "Einstellungen"] {
            let size = user.app.buttons[name].firstMatch.frame.size
            XCTAssertGreaterThanOrEqual(min(size.width, size.height), 43.5, "„\(name)“ ist oben zu klein: \(size)")
        }
        user.tap(user.app.tabBars.buttons["Eintragen"]); user.settle(); user.photograph("ohneglas-plus", in: self)
    }

    private static let strongest = ["-glasstufe", "5", "-neigungsstufe", "5"]

    /// Beide Enden der Regler vor jeder Kulisse, gekippt und mit einem Blatt und dem Menü über der Seite. An diesen Bildern lässt sich der Kontrast nachmessen.
    func testGlasStaerke() {
        var shots: [CGImage] = []
        for (step, name) in [("-5", "schwach"), ("0", "vorgabe"), ("5", "stark")] {
            let options = ["-wetter", "-glasstufe", step, "-neigungsstufe", step, "-neigung", "0.087"]
            for scenery in ["weather", "dunes", "sky", "none"] {
                let user = Bediener("heute", options: options + ["-kulisse", scenery]); user.expect("Heute", timeout: 20); user.settle()
                if scenery == "none", let image = user.app.screenshot().image.cgImage { shots.append(image) }
                user.photograph("glas-\(name)-\(scenery)", pages: 2, in: self)
                guard scenery == "weather" else { continue }
                user.tap(user.app.tabBars.buttons["Eintragen"]); user.settle(); user.photograph("glas-\(name)-plus", in: self)
            }
            showScreens(["schlaf", "tagebuch", "koerper", "schlafziel"], pages: 1, prefix: "glas-\(name)-", options: options)
        }
        guard shots.count == 3 else { return XCTFail("Es fehlen Bilder zum Vergleichen: \(shots.count) von 3") }
        for (index, name) in [(0, "schwach"), (2, "stark")] {
            guard let share = difference(shots[1], shots[index], by: 6) else { XCTFail("Die Bilder lassen sich nicht vergleichen"); continue }
            XCTContext.runActivity(named: "GLASSTÄRKE \(name) und Vorgabe: \(String(format: "%.3f", share * 100)) % anders") { _ in }
            XCTAssertGreaterThan(share, 0.0005, "\(name) sieht aus wie die Vorgabe")
        }
    }

    /// Jeder Regler ändert nur das Seine. Ruht das Licht, sieht nur „Stärke des Glases“ anders aus, gekippt auch „Stärke der Neigung“. Vertauscht oder vergessen fiele das hier auf.
    func testReglerJeFuerSich() {
        let glass = ["-glasstufe", "5"], light = ["-neigungsstufe", "5"]
        func picture(_ options: [String], _ name: String) -> CGImage? {
            let user = Bediener("heute", options: ["-wetter", "-kulisse", "none"] + options); user.expect("Heute", timeout: 20); user.settle()
            user.photograph("einzeln-\(name)", in: self)
            return user.app.screenshot().image.cgImage
        }
        func share(_ first: CGImage?, _ second: CGImage?, _ name: String) -> Double? {
            guard let first, let second, let share = difference(first, second, by: 6) else { XCTFail("\(name): Die Bilder lassen sich nicht vergleichen"); return nil }
            XCTContext.runActivity(named: "REGLER \(name): \(String(format: "%.3f", share * 100)) % anders") { _ in }
            return share
        }
        let calm = picture([], "ruhig-vorgabe"), calmGlass = picture(glass, "ruhig-glas"), calmLight = picture(light, "ruhig-neigung")
        if let changed = share(calm, calmGlass, "ruhig, Glas auf 5"), let same = share(calm, calmLight, "ruhig, Neigung auf 5") {
            XCTAssertGreaterThan(changed, 0.002, "„Stärke des Glases“ ändert nichts")
            XCTAssertLessThan(same, changed / 4, "„Stärke der Neigung“ ändert das Glas, obwohl das Licht ruht")
        }
        let tilt = ["-neigung", "0.087"]
        let tilted = picture(tilt, "gekippt-vorgabe"), tiltedGlass = picture(tilt + glass, "gekippt-glas"), tiltedLight = picture(tilt + light, "gekippt-neigung")
        for (first, second, name) in [(tilted, tiltedGlass, "gekippt, Glas auf 5"), (tilted, tiltedLight, "gekippt, Neigung auf 5"), (tiltedGlass, tiltedLight, "gekippt, Glas gegen Neigung")] {
            if let changed = share(first, second, name) { XCTAssertGreaterThan(changed, 0.0005, "\(name): kein Unterschied") }
        }
    }

    /// Zwischen zwei Stufen losgelassen steht der Knopf genauso da wie auf der Stufe selbst, auch in der Mitte.
    func testReglerRastetEin() {
        let user = Bediener("einstellungen"); user.tap("Appearance"); user.expect("Wetter anzeigen", timeout: 20); user.settle()
        for (name, short) in [("Stärke des Glases", "glas"), ("Stärke der Neigung", "neigung")] {
            let slider = user.app.sliders[name].firstMatch; _ = user.reach(slider)
            func picture(_ place: String) -> CGImage? {
                user.settle(); user.photograph("rastet-\(short)-\(place)", in: self)
                return slider.screenshot().image.cgImage
            }
            func share(_ first: CGImage?, _ second: CGImage?) -> Double? { first.flatMap { first in second.flatMap { difference(first, $0, rows: 0...1) } } }
            let middle = picture("mitte")
            // Jeder Zug ändert die Stufe. Verliert der Simulator einen, fällt es am Wert auf, statt dass der Test nichts prüft.
            user.slide(name, from: 0, to: 2); XCTAssertEqual(slider.value as? String, "2 Stufen stärker", name); let second = picture("zwei")
            user.slide(name, from: 2, to: 0.4); XCTAssertEqual(slider.value as? String, "Vorgabe", name); let nearMiddle = picture("mitte-daneben")
            user.slide(name, from: 0, to: 1.6); XCTAssertEqual(slider.value as? String, "2 Stufen stärker", name); let nearSecond = picture("zwei-daneben")
            guard let off = share(middle, nearMiddle), let offSecond = share(second, nearSecond), let apart = share(middle, second) else { XCTFail("\(name): Die Bilder lassen sich nicht vergleichen"); continue }
            XCTContext.runActivity(named: "RASTET \(name): Mitte \(String(format: "%.3f", off * 100)) %, zwei \(String(format: "%.3f", offSecond * 100)) %, zwei Stufen \(String(format: "%.3f", apart * 100)) % anders") { _ in }
            XCTAssertGreaterThan(apart, 0.01, "\(name): Der Knopf ist auf den Bildern nicht zu sehen, so prüft der Test nichts")
            XCTAssertLessThan(max(off, offSecond), apart / 10, "\(name): Der Knopf bleibt zwischen zwei Stufen stehen")
        }
    }

    /// Ausgeschaltet kommt keine Neigung mehr an: Der Zähler läuft beim Rollen nur mit, solange das Licht ihr folgt.
    func testLichtFolgtDerNeigung() {
        let user = Bediener("einstellungen", options: ["-wackeln"] + Self.strongest); user.tap("Appearance"); user.expect("Wetter anzeigen", timeout: 20); user.settle()
        func tiltsWhileScrolling() -> Int? {
            guard let before = user.drawings() else { return nil }
            for _ in 0..<2 { user.app.swipeUp(); user.app.swipeDown() }
            return user.drawings().map { $0.tilts - before.tilts }
        }
        guard let moving = tiltsWhileScrolling() else { return XCTFail("Die App antwortet nicht") }
        XCTAssertGreaterThan(moving, 10, "Schon eingeschaltet kommt keine Neigung an, so prüft der Test nichts")
        user.expectBelow("Der Glanz auf dem Glas wandert"); user.toggle("Licht folgt der Neigung")
        let tilt = user.element("Licht folgt der Neigung", in: .switch)
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '0'"), object: tilt)], timeout: 10), .completed, "Der Schalter geht nicht aus")
        user.settle()
        guard let still = tiltsWhileScrolling() else { return XCTFail("Die App antwortet nach dem Ausschalten nicht") }
        XCTAssertEqual(still, 0, "Ausgeschaltet folgt das Licht weiter der Neigung")
        user.expectBelow("Der Glanz auf dem Glas wandert"); user.toggle("Licht folgt der Neigung", turnsOn: true); user.settle()
        XCTAssertGreaterThan(tiltsWhileScrolling() ?? 0, 10, "Wieder eingeschaltet kommt keine Neigung an")
    }

    /// Anteil der Bildpunkte, die sich um mehr als `step` Stufen unterscheiden. `rows`: welcher Teil der Höhe zählt. Ohne Angabe fehlt das obere Viertel: Dort legt iOS manchmal eine eigene Mitteilung über die Seite.
    private func difference(_ first: CGImage, _ second: CGImage, rows: ClosedRange<Double> = 0.25...1, by step: Int = 24) -> Double? {
        guard first.width == second.width, first.height == second.height else { return nil }
        let width = first.width, height = first.height, top = Int(Double(height) * rows.lowerBound), bottom = Int(Double(height) * rows.upperBound)
        func bytes(_ image: CGImage) -> [UInt8]? {
            var data = [UInt8](repeating: 0, count: width * height * 4)
            let isDrawn = data.withUnsafeMutableBytes { memory -> Bool in
                guard let context = CGContext(data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height)); return true
            }
            return isDrawn ? data : nil
        }
        guard let one = bytes(first), let two = bytes(second) else { return nil }
        var changed = 0
        for pixel in stride(from: top * width * 4, to: bottom * width * 4, by: 4) where (0..<3).contains(where: { abs(Int(one[pixel + $0]) - Int(two[pixel + $0])) > step }) { changed += 1 }
        return Double(changed) / Double(width * (bottom - top))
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

    /// Karten der Übersicht mit fehlenden, auffälligen und äußersten Werten, normal und in größter Schrift. Läuft auch auf dem kleinen iPhone.
    func testUebersichtskarten() {
        showScreens(["uebersichtKarten"], pages: 6)
        showScreens(["uebersichtKarten"], pages: 8, prefix: "xxxl-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        showScreens(["uebersichtKarten"], pages: 18, prefix: "riesig-", options: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let user = Bediener("uebersichtKarten"); user.settle()
        user.expect("Atemfrequenz, keine Daten"); user.expect("Herzfrequenzvariabilität, 60 ms, üblich")
        // Auffällig und harmlos abweichend unterscheiden sich im Wort, nicht nur in der Farbe.
        user.expect("Ruhepuls, 72 S/min, darüber, auffällig"); user.expect("Sauerstoffsättigung, 90 %, niedrig, auffällig")
        user.expect("Schlafdauer, 10 Std., höher"); XCTAssertFalse(user.element("Schlafdauer, 10 Std.", in: .button).label.contains("auffällig"), "Mehr Schlaf als sonst gilt als auffällig")
        // Eine Kachel ohne Wert ist so hoch wie ihre Nachbarin.
        for (left, right) in [("Ruhepuls, 72", "Herzfrequenzvariabilität, 60"), ("Atemfrequenz, keine", "Sauerstoffsättigung, 90"), ("Handgelenktemperatur, 35,5", "Schlafdauer, 10")] {
            let one = user.element(left, in: .button).frame, other = user.element(right, in: .button).frame
            XCTAssertEqual(one.height, other.height, accuracy: 1, "\(left) und \(right) sind verschieden hoch")
            XCTAssertEqual(one.minY, other.minY, accuracy: 1, "\(left) und \(right) stehen nicht nebeneinander")
        }
        user.expectBelow("Heutiger Stress 0, niedrig. Höchster Wert 100, tiefster Wert 0, Durchschnitt 12")
        user.expectBelow("Stress im Schnitt 45, mittel"); user.expectBelow("Heutiger Stress, keine Daten"); user.expectBelow("Energie, keine Daten")
    }

    /// Die Überschrift führt zu allen Vitalwerten, eine Kachel gleich zu ihrem Wert.
    func testVitalkachelnFuehrenWeiter() {
        let user = Bediener("heute")
        user.tap("Alle Vitalwerte öffnen")
        XCTAssertTrue(user.app.navigationBars["Vitalwerte"].waitForExistence(timeout: 8), "Die Seite Vitalwerte öffnet sich nicht")
        user.settle(); user.tap(user.app.navigationBars.buttons.firstMatch); user.settle()
        user.tap("Atemfrequenz, ")
        XCTAssertTrue(user.app.navigationBars["Atemfrequenz"].waitForExistence(timeout: 8), "Die Seite Atemfrequenz öffnet sich nicht")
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

    /// Jeder Tipp spielt genau eine Haptik, egal ob die App oder iOS den Knopf zeichnet. Schalter und Schieberegler spielt iOS, dort darf die App nichts ergänzen.
    func testHaptikJeTipp() {
        let user = Bediener("heute"), app = user.app, bars = app.navigationBars
        user.settle()
        user.feel("Journal in der Leiste") { user.tap(app.tabBars.buttons["Journal"]) }
        user.feel("Journal noch einmal, schon offen") { user.tap(app.tabBars.buttons["Journal"]) }
        user.feel("Biologie in der Leiste") { user.tap(app.tabBars.buttons["Biologie"]) }
        user.feel("Übersicht in der Leiste") { user.tap(app.tabBars.buttons["Übersicht"]) }
        user.feel("Plus") { user.tap(app.tabBars.buttons["Eintragen"]) }
        user.feel("Plus schließen") { user.tap(app.tabBars.buttons["Schließen"]) }
        user.settle()
        user.feel("Rollen", 0) { app.swipeUp(velocity: .fast) }
        user.feel("Zurückrollen", 0) { app.swipeDown(velocity: .fast) }
        user.feel("Einstellungen öffnen") { user.tap("Einstellungen") }
        user.feel("Zeile in den Einstellungen") { user.tap("Profil") }
        user.feel("Zurück") { user.tap(bars["Profil"].buttons.firstMatch) }
        user.feel("Schließen") { user.tap(bars["Einstellungen"].buttons["Schließen"]) }
        user.feel("Fitness in der Leiste") { user.tap(app.tabBars.buttons["Fitness"]) }
        user.feel("Menü öffnen") { user.tap(bars.buttons["Mehr"]) }
        user.feel("Eintrag im Menü") { user.tap(app.buttons["Pläne"]) }
        user.feel("Zurück aus den Plänen") { user.tap(bars.buttons.firstMatch) }

        let late = Bediener("nachtragen")
        late.settle()
        late.feel("Liste der Sportarten") { late.tap("Sportart", in: .any) }
        XCTAssertTrue(late.app.buttons["Radfahren"].firstMatch.waitForExistence(timeout: 10), "Die Liste der Sportarten geht nicht auf")
        late.tap(late.app.navigationBars.buttons.firstMatch); late.settle()
        // Ein Feld, das mitwächst, führt XCTest als Textansicht.
        let long = late.app.textViews.firstMatch, field = long.exists ? long : late.app.textFields.firstMatch
        let day = late.app.datePickers.firstMatch.buttons.firstMatch, stepper = late.app.steppers.firstMatch
        XCTAssertTrue(late.reach(stepper), "Der Stepper ist nicht zu sehen")
        late.feel("Stepper") { late.tap(stepper.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5))) }
        late.feel("Datum aufklappen") { late.tap(day) }
        late.settle(); late.photograph("haptik-kalender", in: self)
        let back = late.app.buttons.matching(NSPredicate(format: "label IN %@", ["Vorheriger Monat", "Letzter Monat", "Previous Month"])).firstMatch
        late.feel("Monat zurück") { late.tap(back) }
        late.settle()
        late.feel("Tag im Kalender") { late.tap(late.app.buttons.matching(NSPredicate(format: "label CONTAINS ' 15. '")).firstMatch) }
        late.feel("Neben den Kalender", 0) { late.tap(late.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06))) }
        late.settle()
        XCTAssertTrue(late.reach(field), "Das Textfeld ist nicht zu sehen")
        late.feel("Textfeld") { late.tap(field) }

        let plates = Bediener("scheiben"), weights = plates.app.segmentedControls.firstMatch.buttons
        plates.settle()
        // Die App merkt sich die Stange, deshalb das Segment nehmen, das gerade nicht gewählt ist.
        let other = weights.element(boundBy: weights.element(boundBy: 0).isSelected ? 1 : 0)
        plates.feel("Segment") { plates.tap(other) }
        plates.feel("Segment, schon gewählt") { plates.tap(other) }
        plates.tap(weights.element(boundBy: 0))

        let form = Bediener("coach", options: ["-server-nachgestellt", "text"]), choice = form.app.buttons["Antworten"].firstMatch
        form.settle()
        XCTAssertTrue(form.reach(choice), "Das Menü im Formular ist nicht zu sehen")
        form.feel("Menü im Formular") { form.tap(choice) }
        form.feel("Wahl im Menü") { form.tap(form.app.buttons["Gründlich"].firstMatch) }
        // Die Einstellung bliebe für den nächsten Test im selben Simulator liegen.
        form.settle(); form.tap(choice); form.tap(form.app.buttons["Standard"].firstMatch); form.settle()

        let meal = Bediener("schaetzung", options: ["-server-nachgestellt", "text"]), photo = meal.app.buttons["Foto auswählen"].firstMatch
        meal.settle()
        XCTAssertTrue(meal.reach(photo), "„Foto auswählen“ ist nicht zu sehen")
        meal.feel("Foto auswählen") { meal.tap(photo) }
        // Die Auswahl läuft als eigenes Programm und braucht beim ersten Mal länger.
        let covered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in MainActor.assumeIsolated { !meal.isReachable(photo) } }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [covered], timeout: 30), .completed, "Die Fotoauswahl geht nicht auf")
        meal.photograph("haptik-fotoauswahl", in: self)

        // Das Blatt von iOS bleibt offen, danach startet die App neu.
        let biology = Bediener("koerper"), share = biology.app.navigationBars.buttons["Teilen"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 30), "„Teilen“ fehlt")
        biology.settle()
        biology.feel("Teilen") { biology.tap(share) }

        let settings = Bediener("zyklusEinstellungen"), toggle = settings.app.switches.firstMatch
        settings.settle()
        settings.feel("Schalter von iOS", 0) { settings.tap(toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5))) }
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

        // Steht gerade das Bild da, weil die Seite eben noch rollte, nimmt es Streichen und Tippen genauso an.
        let still = Bediener("bausteine", options: ["-diagramm-bild"]); still.settle()
        for _ in 0..<10 where (still.drawings()?.pictures ?? 0) == 0 { still.settle() }
        XCTAssertGreaterThan(still.drawings()?.pictures ?? 0, 0, "Kein Diagramm hat ein Bild")
        let picture = still.app.descendants(matching: .any)["tippkarte"].firstMatch
        XCTAssertTrue(still.reach(picture), "Die Karte ist nicht zu sehen"); still.settle()
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.7)).press(forDuration: 0.05, thenDragTo: picture.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.7)), withVelocity: .slow, thenHoldForDuration: 0.1)
        still.expect("Züge 1, geöffnet 0")
        still.tap(picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))); still.expect("Züge 1, geöffnet 1")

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
    /// Blätter, Formulare und Einstellungen in einem Stil, in normaler und größter Schrift. Der Hauptknopf steht unten und beim Tippen oben, nie doppelt.
    func testBlattstil() {
        for (options, name) in [([], "blattstil"), (["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], "blattstil-gross")] as [([String], String)] {
            showScreens(["einstellungen", "verwalten", "coach", "aenderungen", "checkIns", "gedaechtnis", "zyklusEinstellungen"], pages: 2, prefix: "\(name)-", options: options)

            var user = Bediener("verwalten", options: options)
            user.expectBelow("Eigenen Eintrag anlegen"); user.tap("Eigenen Eintrag anlegen"); user.expect("Neuer Eintrag"); user.settle(); user.photograph("\(name)-eintrag-neu", pages: 2, in: self)
            user = Bediener("verwalten", options: options)
            user.expectBelow("Eigenen Eintrag anlegen"); user.tap("Eigenen Eintrag anlegen"); user.expect("Neuer Eintrag"); user.settle()
            let create = user.app.buttons.matching(NSPredicate(format: "label == 'Anlegen'"))
            XCTAssertEqual(create.count, 1); XCTAssertFalse(create.firstMatch.isEnabled, "Ohne Namen lässt sich etwas anlegen")
            XCTAssertGreaterThan(create.firstMatch.frame.midY, user.app.frame.midY, "Der Hauptknopf steht nicht unten")
            user.type("Sauna", into: user.app.textFields.firstMatch); user.settle(); user.photograph("\(name)-eintrag-tippen", in: self)
            XCTAssertEqual(create.count, 1, "Der Hauptknopf steht doppelt da")
            XCTAssertTrue(create.firstMatch.isEnabled && user.isReachable(create.firstMatch), "Beim Tippen ist „Anlegen“ nicht zu erreichen")
            user.tap(create.firstMatch); XCTAssertTrue(user.element("Neuer Eintrag").waitForNonExistence(timeout: 8), "Das Blatt ist noch offen")

            user = Bediener("einstellungen", options: options)
            user.tap("Profil"); user.expect("Über dich"); user.settle(); user.photograph("\(name)-profil", pages: 2, in: self)
            user = Bediener("einstellungen", options: options)
            user.tap("Profil"); user.tap("Erklärung zu Über dich"); user.expect("Die Größe hilft beim Kalorienziel"); user.settle(); user.photograph("\(name)-erklaerung", in: self)

            user = Bediener("heute", options: options)
            user.tap(Bediener.written(.dateTime.month(.wide))); user.expect("Tag wählen"); user.settle(); user.photograph("\(name)-kalender", in: self)

            user = Bediener("schlaf", options: options)
            user.tap("Schlafbedarf letzte Nacht"); user.expect("Schlafkonto aus 7 Tagen"); user.settle(); user.photograph("\(name)-schlafbedarf", in: self)
            user = Bediener("verlauf", options: options)
            user.tap("Erklärung"); user.expect("Die farbige Fläche zeigt"); user.settle(); user.photograph("\(name)-verlauf", in: self)
            user = Bediener("koerper", options: options)
            user.tap("Vertrauen"); user.expect("Uhr und iPhone zeigen, wie du lebst"); user.settle(); user.photograph("\(name)-vertrauen", pages: 2, in: self)
        }
    }
}
