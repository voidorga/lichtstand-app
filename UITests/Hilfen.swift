import XCTest

/// Was die App an den Test zurückruft, siehe `Zuruf.tell`.
private enum Rueckruf {
    private static let lock = NSLock()
    private static var touched = 0, answered = 0, felt = 0
    /// So viele Haptiken hat die App gespielt.
    static var haptics: Int { lock.withLock { felt } }
    /// So viele Berührungen hat die App seit dem ersten Tipp dieses Durchgangs gemeldet.
    static var touches: Int { lock.withLock { touched } }
    /// So oft hat sie geantwortet, dass sie gerade nicht rechnet.
    static var answers: Int { lock.withLock { answered } }

    static let listens: Void = {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        // Die App ruft abwechselnd mit zwei Namen, siehe `Zuruf.seen`.
        for name in ["lichtstand.beruehrt.a", "lichtstand.beruehrt.b"] {
            CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
                Rueckruf.lock.withLock { Rueckruf.touched += 1 }
            }, name as CFString, nil, .deliverImmediately)
        }
        for name in ["lichtstand.haptik.a", "lichtstand.haptik.b"] {
            CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
                Rueckruf.lock.withLock { Rueckruf.felt += 1 }
            }, name as CFString, nil, .deliverImmediately)
        }
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Rueckruf.lock.withLock { Rueckruf.answered += 1 }
        }, "lichtstand.da" as CFString, nil, .deliverImmediately)
    }()

    /// Die Rufe kommen über die Hauptschleife, ein `sleep` hielte sie auf.
    static func wait(_ seconds: TimeInterval, until isDone: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !isDone() {
            guard Date() < end else { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return true
    }
}

/// Bekommt XCTest das Ende einer Animation nicht gemeldet, dauert bis zum nächsten Start der App jeder Schritt eine Minute (Issue 15). Scheitert der Test danach,
/// rollt er nicht mehr und hört spätestens beim zweiten Fehler auf, statt den ganzen Teil in die Zeitgrenze zu ziehen. `Scripts/wiederholbar.sh` lässt ihn einmal neu laufen.
private final class Haengewache: NSObject, XCTestObservation {
    static let shared: Haengewache = {
        let watch = Haengewache()
        XCTestObservationCenter.shared.addTestObserver(watch)
        return watch
    }()
    private var hangs = false
    /// Nach einem Hänger ist schon etwas gescheitert. Jede weitere Suche kostete nur Minuten.
    private(set) var isOver = false

    func appStarts() { hangs = false; isOver = false }
    func noteHang() { hangs = true }
    func testCase(_ testCase: XCTestCase, didRecord issue: XCTIssue) {
        guard hangs else { return }
        isOver = true
        testCase.continueAfterFailure = false
    }
}

extension XCUIElement {
    /// Wie `waitForExistence`, sieht aber sofort nach. XCTest wartet vor dem ersten Blick rund eine Sekunde, auch wenn das Element längst dasteht.
    /// Nur, wo danach `Bediener.type`, `Bediener.tap("…")` oder `settle` kommt: Die warten selbst und suchen das Element neu. Vor einem Bild, einem abgelesenen Wert oder
    /// „ist nicht da“ bleibt `waitForExistence`, sonst zählt noch ein Element der vorigen Seite. Für „verschwindet“ gibt es aus demselben Grund kein Gegenstück.
    func isThere(within timeout: TimeInterval) -> Bool { exists || waitForExistence(timeout: timeout) }
}

/// Startet die App deutsch, tippt nach Beschriftung und legt Bilder im Testergebnis ab.
@MainActor
struct Bediener {
    let app = XCUIApplication()

    /// `screen`: Ansicht aus `Pruefansicht` mit Beispieldaten. `nil`: ganz neu, wie nach der Installation, oder mit `keepsData` wie beim nächsten Öffnen.
    /// `environment`: ohne Angabe ist es in der App später Vormittag, siehe `day`. `systemTime` nimmt die Uhr des Rechners.
    init(_ screen: String? = nil, keepsData: Bool = false, options: [String] = [], environment: [String: String]? = nil) {
        if environment == Self.systemTime { Self.passMidnight() }
        app.launchEnvironment = environment ?? Self.day
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + (screen.map { ["-pruefansicht", $0] } ?? (keepsData ? [] : ["-frisch"])) + options
        Haengewache.shared.appStarts(); Self.isFresh = true
        #if targetEnvironment(simulator)
        app.launch()
        #else
        fatalError("Diese Tests legen Daten an und löschen sie. Starte sie nur im Simulator.")
        #endif
    }

    /// Startet mit genau diesen Argumenten, z. B. ein zweites Mal mit den gesicherten Daten.
    init(launching arguments: [String]) {
        app.launchEnvironment = Self.day
        app.launchArguments = arguments
        Haengewache.shared.appStarts(); Self.isFresh = true
        #if targetEnvironment(simulator)
        app.launch()
        #else
        fatalError("Diese Tests legen Daten an und löschen sie. Starte sie nur im Simulator.")
        #endif
    }

    /// Kurz vor Mitternacht erst danach starten: Sonst zeigt die offene Seite mitten im Test den Vortag, und „Heute Nacht“ fehlt.
    private static func passMidnight() {
        let left = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)).timeIntervalSinceNow
        if left > 0, left < 90 { Thread.sleep(forTimeInterval: left + 2) }
    }

    private static var lastOffset: Int?
    /// Seit dem Start wurde noch nicht auf das Laden gewartet.
    private static var isFresh = false

    /// So viele Tipps kamen in diesem Durchgang nicht an oder bewirkten nichts.
    private static var noted = 0

    /// Die Uhr der App in jedem Test, der nichts anderes sagt: beim ersten Start 11 Uhr und danach mitlaufend, egal wann der Lauf beginnt. Sonst
    /// wechselte um Mitternacht mitten im Test der Tag. Einmal je Lauf bestimmt, damit sich zwischen zwei Starts nichts verschiebt.
    static let day: [String: String] = zone(at: 11)
    /// Die Uhr des Rechners, nur für den echten Kalender: iOS legt ganztägige Einträge nach der Zeitzone des Geräts ab.
    static let systemTime: [String: String] = [:]

    /// Ein Datum, wie die App es mit `day` schreibt. Der Rechner kann schon oder noch einen anderen Tag haben.
    static func written(_ format: Date.FormatStyle, daysAgo: Int = 0) -> String {
        var style = format.locale(Locale(identifier: "de_DE"))
        style.timeZone = TimeZone(identifier: day["TZ"] ?? "GMT") ?? .gmt
        return Date().addingTimeInterval(Double(-daysAgo) * 86_400).formatted(style)
    }

    /// Ab 19 Uhr läuft die Uhr der Beispieldaten mit.
    static var evening: [String: String] { zone(at: 20) }
    /// Weit weg von Mitternacht, zu jeder Zeit des Laufs.
    static var noon: [String: String] { zone(at: 12) }

    /// Zeitzone, in der es jetzt 23:58 Uhr ist, mit dem Tag davor und dem danach, geschrieben wie „24. Dezember“.
    static var beforeMidnight: (environment: [String: String], old: String, new: String) {
        let now = Date(), minute = Int(now.timeIntervalSince1970 / 60) % 1440, ahead = 23 * 60 + 58 - minute
        var offset = ahead > 14 * 60 ? ahead - 1440 : ahead
        // Ein zweiter Aufruf Minuten später meint denselben Tag, auch wenn dazwischen die Seite der Datumsgrenze wechselte.
        if let last = lastOffset, abs(offset - last) > 720 { offset += offset > last ? -1440 : 1440 }
        lastOffset = offset
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_DE"); formatter.timeZone = TimeZone(secondsFromGMT: offset * 60); formatter.dateFormat = "d. MMMM"
        return (["TZ": String(format: "GMT%@%02d%02d", offset < 0 ? "-" : "+", abs(offset) / 60, abs(offset) % 60)], formatter.string(from: now), formatter.string(from: now.addingTimeInterval(300)))
    }

    /// Zeitzone, in der diese Stunde gerade läuft.
    private static func zone(at wanted: Int) -> [String: String] {
        let hour = Int(Date().timeIntervalSince1970 / 3600) % 24, ahead = (wanted - hour + 24) % 24, offset = ahead > 14 ? ahead - 24 : ahead
        return ["TZ": offset == 0 ? "GMT" : "Etc/GMT\(offset > 0 ? "-" : "+")\(abs(offset))"]
    }

    /// Für `-pruefansicht kanarie`. Die Meldung nennt Wort, Fundstelle und die Abweichungen.
    func expectCleanCanary(timeout: TimeInterval = 40, file: StaticString = #filePath, line: UInt = #line) {
        guard !app.staticTexts["Kanarie: sauber"].waitForExistence(timeout: timeout) else { return }
        let shown = element("Kanarie:")
        XCTFail(shown.exists ? shown.label : "Die Probe erscheint nicht", file: file, line: line)
    }

    /// Ruft die laufende App, siehe `Zuruf`: `lichtstand.uhr.vor` stellt die Uhr der Gespräche eine Viertelstunde vor.
    static func call(_ name: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true) }

    /// Lässt durch, was die App festhält, siehe `Halt` in `App/Kern/Zuruf.swift`. Wartet dort noch nichts, gilt der Ruf für das Nächste, nur beim Rechnen nicht.
    static func release(_ halt: Halt) { call("lichtstand.weiter.\(halt.rawValue)") }
    enum Halt: String {
        case antwort, suche, rechnen, zuruecknehmen
        case ki, netz, rueckzug
        case laden, bild, frist, loeschen
        case meldung
    }

    /// Anteil eines Prozessorkerns, den die App rechnet, während niemand etwas tut. 1 heißt: dauernd.
    func load(over seconds: TimeInterval = 5) -> Double? {
        guard let start = workingTime() else { return nil }
        Thread.sleep(forTimeInterval: seconds)
        guard let end = workingTime(), end.clock > start.clock else { return nil }
        return (end.work - start.work) / (end.clock - start.clock)
    }
    /// Was seit dem Start beim Rollen neu entstand: nachgestellte Neigungen, dabei gemalte Glaskanten, Blöcke des Motivs, wie oft derselbe Block höchstens entstand, wie oft ein lebendiges Diagramm rechnete, alle fertigen Bilder von Diagrammen und der Weg der Seite in Punkten, von Ruhe zu Ruhe.
    func drawings() -> (tilts: Int, rims: Int, blocks: Int, most: Int, charts: Int, pictures: Int, distance: Int)? {
        guard let part = report()?.components(separatedBy: "Gerollt ").last else { return nil }
        let numbers = part.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap { Int($0) }
        return numbers.count >= 7 ? (numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5], numbers[6]) : nil
    }

    private func workingTime() -> (work: Double, clock: Double)? {
        guard let part = report()?.components(separatedBy: "Prozessor ").last else { return nil }
        let numbers = part.replacingOccurrences(of: " s", with: "").components(separatedBy: " von ").compactMap { Double($0) }
        return numbers.count == 2 ? (work: numbers[0], clock: numbers[1]) : nil
    }
    /// Frische Meldung vom `Bewegungsmelder`.
    private func report() -> String? {
        let field = app.descendants(matching: .any)["bewegungen"].firstMatch
        // Jede Meldung nennt die Uhrzeit, eine neue lautet deshalb immer anders als die vorige.
        let last = field.exists ? (try? field.snapshot())?.label : nil
        Self.call("lichtstand.bewegungen")
        for _ in 0..<20 {
            if field.waitForExistence(timeout: 1), let label = (try? field.snapshot())?.label, label != last { return label }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return nil
    }

    /// Schreibt ins Protokoll, was sich in der App gerade bewegt. `Scripts/ruhe.sh` und die Bilder nennen sonst nur, dass etwas hing, nicht was.
    @discardableResult
    private func noteMovement(_ occasion: String) -> String {
        Self.call("lichtstand.bewegungen")
        let field = app.descendants(matching: .any)["bewegungen"].firstMatch
        let text = field.waitForExistence(timeout: 5) ? field.label : "Die App antwortet nicht"
        XCTContext.runActivity(named: "UNRUHE \(occasion): \(text)") { _ in }
        return text
    }

    /// Kommt die App nicht zur Ruhe, wartet XCTest in einem einzigen Schritt 60 Sekunden. So lange braucht sonst keiner.
    private func timed(_ occasion: @autoclosure () -> String, _ step: () -> Void) {
        let start = Date()
        step()
        guard Date().timeIntervalSince(start) > 50 else { return }
        noteMovement("bei \(occasion())")
        Haengewache.shared.noteHang()
    }

    /// Tippt wie `XCUIElement.tap()` und fragt die App, ob die Berührung ankam. Die Tests tippen nur hierüber (`Scripts/pruefe.sh`).
    func tap(_ target: XCUIElement) { touch(target) }
    /// Dasselbe an einer Stelle der Seite.
    func tap(_ place: XCUICoordinate) { touch(nil, at: place) }

    /// Ein Knopf außerhalb der App, etwa in der Dynamic Island. Die App meldet diese Berührung nicht, deshalb prüft der Aufrufer die Wirkung.
    func tapOutside(_ target: XCUIElement) { target.tap() }

    /// Bedient etwas und zählt, wie oft die App dabei spielt. Eine Haptik zu viel käme kurz danach, deshalb wird am Ende noch gewartet.
    func feel(_ what: String, _ wanted: Int = 1, file: StaticString = #filePath, line: UInt = #line, _ step: () -> Void) {
        _ = Rueckruf.listens
        _ = Rueckruf.wait(0.7) { false }
        let before = Rueckruf.haptics
        step()
        _ = Rueckruf.wait(5) { Rueckruf.haptics > before + max(wanted, 1) - 1 || wanted == 0 }
        _ = Rueckruf.wait(1) { false }
        let count = Rueckruf.haptics - before
        XCTContext.runActivity(named: "HAPTIK \(count) von \(wanted): \(what)") { _ in }
        XCTAssertEqual(count, wanted, "Haptik bei „\(what)“", file: file, line: line)
    }

    /// Auf einem langsamen Mac verliert der Simulator vereinzelt eine Berührung. Nur wenn die App keine gemeldet hat (`Zuruf.reportsTouches`), folgt genau ein zweiter Tipp.
    /// Kam sie an und es passiert trotzdem nichts, liegt es an der App, und der Test soll rot werden. `false`: Auch der zweite kam nicht an.
    @discardableResult
    private func touch(_ target: XCUIElement?, at place: XCUICoordinate? = nil) -> Bool {
        // Der erste Tipp nach dem Start träfe sonst noch den Ladebildschirm.
        if Self.isFresh { Self.isFresh = false; _ = app.otherElements["Lichtstand lädt"].waitForNonExistence(timeout: 20) }
        let strike: () -> Void = {
            guard let place else { target?.tap(); return }
            place.tap()
        }
        _ = Rueckruf.listens
        // Das Ende eines Wischens davor soll nicht als dieser Tipp zählen.
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        let before = Rueckruf.touches
        timed(target.map { $0.exists ? "„\($0.identifier.isEmpty ? $0.label : $0.identifier)“" : "Tipp auf etwas, das nun weg ist" } ?? "Tipp auf eine Stelle") { strike() }
        if Rueckruf.wait(2, until: { Rueckruf.touches > before }) { return true }
        // Vielleicht rechnet die App nur, dann wäre ein zweiter Tipp einer zu viel. Erst nach zwei Antworten ist der erste wirklich verloren.
        for _ in 0..<2 {
            let asked = Rueckruf.answers
            Self.call("lichtstand.bist.du.da")
            guard Rueckruf.wait(60, until: { Rueckruf.answers > asked }) else { note("KEINE ANTWORT der App nach einem Tipp"); return true }
            if Rueckruf.wait(1, until: { Rueckruf.touches > before }) { return true }
        }
        // Ist das Ziel weg, hat der Tipp gewirkt, nur eben in einem Fenster von iOS.
        if let target, !isReachable(target) { return true }
        let what = target.map { described($0) } ?? "an einer Stelle der Seite"
        note("TIPP VERLOREN \(what)")
        guard Rueckruf.touches == before else { return true }
        strike()
        guard Rueckruf.wait(5, until: { Rueckruf.touches > before }) else { note("TIPP ZWEIMAL VERLOREN \(what)"); return false }
        if Rueckruf.wait(1, until: { Rueckruf.touches > before + 1 }) { XCTFail("Der erste Tipp auf \(what) kam doch noch an, gewirkt haben beide. Das liegt am Test, nicht an der App.") }
        return true
    }

    private func described(_ target: XCUIElement) -> String { "„\(target.identifier.isEmpty ? target.label : target.identifier)“ bei \(target.frame)" }

    /// Schreibt eine Zeile für `Scripts/tipps.sh` ins Protokoll und legt ein Bild dazu.
    private func note(_ text: String) {
        Self.noted += 1
        XCTContext.runActivity(named: "\(text), Bild tipp-\(Self.noted)") { step in
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "tipp-\(Self.noted)"; picture.lifetime = .keepAlways
            step.add(picture)
        }
    }

    /// Schreibt in ein Feld, sobald es die Eingabe hat.
    /// `place`: dorthin getippt landet die Schreibmarke, sonst in der Mitte des Feldes.
    func type(_ text: String, into target: XCUIElement, at place: XCUICoordinate? = nil, file: StaticString = #filePath, line: UInt = #line) {
        tap(target, at: place, file: file, line: line) { app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == 1")).firstMatch.waitForExistence(timeout: 15) }
        timed("Tippen") { target.typeText(text) }
    }

    /// Tippt und wartet auf die Wirkung. Bleibt sie aus, obwohl die Berührung ankam, ist das ein Fehler der App: Der Test wird rot und nennt, was sich gerade bewegt.
    /// `place`: getippt wird dort statt in der Mitte.
    func tap(_ target: XCUIElement, at place: XCUICoordinate? = nil, file: StaticString = #filePath, line: UInt = #line, until hasWorked: () -> Bool) {
        waitForPlace(of: target)
        let hasReached = touch(target, at: place)
        guard !hasWorked() else { return }
        let what = target.exists ? described(target) : "ein Ziel, das nicht mehr da ist,"
        note("TIPP OHNE WIRKUNG \(what)")
        noteMovement("nach wirkungslosem Tipp")
        XCTFail(hasReached ? "Der Tipp auf \(what) kam in der App an und bewirkte nichts" : "Der Tipp auf \(what) kam zweimal nicht in der App an", file: file, line: line)
    }

    /// Der große Knopf „Neues Gespräch“ auf einer Karte. Oben steht ein kleiner mit demselben Namen. `sentence`: Satz der Karte, er verschwindet mit ihr.
    func startNewTalk(insteadOf sentence: String, file: StaticString = #filePath, line: UInt = #line) {
        let buttons = app.buttons.matching(identifier: "Neues Gespräch").allElementsBoundByIndex
        guard let target = buttons.max(by: { $0.frame.width < $1.frame.width }) else { XCTFail("„Neues Gespräch“ fehlt", file: file, line: line); return }
        tap(target, file: file, line: line) { element(sentence).waitForNonExistence(timeout: 15) }
        settle()
    }

    /// Wo das Element gerade liegt, ohne den Test abzubrechen. `nil`: Es ist nicht da oder iOS hat ihm noch keinen Platz gegeben.
    private func place(of target: XCUIElement) -> CGRect? {
        guard target.exists, let frame = (try? target.snapshot())?.frame, !frame.isEmpty, !frame.isInfinite, frame.minX.isFinite, frame.minY.isFinite else { return nil }
        return frame
    }

    /// Kurz nach dem Start steht ein Knopf schon im Baum, liegt aber noch nirgends. `isHittable` und `tap()` brechen dann den Test ab. Wartet, bis geladen
    /// ist und das Element an einem Ort bleibt. Liegt es weiter unten auf der Seite, wartet es nur kurz: Dorthin rollt der Aufrufer.
    private func waitForPlace(of target: XCUIElement) {
        waitForValues()
        let start = Date(), screen = app.frame
        var last: CGRect?
        while Date().timeIntervalSince(start) < 8 {
            let now = place(of: target)
            if let now, now == last, screen.intersects(now) || Date().timeIntervalSince(start) > 1.5 { return }
            last = now
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    /// Wie `isHittable`, bricht aber nicht ab, wenn das Element keinen Platz hat oder neben dem Bildschirm liegt.
    func isReachable(_ target: XCUIElement) -> Bool {
        guard let frame = place(of: target), app.frame.intersects(frame) else { return false }
        return target.isHittable
    }

    /// Wartet auf das Ende des Ladebildschirms und der Platzhalter danach.
    private func waitForValues() {
        Self.isFresh = false
        _ = app.otherElements["Lichtstand lädt"].waitForNonExistence(timeout: 20)
        _ = app.otherElements["Wird geladen"].firstMatch.waitForNonExistence(timeout: 20)
    }

    /// Der erste Treffer, der frei liegt, notfalls nach Rollen. Unter einem Blatt steht auch die verdeckte Seite im Baum, `firstMatch` träfe dort oft sie.
    func front(_ matches: XCUIElementQuery) -> XCUIElement? {
        _ = matches.firstMatch.waitForExistence(timeout: 8)
        for _ in 0..<12 where !Haengewache.shared.isOver {
            if let found = matches.allElementsBoundByIndex.first(where: { isFree($0) }) { return found }
            timed("Rollen") { app.swipeUp(velocity: .slow) }
        }
        return matches.allElementsBoundByIndex.first { isReachable($0) }
    }

    /// Wartet, bis geladen ist und Balken und Bögen eingelaufen sind.
    func settle() {
        waitForValues()
        Thread.sleep(forTimeInterval: 1.2)
    }

    /// Erstes Element, dessen Beschriftung den Text enthält.
    func element(_ text: String, in type: XCUIElement.ElementType = .any) -> XCUIElement {
        app.descendants(matching: type).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Ein Knopf der App mit genau diesem Namen. Bei offener Tastatur heißt auch deren Taste unten rechts „Fertig“ (Kennung „Done“), und `app.buttons["Fertig"]` träfe oft sie.
    func button(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != 'Done'", name)).firstMatch }

    /// Tippt; liegt das Element weiter unten, wird vorher gescrollt.
    func tap(_ text: String, in type: XCUIElement.ElementType = .button, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(text, in: type)
        guard target.isThere(within: 8) || scroll(to: target) else { XCTFail("„\(text)“ fehlt", file: file, line: line); return }
        waitForPlace(of: target)
        // Den untersten Rand fängt iOS für die Home-Geste ab, dort kommt kein Tipp an. Das kleine iPhone hat sie nicht.
        if !isReachable(target) || (app.frame.height > 800 && target.frame.midY > app.frame.maxY - 40) { _ = scroll(to: target) }
        guard isReachable(target) else { XCTFail("„\(text)“ ist verdeckt", file: file, line: line); return }
        touch(target)
    }

    /// Legt einen Schalter um. Getippt wird wie von einem Menschen mitten auf den Schalter, die Beschriftung daneben reagiert nicht, siehe `spot`.
    /// `isLarge`: In sehr großer Schrift steht der Schalter unten rechts unter dem Text.
    /// `edge`: So weit endet der Schalter vor dem rechten Rand des Bildschirms, wenn in der Zeile rechts davon noch etwas steht, etwa ein Griff.
    /// `turnsOn` und `turnsOff`: So muss der Schalter danach stehen, sonst ist der Test rot. Ein zweites Mal tippt er nicht, das verdeckte einen Fehler der App.
    /// Wo die App ihn von selbst zurückstellen darf, stattdessen `until`: der Satz, an dem man erkennt, dass er wirkte.
    func toggle(_ text: String, isLarge: Bool = false, turnsOn: Bool = false, turnsOff: Bool = false, edge: CGFloat? = nil, until sentence: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(text, in: .switch)
        // Zum Rollen zählt nur die Höhe.
        let height = target.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: isLarge ? 1 : 0.5)).withOffset(CGVector(dx: 0, dy: isLarge ? -22 : 0))
        _ = target.waitForExistence(timeout: 8)
        guard reach(target, at: height) else { XCTFail("Schalter „\(text)“ fehlt", file: file, line: line); return }
        // Rollt die Seite noch nach, hält iOS sie mit dem Tipp nur an, und der Schalter bleibt, wie er ist.
        settle()
        let place = spot(on: target, height: height, edge: edge)
        if let sentence { tap(target, at: place, file: file, line: line) { element(sentence).waitForExistence(timeout: 20) }; return }
        guard turnsOn || turnsOff else { touch(target, at: place); return }
        let wanted = turnsOn ? "1" : "0"
        tap(target, at: place, file: file, line: line) { XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", wanted), object: target)], timeout: 15) == .completed }
    }

    /// Eine Stelle auf dem Schalter selbst, sonst seine Mitte, dort liegt immer der Knauf. In einer Liste ist der Rahmen des Schalters die ganze Zeile, ein Anteil davon traf auch schon einen Griff rechts daneben.
    /// `share`: Anteil der Breite des Schalters.
    private func spot(on target: XCUIElement, height: XCUICoordinate? = nil, edge: CGFloat? = nil, share: CGFloat = 0.5) -> XCUICoordinate {
        // In der Zeile steckt meist der Schalter von iOS als eigenes Element. Er ist rund 63 Punkt breit, alles Breitere ist wieder die Zeile.
        for found in [target, target.descendants(matching: .switch).firstMatch] {
            if let frame = place(of: found), frame.width < 90 { return found.coordinate(withNormalizedOffset: CGVector(dx: share, dy: 0.5)) }
        }
        // Ohne dieses Element, gemessen an den Bildern: Der Schalter endet mit der Zeile oder 14 Punkt davor. 38 Punkt vor ihrem Ende treffen in beiden Fällen seine mittlere Hälfte.
        let end = height ?? target.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5)), shift = (0.5 - share) * 63
        guard let edge else { return end.withOffset(CGVector(dx: -38 - shift, dy: 0)) }
        return end.withOffset(CGVector(dx: app.frame.maxX - edge - 32 - shift - target.frame.maxX, dy: 0))
    }

    /// Nur zum Messen: tippt genau einmal auf den Schalter, `share` als Anteil seiner Breite. `nil`: Er steht danach anders. Sonst, was die App von der Berührung sah.
    func missedFlip(_ text: String, at share: CGFloat) -> String? {
        let target = element(text, in: .switch), before = target.value as? String ?? ""
        touch(target, at: spot(on: target, share: share))
        guard XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value != %@", before), object: target)], timeout: 5) != .completed else { return nil }
        note("TIPP OHNE WIRKUNG \(described(target))")
        return noteMovement("nach wirkungslosem Tipp")
    }

    /// Zieht die Seite am linken Rand, dort liegt kein Knopf, und hält am Ende an. Höhen und Abstand vom Rand als Anteil des Bildschirms.
    /// `.slow` ohne Schwung, sonst rollt die Seite weiter als der Finger.
    func drag(from start: CGFloat, to end: CGFloat, x: CGFloat = 0.02, velocity: XCUIGestureVelocity = .default) {
        guard !Haengewache.shared.isOver else { return }
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: start)), to = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: end))
        timed("Rollen") { from.press(forDuration: 0.05, thenDragTo: to, withVelocity: velocity, thenHoldForDuration: 0.3) }
    }

    /// Rollt, bis `place` frei zwischen Kopfleiste und unterem Rand liegt. Ein ganzer Wisch schöbe ein Ziel knapp unter dem Rand auf dem kleinen
    /// iPhone bis unter die Kopfleiste, wo kein Tipp ankommt. Deshalb kleine Schritte, die am Ende halten, und notfalls einer zurück.
    /// Steht unten eine Leiste fest (`untenFest`), endet die Seite für den Tipp an deren Oberkante.
    /// `side`: Anteil der Breite, an dem gezogen wird, sonst ganz am Rand neben allen Knöpfen.
    private func reach(_ target: XCUIElement, at place: XCUICoordinate, margin: CGFloat = 40, side: CGFloat = 0.02) -> Bool {
        for _ in 0..<40 where !Haengewache.shared.isOver {
            // Der Finger beginnt immer über der Leiste.
            let bar = topOfBar(), start = min(0.7, bar.map { ($0 - 24) / app.frame.height } ?? 0.7)
            if target.exists {
                let top = app.navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0, height = place.screenPoint.y
                if let bar, bar > top + 60 {
                    // In größter Schrift ist ein Ziel oft höher als das, was über der Leiste frei bleibt. Dann zählt nur die Stelle für den Tipp.
                    let isBetween = height > top + 16 && height < bar - 8
                    if isBetween, isReachable(target) || target.frame.height > bar - top { return true }
                    if isInBar(target) { return true }
                    if isBetween || height <= top + 16 { drag(from: 0.4, to: 0.6, x: side); continue }
                    // Kein Schritt ist länger als der freie Platz, sonst spränge das Ziel darüber hinweg.
                    drag(from: start, to: start - min(0.35, (bar - top) * 0.6 / app.frame.height), x: side)
                    continue
                }
                if height > top + 16, isFree(target, margin: margin) { return true }
                if height <= top + 16 { drag(from: 0.4, to: 0.6, x: side); continue }
            }
            drag(from: start, to: max(start - 0.35, 0.15), x: side)
        }
        // Am Ende der Seite geht es nicht weiter.
        return isReachable(target)
    }

    private var bars: XCUIElementQuery { app.descendants(matching: .any).matching(identifier: "leiste-unten") }
    /// Oberkante der Leiste, die unten fest steht. `nil`: Die Seite hat keine.
    private func topOfBar() -> CGFloat? { bars.allElementsBoundByIndex.compactMap { self.place(of: $0) }.filter(app.frame.intersects).map(\.minY).min() }
    private func isInBar(_ target: XCUIElement) -> Bool { isReachable(target) && bars.descendants(matching: target.elementType).matching(NSPredicate(format: "label == %@", target.label)).firstMatch.exists }

    /// Rollt in beide Richtungen, bis die Mitte frei liegt. Für Seiten, auf denen das Ziel auch weiter oben stehen kann.
    func reach(_ target: XCUIElement, side: CGFloat = 0.02) -> Bool { reach(target, at: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), margin: app.frame.height > 800 ? 40 : 0, side: side) }

    /// So lange darf iOS für seinen Rechte-Dialog brauchen. Auf einem frisch gestarteten Simulator waren 21 Sekunden schon zu wenig.
    static let healthDialog: TimeInterval = 90

    /// Tippt in einem Dialog von iOS das erste Element, das genau eine der Beschriftungen trägt. Berührungen dort sieht die App nicht. `picture`: vorher fotografieren.
    func tapFirst(_ labels: [String], timeout: TimeInterval = 15, picture: (name: String, test: XCTestCase)? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let target = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        let isThere = target.waitForExistence(timeout: timeout)
        if let picture { settle(); photograph(picture.name, in: picture.test) }
        guard isThere else { XCTFail("Keines von \(labels) da", file: file, line: line); return }
        waitForPlace(of: target)
        target.tap()
    }

    /// Sichert im Blatt von iOS für Dateien. Liegt dort schon ein Export vom selben Tag, etwa aus einem anderen Test im selben Simulator, fragt iOS nach dem Ersetzen.
    func saveExport(picture: (name: String, test: XCTestCase), file: StaticString = #filePath, line: UInt = #line) {
        tapFirst(["Sichern", "Speichern", "Save"], picture: picture, file: file, line: line)
        let done = "Deine Daten sind gesichert."
        tapFirst(["Ersetzen", "Replace"], unless: element(done))
        expect(done, timeout: 20, file: file, line: line)
    }

    /// Tippt wie `tapFirst`, sobald eine der Beschriftungen da ist. Kommt vorher `other`, war der Tipp nicht nötig.
    private func tapFirst(_ labels: [String], unless other: XCUIElement) {
        let target = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        let either = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in target.exists || other.exists }, object: nil)
        guard XCTWaiter().wait(for: [either], timeout: 20) == .completed, target.exists else { return }
        waitForPlace(of: target)
        target.tap()
    }

    /// Ein Hinweis über der Seite, ohne Rollen zu sehen. `picture`: vor dem Schließen fotografieren.
    func confirmNotice(_ title: String, picture: (name: String, test: XCTestCase)? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts[title].firstMatch, button = alert.buttons["Verstanden"].firstMatch
        XCTAssertTrue(alert.isThere(within: 20), "Der Hinweis „\(title)“ fehlt", file: file, line: line)
        settle()
        if let picture { photograph(picture.name, in: picture.test) }
        guard button.exists, button.isHittable, app.frame.contains(alert.frame) else { XCTFail("Der Hinweis „\(title)“ ist nicht ganz zu sehen", file: file, line: line); return }
        touch(button); settle()
    }

    func expect(_ text: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        expect(element(text), text, timeout, file, line)
    }

    /// Wie `expect`, rollt aber nach unten. Zeilen unter dem Rand gibt es in einer Liste oder einem Formular noch gar nicht.
    func expectBelow(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(text)
        guard !target.waitForExistence(timeout: 4) else { return }
        // Eine feste Zahl Wische reicht irgendwann nicht mehr: In größter Schrift ist die Seite des Assistenten auf dem kleinen iPhone 15 Bildschirme lang.
        // Deshalb bis zum Ende der Seite, dort bewegt ein Wisch nichts mehr. Die 60 begrenzt nur eine Seite, die nie stillsteht.
        var last: [String]?
        for _ in 0..<60 where !Haengewache.shared.isOver {
            if target.exists { break }
            let now = visibleTexts()
            if let now, now == last { break }
            last = now
            timed("Rollen") { app.swipeUp(velocity: .slow) }
        }
        expect(target, text, 2, file, line)
    }

    /// Genau dieser Text. „Wird zurückgenommen“ ist noch nicht „Zurückgenommen“.
    func expect(exactly text: String, timeout: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        expect(app.staticTexts[text].firstMatch, text, timeout, file, line)
    }

    private func expect(_ target: XCUIElement, _ text: String, _ timeout: TimeInterval, _ file: StaticString, _ line: UInt) {
        guard !target.waitForExistence(timeout: timeout) else { return }
        // Das Bild zeigt, was stattdessen da war.
        XCTContext.runActivity(named: "Bild zum Fehler") { step in
            let picture = XCTAttachment(screenshot: app.screenshot())
            picture.name = "fehler-zeile-\(line)"; picture.lifetime = .keepAlways
            step.add(picture)
        }
        // Wuchs „zeile“ nach einem Tipp, kam er an.
        let counter = app.descendants(matching: .any)["rollzaehler"]
        if counter.exists { XCTContext.runActivity(named: "Zähler zum Fehler: \(counter.label)") { _ in } }
        noteMovement("nach fehlendem Text")
        XCTFail("„\(text)“ erscheint nicht", file: file, line: line)
    }

    /// Eigene Knöpfe, die kleiner als 44 × 44 Punkt sind. Bedienelemente von iOS legen ihre Trefferfläche selbst fest.
    /// `inMenu`: Ein Menü von iOS ist offen. Seine Einträge sind immer 250 Punkt breit und in normaler Schrift 42 hoch, das legt iOS fest (gemessen im Lauf 52875850262).
    /// Ausgelassen wird nur ein Knopf dieser Breite ab dieser Höhe, alles andere auf der Seite zählt weiter. Ist gar kein Menü offen, meldet es das, sonst bliebe die Ausnahme unbemerkt stehen.
    func smallTargets(inMenu: Bool = false) -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        var found: [String] = [], open: [any XCUIElementSnapshot] = [root], hasMenu = false
        let system: Set<XCUIElement.ElementType> = [.navigationBar, .toolbar, .tabBar, .segmentedControl, .stepper, .datePicker, .keyboard]
        while let next = open.popLast() {
            if system.contains(next.elementType) { continue }
            let size = next.frame.size
            if inMenu, next.elementType == .button, abs(size.width - 250) < 0.5, size.height > 41 { hasMenu = true; continue }
            // Die Griffe zum Umsortieren zeichnet iOS selbst.
            if next.elementType == .button, !next.label.contains("neu anordnen"), size.width > 0, size.height > 0, min(size.width, size.height) < 43.5 {
                found.append("\(next.label) (\(Int(size.width)) × \(Int(size.height)))")
            }
            open += next.children
        }
        if inMenu, !hasMenu { found.append("kein offenes Menü") }
        return found
    }

    func scroll(to target: XCUIElement) -> Bool {
        // In größter Schrift ist eine Seite auf dem kleinen iPhone über zehn Bildschirme lang.
        for _ in 0..<20 where !Haengewache.shared.isOver {
            guard isFree(target) else { timed("Rollen") { app.swipeUp(velocity: .slow) }; continue }
            // Eine hohe Karte ist auch dann erreichbar, wenn ihre Mitte schon unter der Kopfleiste liegt. Unter der Uhrzeit fängt iOS dort Tipps ab.
            let frame = target.frame
            return frame.height < 100 || frame.midY > 140 || reach(target)
        }
        return isReachable(target)
    }

    /// In kleinen Schritten ohne Schwung. Über der Tastatur ist in sehr großer Schrift so wenig zu sehen, dass `scroll` einen Knopf überspringt.
    func creep(to target: XCUIElement) -> Bool {
        for _ in 0..<20 where !Haengewache.shared.isOver {
            if isFree(target) { return true }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.22))
            timed("Rollen") { from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3) }
        }
        return isFree(target)
    }

    /// Ganz unten fängt iOS das Tippen für die Home-Geste ab. Das kleine iPhone hat sie nicht, dort darf `margin` null sein.
    private func isFree(_ target: XCUIElement, margin: CGFloat = 40) -> Bool { isReachable(target) && target.frame.maxY < app.frame.maxY - margin }

    /// Ein Bild je Bildschirmhöhe bis zum Seitenende.
    func photograph(_ name: String, pages: Int = 1, from start: CGFloat = 0.78, in test: XCTestCase) {
        var last: [String]?
        for page in 1...pages where page == 1 || !Haengewache.shared.isOver {
            let now = pages > 1 ? visibleTexts() : nil
            // Nicht lesbar heißt, die App antwortet nicht. Das ist nie das Ende der Seite.
            if pages > 1, now == nil { XCTFail("\(name)-\(page): Die App antwortet nicht") }
            if page > 1, let now, now == last { return }      // Seite steht still, das Ende ist erreicht
            last = now
            let attachment = XCTAttachment(screenshot: app.screenshot())
            attachment.name = pages == 1 ? name : "\(name)-\(page)"
            attachment.lifetime = .keepAlways
            test.add(attachment)
            for mark in ["umbruch", "umbruch-zeichen", "umbruch-woerter"] {
                let cut = app.descendants(matching: .any).matching(identifier: mark).firstMatch
                if cut.exists { XCTFail("\(attachment.name ?? name): \(cut.label)") }
            }
            if page < pages {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: start)), to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.18))
                timed("Rollen") { from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.3) }
            }
        }
    }

    /// Texte mit ihrer Höhe auf dem Bildschirm, ohne die Leisten.
    private func visibleTexts() -> [String]? {
        guard let root = try? app.snapshot() else { return nil }
        var found: [String] = [], open: [any XCUIElementSnapshot] = [root]
        while let next = open.popLast() {
            if [.tabBar, .navigationBar].contains(next.elementType) { continue }
            // Die Restzeit eines Codes läuft weiter, auch wenn die Seite steht.
            if next.elementType == .staticText, !next.label.hasPrefix("Gilt noch") { found.append("\(next.label)|\(Int(next.frame.minY))") }
            open += next.children
        }
        return found
    }

    /// Wechselt den Bereich. Nach dem Scrollen ist die Leiste eingeklappt und muss erst wieder aufgehen.
    func open(tab: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.tabBars.buttons[tab]
        for _ in 0..<4 where !button.exists { app.swipeDown(velocity: .fast) }
        guard button.waitForExistence(timeout: 5) else { XCTFail("Bereich „\(tab)“ fehlt", file: file, line: line); return }
        touch(button)
        // Das Menü wächst erst aus der Leiste.
        if tab == "Eintragen" { _ = Rueckruf.wait(5) { isReachable(app.buttons["Wasser"].firstMatch) } }
    }

    /// Das Suchfeld der Übungen. Es ist selbst gezeichnet, je nach iOS gilt es XCTest als Suchfeld oder als Textfeld.
    var exerciseSearch: XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Übung suchen")).firstMatch }

    /// Titel eines offenen Blatts: die Kopfleiste einer ganzen Seite oder die Überschrift eines `CompactSheet`. Ein Knopf mit demselben Namen zählt nicht.
    func sheetTitle(_ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "(identifier == 'blatt-titel' AND label == %@) OR (elementType == %d AND identifier == %@)", title, XCUIElement.ElementType.navigationBar.rawValue, title)).firstMatch
    }

    /// Öffnet über das Plus ein Eintragsblatt. `title`: seine Überschrift, wenn sie anders heißt als der Knopf.
    func openEntry(_ name: String, title: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        open(tab: "Eintragen", file: file, line: line)
        // Genau dieser Name: „250 ml Wasser eintragen“ enthält auch „Wasser“.
        let button = app.buttons[name].firstMatch
        guard button.waitForExistence(timeout: 8), isReachable(button) || reach(button, side: 0.06) else { XCTFail("„\(name)“ fehlt im Menü hinter dem Plus", file: file, line: line); return }
        tap(button, file: file, line: line) { sheetTitle(title ?? name).waitForExistence(timeout: 10) }
    }

    /// Krafttraining von der Startseite Fitness aus. Ohne Namen beginnt es leer, über das Menü hinter dem Plus.
    func startTraining(_ routine: String?, file: StaticString = #filePath, line: UInt = #line) {
        backToStart(file: file, line: line)
        guard let routine else { open(tab: "Eintragen", file: file, line: line); tap("Krafttraining leer starten", file: file, line: line); return }
        openRoutine(routine, file: file, line: line)
        tap(app.buttons["Starten"].firstMatch, file: file, line: line) { element("Training ändern").waitForExistence(timeout: 10) }
    }
    /// Die Kachel heißt genau wie die Routine, eine Einheit oder ein Training mit demselben Namen nennt auch den Umfang.
    func openRoutine(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tile = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        guard tile.isThere(within: 8), scroll(to: tile) else { XCTFail("Die Routine „\(name)“ fehlt auf der Startseite", file: file, line: line); return }
        tap(tile, file: file, line: line) { app.buttons["Starten"].firstMatch.waitForExistence(timeout: 10) }
        settle()
    }

    /// Nach einem Training steht noch die Seite der Routine da, von der aus es begann.
    func backToStart(file: StaticString = #filePath, line: UInt = #line) {
        let start = app.buttons["Starten"].firstMatch
        if start.exists, !element("Heutige Aktivität").exists { tap(app.navigationBars.buttons.firstMatch, file: file, line: line) { start.waitForNonExistence(timeout: 8) } }
    }
    /// So viele Trainings mit diesem Namen stehen heute auf der Startseite. Gezählt wird nach der Kennung der Zeile: Zahl und Einheit hält die App mit einem geschützten
    /// Leerzeichen zusammen, eine Suche nach „ min“ fand deshalb nie etwas, und „0 Trainings“ stimmte immer. `testAbschluss` zeigt, dass ein neues hier mitzählt.
    func entries(_ title: String, file: StaticString = #filePath, line: UInt = #line) -> Int {
        settle(); backToStart(file: file, line: line)
        expect("Heutige Aktivität", file: file, line: line); settle()
        return trainings(title).count
    }
    /// Zeilen von Trainings, auf der Startseite und im Verlauf.
    func trainings(_ title: String) -> XCUIElementQuery { app.buttons.matching(NSPredicate(format: "identifier == 'training-eintrag' AND label CONTAINS %@", title)) }

    /// Im Journal steht heute genau so viel Wasser, z. B. „250 ml“. „1.250 ml“ zählt nicht.
    func expectWater(_ amount: String, timeout: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) { expectDrink("Wasser", amount, timeout: timeout, file: file, line: line) }
    func expectDrink(_ drink: String, _ amount: String, timeout: TimeInterval = 20, file: StaticString = #filePath, line: UInt = #line) {
        open(tab: "Journal", file: file, line: line)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label MATCHES %@", drink, ".*[^0-9.]" + amount + "([^0-9].*)?")).firstMatch
        expect(row, "\(drink) \(amount)", timeout, file, line)
    }
}

