import XCTest

/// „Plan erstellen“ von der ersten Frage bis zur Planseite: mit KI, aus einer Vorlage und selbst gebaut, dazu jeder Weg zurück und jeder Fehler.
@MainActor
final class PlanErstellenTests: XCTestCase {
    private static let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    private static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    private static let screens = ["planVorlagen", "planVorschau", "planSelbst"]

    override func setUp() { continueAfterFailure = true }

    func testSeiten() { showScreens(Self.screens, pages: 3) }
    func testGrosseSchrift() { showScreens(Self.screens, pages: 6, prefix: "gross-", options: Self.large) }

    // MARK: Mit KI

    /// Vier Fragen, die Ladeseite in zwei Zuständen, die Vorschau, der Start und danach die Seite des Plans.
    func testMitKI() {
        let user = open("angehalten")
        press("Plan erstellen", user); user.expect("Wie soll dein Plan entstehen?"); picture(user, "weg")
        press("Mit KI erstellen", user, isExact: false); user.expect("Was ist dein Ziel?"); user.settle()
        XCTAssertFalse(button("Weiter", user).firstMatch.isEnabled, "Ohne Ziel geht es weiter")
        answerQuestions(user, pictures: "")
        user.expect("Dein Plan entsteht"); picture(user, "entsteht")
        Bediener.release(.antwort); user.expect("Übungen ausgesucht", timeout: 30); picture(user, "entsteht-wochen")
        Bediener.release(.antwort); user.expect("Ganzkörper im Wechsel", timeout: 30); picture(user, "vorschau", pages: 3)
        press("Plan starten", user); user.expect("Wann geht es los?"); picture(user, "start")
        press("Anderer Tag", user, isExact: false); picture(user, "start-anderer-tag"); press("Heute", user, isExact: false)
        startNow(user)
        XCTAssertTrue(user.app.navigationBars.buttons["Plan ändern"].waitForExistence(timeout: 15), "Nach dem Start fehlt die Seite des Plans")
        user.expect("Ganzkörper im Wechsel"); picture(user, "gestartet")
    }

