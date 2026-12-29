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
        showScreens(["plaene", "plan", "vorlage", "routinen", "uebung", "eigeneUebung", "muskeln"], pages: 3)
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
        let rows = user.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Bankdrücken,")).allElementsBoundByIndex
        XCTAssertTrue(rows.contains { $0.isHittable }, "„Bankdrücken“ fehlt über „Bankdrücken an der Multipresse“")
    }

    func testWeitereBlaetter() { showScreens(["verwalten", "menge", "lebensmittel", "ziele", "mahlzeit", "gericht", "schaetzung", "barcode", "marker", "gemischt", "altersverlauf", "verlaufGewicht", "startEnde"], pages: 2) }

    /// Blätter, die sich nur über einen Knopf öffnen.
    func testBlaetterHinterKnoepfen() {
        var user = Bediener("heute")
        let month = Bediener.written(.dateTime.month(.wide))
        user.tap(month)
        user.settle(); user.photograph("kalender", in: self)
        user = Bediener("eintrag")
        for (title, close) in [("Gewicht", "Abbrechen"), ("Stimmung", "Schließen")] {
            user.tap(title); user.settle(); user.photograph("eintrag-\(title)", in: self); user.tap(close); user.settle()
        }
        user = Bediener("verwalten")
        user.tap("Eigenen Eintrag anlegen"); user.settle(); user.photograph("eintrag-neu", in: self)
        user = Bediener("einstellungen")
        user.tap("Assistent"); user.expect("Ohne Sprachmodell"); user.settle(); user.photograph("einstellungen-assistent", in: self)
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

    /// Nur Probe: Jedes Öffnen ist das erste nach einem Neustart.
    func testProbeBlattVerlauf() {
        let path = (ProcessInfo.processInfo.environment["SIMULATOR_SHARED_RESOURCES_DIRECTORY"] ?? "/tmp") + "/blattprobe.txt"
        var report: [String] = []
        for mode in ["endfassung"] {
            var gaps: [Int] = []
            for turn in 0..<5 {
                let user = Bediener("tagebuch", options: ["-blattfassung", mode])
                user.expect("Heutige Einträge", timeout: 30); user.settle()
                try? FileManager.default.removeItem(atPath: path)
                user.tap("Alkohol")
                let main = sheetButton(user, "Sichern")
                XCTAssertTrue(main.waitForExistence(timeout: 8)); user.settle()
                gaps.append(Int(user.app.frame.maxY - main.frame.maxY))
                if turn == 0 { user.photograph("verlauf-\(mode)", in: self) }
                let lines = (try? String(contentsOfFile: path, encoding: .utf8)) ?? "kein Protokoll"
                report.append("\(mode) \(turn) Platz \(gaps.last!)\n\(lines)")
                print("Test Case BLATTVERLAUF \(mode) \(turn) Platz \(gaps.last!) | \(lines.replacingOccurrences(of: "\n", with: " | ")) passed (0")
            }
            // Dieselbe App weiter: schließen und wieder öffnen.
            let user = Bediener("tagebuch", options: ["-blattfassung", mode])
            user.expect("Heutige Einträge", timeout: 30); user.settle()
            var again: [Int] = []
            for _ in 0..<8 {
                user.tap("Alkohol"); let main = sheetButton(user, "Sichern"), close = user.app.buttons["Abbrechen"].firstMatch
                XCTAssertTrue(main.waitForExistence(timeout: 8)); user.settle(); again.append(Int(user.app.frame.maxY - main.frame.maxY))
                user.tap(close); if !close.waitForNonExistence(timeout: 8) { again.append(-999); break }
                user.settle()
            }
            print("Test Case BLATTPROBE \(mode) \(gaps) mehrmals \(again) passed (0")
        }
        let note = XCTAttachment(string: report.joined(separator: "\n")); note.name = "blattverlauf"; note.lifetime = .keepAlways; add(note)
        testEintragsblaetter(); testEintragsblaetterBedienen()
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

    /// Auch ohne eingeschaltete Einträge steht „Nacht“ da und führt zur Auswahl. „Gefühl am Morgen“ allein zählt heute nicht.
    func testJournalOhneNacht() {
        let user = Bediener("tagebuch")
        user.expect("Heutige Einträge", timeout: 30); user.settle()
        user.tap("Einträge verwalten"); user.settle()
        for name in ["Spät gegessen", "Spät trainiert", "Bildschirm im Bett"] { user.toggle("\(name) anzeigen") }
        user.tap("Fertig"); user.settle()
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
        var sample = full.snapshot
        sample?.isDemo = true
        let demo = StandEntry(date: full.date, snapshot: sample)
        for (name, stand) in [("voll", full), ("leer", empty), ("beispiel", demo)] {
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

    /// Zeichnet die Live-Aktivität des Krafttrainings: in der Pause, beim Satz und am Ende.
    func testLiveAktivitaet() throws {
        let now = Date(), start = now.addingTimeInterval(-1500)
        let pause = KraftStand(exercise: "Schrägbankdrücken mit Kurzhanteln", set: 3, sets: 4, doneSets: 6, totalSets: 18, restStart: now, restEnd: now.addingTimeInterval(90))
        let lifting = KraftStand(exercise: "Kniebeuge", set: 1, sets: 3, doneSets: 7, totalSets: 18)
        let done = KraftStand(doneSets: 18, totalSets: 18)
        try draw("live-aktivitaet") {
            ForEach([pause, lifting, done], id: \.self) { stand in
                KraftAktivitaetAnsicht(title: "Ganzkörper A", start: start, stand: stand)
                    .frame(width: 364).background(Theme.page).clipShape(.rect(cornerRadius: 26))
                KraftKurz(stand: stand, isOver: false)
            }
            // Schlummernder und klingelnder Wecker
            ForEach([Date().addingTimeInterval(9 * 60), nil], id: \.self) { fires in
                WeckerAktivitaetAnsicht(fires: fires).frame(width: 364).background(Theme.page).clipShape(.rect(cornerRadius: 26))
            }
        }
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