extension XCTestCase {
    /// Zwischen den Knöpfen der Kopfleiste liegt nur der dunkle Seitengrund. Text oder eine weiße Frage dahinter wäre viel heller.
    @MainActor
    func seeCleanHead(_ user: Bediener, _ place: String, bar given: CGRect? = nil, file: StaticString = #filePath, line: UInt = #line) {
        let bar = given ?? user.app.navigationBars.firstMatch.frame, screen = user.app.frame
        guard bar.height > 20 else { XCTFail("\(place): Kein Bild der Kopfleiste", file: file, line: line); return }
        // Links stehen zwei Knöpfe, rechts zwei, ganz unten beginnt der Übergang.
        seeDark(user, "\(place), Kopfleiste", in: CGRect(x: screen.width * 0.32, y: bar.minY, width: screen.width * 0.30, height: bar.height - 13), file: file, line: line)
    }

    /// Unter einem fest stehenden Knopf liegt nur sein Grund.
    @MainActor
    func seeCleanFoot(_ user: Bediener, _ place: String, under button: CGRect, file: StaticString = #filePath, line: UInt = #line) {
        seeDark(user, "\(place), unter dem Knopf", in: CGRect(x: button.minX, y: button.maxY + 1, width: button.width, height: 6), file: file, line: line)
    }