    /// Ohne Zustimmung geht nichts hinaus. Danach geht es mit der ersten Frage weiter, und wer im Gespräch antwortet, bleibt.
    func testZustimmung() {
        let user = open("text", more: ["-server-neu"])
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false)
        user.expect("Darf Claude mitlesen?"); user.expect("Für deinen Plan verlassen"); picture(user, "zustimmung", pages: 3)
        press("Nicht jetzt", user); user.expect("Wie soll dein Plan entstehen?"); user.settle()
        XCTAssertEqual(requests(user), 0, "Vor der Zustimmung ging etwas hinaus")
        press("Mit KI erstellen", user, isExact: false); press("Zustimmen", user)
        let code = user.app.textFields["Einladungscode"]
        guard code.isThere(within: 10) else { return XCTFail("Das Feld für den Code fehlt") }
        user.type("ABCDEFGH23", into: code); press("Verbinden", user)
        user.expect("Was ist dein Ziel?", timeout: 20); picture(user, "ziel-nach-zustimmung")
    }

    /// Wer schon zugestimmt hatte, liest, was neu ist.
    func testZustimmungNeu() {
        let user = open("text", more: ["-zustimmung-ohne-plan"])
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false)
        // Ihre Zustimmung gilt weiter für Fragen, nur der Plan fragt noch einmal.
        user.expect("Neu ist: Trainingspläne mit KI"); picture(user, "zustimmung-neu")
        press("Zustimmen", user); user.expect("Was ist dein Ziel?", timeout: 20)
    }

    /// Ohne Netz bleiben die Antworten stehen, und der zweite Versuch gelingt.
    func testOhneNetz() {
        let user = open("offline")
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false); answerQuestions(user)
        user.expect("Keine Verbindung", timeout: 20); user.expect("Deine Antworten sind gespeichert."); picture(user, "ohne-netz")
        press("Abbrechen", user); user.expect("Was hast du zur Hand?"); press("Plan erstellen", user)
        user.expect("Ganzkörper im Wechsel", timeout: 30)
    }

    /// Ist das Kontingent verbraucht, sendet nichts mehr, und die Vorlagen sind einen Tipp entfernt.
    func testKontingent() {
        let user = open("kontingent")
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false); answerQuestions(user)
        user.expect("Kontingent verbraucht", timeout: 20); picture(user, "kontingent")
        XCTAssertFalse(button("Nochmal versuchen", user).firstMatch.isEnabled, "Trotz leerem Kontingent geht noch eine Anfrage")
        press("Vorlage nehmen", user); user.expect("Muskelaufbau"); picture(user, "vorlagen")
    }

    /// Ein Blutdruckwert im Wunsch bleibt hier und bleibt stehen. Ein harmloser Wunsch wird ein Vorschlag, den erst „Übernehmen“ einsetzt.
    func testMitKIAendern() {
        let user = open("text")
        openTemplate(user); press("Mit KI ändern", user); user.expect("Was soll anders sein?"); picture(user, "wunsch")
        let field = user.app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Dein Wunsch' AND elementType IN {49, 52}")).firstMatch
        guard field.isThere(within: 8) else { return XCTFail("Das Feld für den Wunsch fehlt") }
        user.type("Mein Blutdruck war 150 zu 95", into: field); press("Vorschlag holen", user)
        user.expect("das auf deinem iPhone bleibt"); picture(user, "wunsch-bleibt-hier")
        XCTAssertEqual(requests(user), 0, "Ein Blutdruckwert ging hinaus")
        press("Schließen", user, isTop: true); user.expect("Entwurf"); user.settle(); press("Mit KI ändern", user)
        XCTAssertEqual(field.value as? String, "Mein Blutdruck war 150 zu 95", "Der getippte Wunsch ist weg")
        user.type(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 40), into: field, at: field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)))
        press("Mehr Rücken", user); press("Vorschlag holen", user)
        user.expect("Kraft mit mehr Rücken", timeout: 30); picture(user, "vorschlag")
        press("Entwurf behalten", user, isTop: true); user.expect("Muskelaufbau"); user.settle()
        press("Mit KI ändern", user); press("Vorschlag holen", user); user.expect("Kraft mit mehr Rücken", timeout: 30); press("Übernehmen", user)
        press("Plan starten", user); user.expect("Wann geht es los?")
    }

    /// Mit den erfundenen Trainings der Bedientests entsteht kein Plan mit KI, es sei denn, der Server ist nachgestellt. Es kommt weder die Zustimmung noch eine Frage.
    func testBeispieldaten() {
        let user = Bediener("plaeneLeer", options: ["-umbruch"])
        user.expect("Noch kein Plan", timeout: 20); user.settle()
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false)
        user.expect("Nur mit eigenen Daten"); picture(user, "beispieldaten")
        XCTAssertFalse(user.element("Darf Claude mitlesen?").exists || user.element("Was ist dein Ziel?").exists, "Mit erfundenen Trainings geht es zur KI weiter")
        press("Vorlage nehmen", user); user.expect("Muskelaufbau")
    }

    // MARK: Vorlage

    /// Ansehen kostet nichts: Das X führt zu den anderen Vorlagen. Nach einer Änderung fragt es, und „Behalten“ legt den Entwurf in die Liste.
    func testVorlage() {
        let user = open("text")
        openTemplate(user); press("Schließen", user); user.expect("Kurz und knackig")
        press("Muskelaufbau", user, isExact: false); user.expect("8 Wochen"); user.settle()
        press("Unterkörper A", user, isExact: false); user.expect("Beinpresse"); picture(user, "routine-im-entwurf"); press("Abbrechen", user)
        press("Selbst ändern", user); user.expect("Deine Woche"); user.settle(); press("Eine Woche weniger", user); picture(user, "entwurf-aendern")
        press("Vorschau ansehen", user); user.expect("7 Wochen"); user.settle()
        press("Schließen", user); user.expect("Entwurf behalten?"); picture(user, "entwurf-behalten"); user.tap(user.app.alerts.buttons["Behalten"])
        user.expect("Neuen Plan erstellen", timeout: 15); user.expect("Muskelaufbau"); picture(user, "entwurf-in-der-liste")
    }

    /// Läuft schon ein Plan, fragt der Start. Danach pausiert der alte.
    func testPlanWechseln() {
        let user = Bediener("plaeneAlle", options: ["-server-nachgestellt", "text", "-umbruch"])
        press("Neuen Plan erstellen", user, isTop: false); press("Vorlage nehmen", user, isExact: false)
        press("Muskelaufbau", user, isExact: false); press("Plan starten", user); user.expect("Wann geht es los?"); press("Heute", user, isExact: false)
        user.settle(); pressLast("Plan starten", user); user.expect("Plan wechseln?"); picture(user, "wechseln"); user.tap(user.app.alerts.buttons["Wechseln"])
        XCTAssertTrue(user.app.navigationBars.buttons["Plan ändern"].waitForExistence(timeout: 15), "Nach dem Start fehlt die Seite des Plans")
        user.expect("Muskelaufbau"); user.tap(user.app.navigationBars.buttons.firstMatch); user.expect("Läuft gerade"); picture(user, "gewechselt", pages: 2)
    }

    /// Ohne Plan führt die Startseite Fitness selbst zu „Plan erstellen“, und nach dem Start steht der neue Plan offen da.
    func testPlanVonDerStartseite() {
        let user = Bediener("training", options: ["-frisch", "-eigene", "-zugriffgefragt", "-umbruch"])
        user.expect("Noch kein Plan"); picture(user, "startseite-leer")
        press("Plan erstellen", user); user.expect("Wie soll dein Plan entstehen?"); user.settle()
        press("Vorlage nehmen", user, isExact: false); press("Muskelaufbau", user, isExact: false); user.expect("8 Wochen")
        press("Plan starten", user); user.expect("Wann geht es los?"); press("Heute", user, isExact: false); startNow(user)
        let change = user.app.navigationBars.buttons["Plan ändern"]
        XCTAssertTrue(change.waitForExistence(timeout: 15), "Nach dem Start fehlt die Seite des Plans")
        user.tap(user.app.navigationBars.buttons.firstMatch) { change.waitForNonExistence(timeout: 8) }
        user.expect("0 von "); user.expect("Heutige Aktivität"); picture(user, "startseite-mit-plan")
    }

    // MARK: Selbst

    /// Leer geht es nicht weiter. Danach steht eine eigene Routine am Montag, und Schließen und ein Neustart kosten nichts.
    func testSelbstBauen() {
        let own = ["-eigene", "-zugriffgefragt"]
        var user = Bediener("training", options: ["-frisch"] + own)
        openPlans(user); press("Plan erstellen", user); press("Selbst bauen", user, isExact: false); user.expect("Deine Woche"); picture(user, "selbst-leer")
        XCTAssertFalse(button("Vorschau ansehen", user).firstMatch.isEnabled, "Ein leerer Plan geht weiter")
        press("Montag", user, isExact: false); user.expect("Neue Routine"); picture(user, "selbst-tag")
        addRoutine(user); user.expect("3 Sätze"); user.settle(); picture(user, "selbst-woche")
        // Ein zweites Training am selben Tag, danach wieder weg.
        press("Montag", user, isExact: false); press("Weiteres Training", user); press(Self.routine, user, isExact: false); user.settle()
        XCTAssertEqual(button(Self.routine, user, isExact: false).count, 2, "Am Montag stehen nicht zwei Trainings"); picture(user, "selbst-zwei-am-tag")
        press("Montag", user, isExact: false); press("Training entfernen", user); user.settle()
        XCTAssertEqual(button(Self.routine, user, isExact: false).count, 1, "Das zweite Training ist noch da")
        // Eine einzelne Woche ändern und danach auf alle übertragen.
        press("Woche wählen", user); user.tap(user.app.buttons["Woche 2, gleich"].firstMatch); user.settle()
        press("Mittwoch", user, isExact: false); press(Self.routine, user, isExact: false); user.settle()
        press("Woche wählen", user); picture(user, "selbst-wochen", inMenu: true); user.tap(user.app.buttons["Alle wie Woche 2"].firstMatch); user.settle()
        XCTAssertEqual(button("Woche wählen", user).firstMatch.value as? String, "Alle Wochen", "Die Wochen sind nicht gleich")
        press("Zurück", user); user.expect("Wie soll dein Plan entstehen?"); press("Schließen", user); user.settle()

        user = Bediener("training", options: own)
        openPlans(user); press("Plan erstellen", user); press("Selbst bauen", user, isExact: false); user.expect(Self.routine)
        press("Vorschau ansehen", user); user.expect("2 Tage je Woche"); picture(user, "selbst-vorschau")
        press("Plan starten", user); user.expect("Wann geht es los?"); startNow(user)
        XCTAssertTrue(user.app.navigationBars.buttons["Plan ändern"].waitForExistence(timeout: 15), "Nach dem Start fehlt die Seite des Plans")
        user.expect("Mein Plan")
        Bediener("heute", options: ["-frisch", "-eigene"]).settle()
    }

    /// Apple Health liest nach einem Fehler noch einmal: Der Start wartet, „Verwerfen“ und „Behalten“ gibt es solange nicht, und nach dem Schließen startet der Plan von selbst.
    func testStartWartet() {
        let user = Bediener("heute", options: ["-frisch", "-eigene", "-zugriffgefragt", "-plan-wartet", "-ladefehler-einmal"])
        user.expect("Laden hat nicht geklappt", timeout: 30); user.tap("Erneut versuchen")
        user.open(tab: "Fitness"); user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Trainingspläne"]); user.expect("Laufplan"); user.settle()
        press("Neuen Plan erstellen", user); press("Vorlage nehmen", user, isExact: false); press("Muskelaufbau", user, isExact: false); user.expect("8 Wochen")
        press("Plan starten", user); user.expect("Wann geht es los?"); press("Heute", user, isExact: false)
        user.settle(); pressLast("Plan starten", user); user.expect("Plan wechseln?"); user.tap(user.app.alerts.buttons["Wechseln"])
        user.expect("liest gerade noch deine Trainings"); picture(user, "start-wartet")
        XCTAssertFalse(button("Plan starten", user).firstMatch.isEnabled, "Der Plan ließe sich zweimal starten")
        press("Schließen", user); user.settle(); user.expect("Neuen Plan erstellen")
        XCTAssertFalse(user.element("Entwurf behalten?").exists, "Verwerfen, obwohl der Start schon wartet")
        XCTAssertFalse(user.element("Muskelaufbau").exists, "Der Plan steht vor dem Lesen in der Liste")
        Bediener.release(.laden); user.expect("Muskelaufbau", timeout: 30); user.settle(); picture(user, "start-gewartet")
        Bediener("heute", options: ["-frisch", "-eigene"]).settle()
    }

    // MARK: Größte Schrift

    func testRiesig() {
        var user = open("angehalten", more: Self.largest)
        press("Plan erstellen", user); user.expect("Wie soll dein Plan entstehen?"); picture(user, "riesig-weg", pages: 4)
        press("Mit KI erstellen", user, isExact: false); answerQuestions(user, pictures: "riesig-", pages: 6)
        user.expect("Dein Plan entsteht"); picture(user, "riesig-entsteht", pages: 4)
        Bediener.release(.antwort); user.expect("Übungen ausgesucht", timeout: 30); Bediener.release(.antwort)
        user.expect("Ganzkörper im Wechsel", timeout: 30); picture(user, "riesig-vorschau", pages: 6)
        press("Plan starten", user); user.expect("Wann geht es los?"); picture(user, "riesig-start", pages: 4)

        user = open("offlineImmer", more: Self.largest)
        press("Plan erstellen", user); press("Mit KI erstellen", user, isExact: false); answerQuestions(user)
        user.expect("Keine Verbindung", timeout: 20); picture(user, "riesig-ohne-netz", pages: 3)
        press("Vorlage nehmen", user); user.expect("Muskelaufbau"); press("Muskelaufbau", user, isExact: false)
        press("Mit KI ändern", user); user.expect("Was soll anders sein?"); picture(user, "riesig-wunsch", pages: 3)
    }

    // MARK: Wege

    private static let routine = "Mein Rumpf"
    /// Ohne eigene Routine führt nur „Neue Routine“ weiter.
    private func addRoutine(_ user: Bediener) {
        press("Neue Routine", user)
        let name = user.app.textFields["Name der Routine"]
        guard name.isThere(within: 10) else { return XCTFail("Der Editor der Routine fehlt") }
        user.type(Self.routine, into: name); user.tap("Fertig"); user.tap("Übung hinzufügen")
        let field = user.exerciseSearch
        XCTAssertTrue(field.waitForExistence(timeout: 15), "Die Suche fehlt")
        user.tap(field); field.typeText("trap bar")
        user.tap("Kreuzheben mit der Trap Bar auswählen"); user.tap("1 Übung hinzufügen"); user.tap("Sichern")
    }

    private func open(_ fall: String, more: [String] = []) -> Bediener {
        let user = Bediener("plaeneLeer", options: ["-server-nachgestellt", fall, "-umbruch"] + more)
        user.expect("Noch kein Plan", timeout: 20); user.settle()
        return user
    }
    private func openPlans(_ user: Bediener) {
        user.tap(user.app.navigationBars.buttons["Mehr"]); user.tap(user.app.buttons["Trainingspläne"]); user.expect("Noch kein Plan"); user.settle()
    }
    private func openTemplate(_ user: Bediener) {
        press("Vorlagen ansehen", user); user.expect("Kurz und knackig"); user.settle(); press("Muskelaufbau", user, isExact: false); user.expect("8 Wochen"); user.settle()
    }

    /// Von „Was ist dein Ziel?“ bis „Plan erstellen“.
    private func answerQuestions(_ user: Bediener, pictures: String? = nil, pages: Int = 1) {
        func see(_ name: String) { if let pictures { picture(user, pictures + name, pages: pages) } }
        user.expect("Was ist dein Ziel?"); press("Muskeln aufbauen", user, isExact: false); see("ziel"); press("Weiter", user)
        user.expect("Wie oft willst du trainieren?"); see("tage"); press("Weiter", user)
        user.expect("Wie viel Zeit hast du?"); see("zeit"); press("Weiter", user)
        user.expect("Was hast du zur Hand?"); see("geraete"); press("Plan erstellen", user)
    }

    /// Der Knopf im Startblatt heißt wie der auf der Seite darunter.
    private func startNow(_ user: Bediener) {
        user.settle(); pressLast("Plan starten", user)
        XCTAssertTrue(user.element("Wann geht es los?").waitForNonExistence(timeout: 15), "Der Plan ist nicht gestartet")
    }

    private func button(_ label: String, _ user: Bediener, isExact: Bool = true) -> XCUIElementQuery {
        user.app.buttons.matching(NSPredicate(format: isExact ? "label == %@" : "label CONTAINS %@", label))
    }
    /// Der Knopf mit diesem Namen, der frei liegt: Unter dem Blatt steht auch die Seite „Trainingspläne“ mit ähnlichen Knöpfen. `isTop`: Trägt er denselben Namen wie einer darunter, zählt der obere.
    private func press(_ label: String, _ user: Bediener, isExact: Bool = true, isTop: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let all = button(label, user, isExact: isExact)
        _ = all.firstMatch.isThere(within: 10); user.settle()
        let free = all.allElementsBoundByIndex.filter { user.isReachable($0) }
        // Nach Bildern bis zum Ende der Seite liegt das Ziel auch einmal weiter oben, und `front` rollt nur nach unten.
        let wanted = isTop ? all.allElementsBoundByIndex.last ?? all.firstMatch : all.firstMatch
        guard let target = (isTop ? free.last : free.first) ?? (user.reach(wanted) ? wanted : user.front(all)) else { return XCTFail("„\(label)“ fehlt oder ist verdeckt", file: file, line: line) }
        user.tap(target)
    }
    private func pressLast(_ label: String, _ user: Bediener, file: StaticString = #filePath, line: UInt = #line) { press(label, user, isTop: true, file: file, line: line) }

    private func picture(_ user: Bediener, _ name: String, pages: Int = 1, inMenu: Bool = false) {
        user.settle()
        let small = user.smallTargets(inMenu: inMenu)
        XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe in \(name): \(small.joined(separator: ", "))")
        user.photograph("erstellen-\(name)", pages: pages, in: self)
    }
    private func requests(_ user: Bediener) -> Int {
        let counter = user.element("Anfragen an den Server:")
        guard counter.waitForExistence(timeout: 5) else { return -1 }
        return Int(counter.label.filter(\.isNumber)) ?? -1
    }
}