    /// Ganz unten in der Mitte liegt derselbe Grund wie links am Rand der Karte. Von einer leeren Leiste blieb dort ein dunkler Block stehen.
    @MainActor
    func seeUnbrokenCard(_ user: Bediener, _ place: String, file: StaticString = #filePath, line: UInt = #line) {
        let screen = user.app.frame
        guard let picture = user.app.screenshot().image.cgImage,
              let middle = brightness(picture, screen, at: screen.midX, y: screen.height - 28), let edge = brightness(picture, screen, at: 24, y: screen.height - 28) else { XCTFail("\(place): Kein Bild", file: file, line: line); return }
        XCTAssertGreaterThan(edge, 40, "\(place): Links unten liegt keine Karte, so prüft das Bild nichts", file: file, line: line)
        XCTAssertLessThan(abs(middle - edge), 8, "\(place): Unten in der Mitte liegt ein Block, Helligkeit \(middle) statt \(edge)", file: file, line: line)
    }

    private func brightness(_ picture: CGImage, _ screen: CGRect, at x: CGFloat, y: CGFloat) -> Int? {
        let scale = CGFloat(picture.width) / screen.width
        var byte: [UInt8] = [0]
        guard let part = picture.cropping(to: CGRect(x: (x * scale).rounded(), y: (y * scale).rounded(), width: 1, height: 1)) else { return nil }
        let isDrawn = byte.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        return isDrawn ? Int(byte[0]) : nil
    }

    @MainActor
    private func seeDark(_ user: Bediener, _ place: String, in points: CGRect, file: StaticString, line: UInt) {
        guard let picture = user.app.screenshot().image.cgImage else { XCTFail("\(place): Kein Bild", file: file, line: line); return }
        let scale = CGFloat(picture.width) / user.app.frame.width, area = points.applying(CGAffineTransform(scaleX: scale, y: scale)).integral
        guard let part = picture.cropping(to: area) else { XCTFail("\(place): Kein Ausschnitt", file: file, line: line); return }
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        let isDrawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
            return true
        }
        let brightest = stride(from: 0, to: bytes.count, by: 4).map { min(bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) }.max() ?? 255
        XCTAssertTrue(isDrawn && brightest < 100, "\(place): Es scheint etwas durch, hellster Punkt \(brightest) von 255", file: file, line: line)
    }

    /// Öffnet jede Ansicht, prüft Knopfgrößen und fotografiert sie von oben bis unten.
    @MainActor
    func showScreens(_ screens: [String], pages: Int, prefix: String = "", options: [String] = []) {
        for screen in screens {
            let user = Bediener(screen, options: options)
            XCTAssertTrue(user.app.staticTexts.firstMatch.isThere(within: 20), "\(screen) bleibt leer")
            user.settle()
            let small = user.smallTargets()
            XCTAssertTrue(small.isEmpty, "Zu kleine Knöpfe in \(prefix)\(screen): \(small.joined(separator: ", "))")
            user.photograph(prefix + screen, pages: pages, in: self)
            XCTAssertEqual(user.app.state, .runningForeground, "\(screen) ist abgestürzt")
        }
    }
}
