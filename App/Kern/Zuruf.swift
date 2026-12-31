#if DEBUG
import Foundation
import LichtstandUI
import UIKit

/// Rufe eines Bedientests an die laufende App. So hängt kein Test davon ab, wie schnell der Mac ist.
enum Zuruf {
    private static let lock = NSLock()
    private static var shift: TimeInterval = 0
    /// So weit ist die Uhr der Gespräche seit dem Start vorgestellt.
    static var clockShift: TimeInterval { lock.withLock { shift } }

    private static var isCalendarFixed = false
    /// Der nachgestellte Kalender nimmt wieder Einträge an.
    static var fixesCalendar: Bool { lock.withLock { isCalendarFixed } }

    /// `lichtstand.kalender.geht`: Das Eintragen scheitert ab jetzt nicht mehr. `lichtstand.uhr.vor`: Die Uhr der Gespräche springt eine Viertelstunde vor, mit `lichtstand.uhr.morgen` fünf Stunden. `lichtstand.bewegungen`: Die App nennt, was sich gerade bewegt. `lichtstand.bist.du.da`: Sie antwortet, sobald sie Zeit hat. `lichtstand.aenderung.getippt`: Jemand hat die Mitteilung „Eine Änderung wartet auf dich“ angetippt. `lichtstand.wiederholungen.getippt`: Jemand hat auf dem Sperrbildschirm „Wiederholungen eintragen“ angetippt.
    static let listens: Void = {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Zuruf.lock.withLock { Zuruf.shift += 15 * 60 }
        }, "lichtstand.uhr.vor" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Zuruf.lock.withLock { Zuruf.shift += 5 * 3600 }
        }, "lichtstand.uhr.morgen" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Zuruf.lock.withLock { Zuruf.isCalendarFixed = true }
        }, "lichtstand.kalender.geht" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Task { @MainActor in Bewegungsmelder.show() }
        }, "lichtstand.bewegungen" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in Zuruf.tell("lichtstand.da") }, "lichtstand.bist.du.da" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Task { @MainActor in Mitteilungsziel.shared.opensChanges = true }
        }, "lichtstand.aenderung.getippt" as CFString, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, nil, { _, _, _, _, _ in
            Task { @MainActor in TrainingAblauf.shared.open(.amount) }
        }, "lichtstand.wiederholungen.getippt" as CFString, nil, .deliverImmediately)
        for halt in Halt.allCases {
            CFNotificationCenterAddObserver(center, nil, { _, _, name, _, _ in
                if let name { Halt.called(name.rawValue as String) }
            }, halt.name as CFString, nil, .deliverImmediately)
        }
    }()

    /// Ruft zurück an den Bedientest.
    static func tell(_ name: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true) }

    /// Meldet dem Bedientest jede Berührung, die in der App ankommt. So unterscheidet er einen Tipp, den der Simulator verlor, von einem, auf den die App nicht reagiert.
    /// Zugesehen wird nur, kein Fenster und keine Geste kommt dazu, die selbst einen Tipp abfangen könnte.
    @MainActor static let reportsTouches: Void = {
        guard let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:))),
              let watched = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEventWatched(_:))) else { return }
        method_exchangeImplementations(original, watched)
    }()

    @MainActor private static var trace: [String] = []
    /// Die letzten Berührungen: wo, worauf und wie sie endeten. Kam ein Tipp an und bewirkte nichts, steht hier, warum.
    @MainActor static var touches: String { trace.isEmpty ? "nichts" : trace.joined(separator: "; ") }
    @MainActor private static var isRolling = false
    @MainActor private static var began: TimeInterval = 0
    /// Vor der Zustellung: Rollt die Seite unter dem Finger noch, hält iOS sie mit dem Tipp an, und danach wäre davon nichts mehr zu sehen.
    @MainActor fileprivate static func look(_ event: UIEvent) {
        guard event.type == .touches, let touch = event.allTouches?.first(where: { $0.phase == .began }) else { return }
        began = touch.timestamp; isRolling = false
        var view = touch.view ?? touch.window?.hitTest(touch.location(in: touch.window), with: nil)
        while let current = view {
            if let area = current as? UIScrollView, area.isDragging || area.isDecelerating { isRolling = true }
            view = current.superview
        }
    }
    /// Nach der Zustellung, dann steht fest, welche Gesten sie genommen haben.
    @MainActor fileprivate static func follow(_ event: UIEvent) {
        guard event.type == .touches else { return }
        for touch in event.allTouches ?? [] where [.began, .ended, .cancelled].contains(touch.phase) {
            let phase = switch touch.phase { case .began: "Beginn"; case .ended: "Ende"; default: "Abbruch" }
            let place = touch.location(in: nil), target = touch.view.map { String(describing: type(of: $0)).prefix(40) } ?? "nichts"
            let taken = (touch.gestureRecognizers ?? []).filter { [.began, .changed, .ended].contains($0.state) }.map { String(describing: type(of: $0)).prefix(40) }
            let gestures = taken.isEmpty ? "" : " für \(taken.joined(separator: ", "))"
            var note = " nach \(Int((touch.timestamp - began) * 1000)) ms"
            if touch.phase == .began { note = isRolling ? ", Seite rollt" : "" }
            trace.append("\(phase) \(Int(place.x)),\(Int(place.y)) auf \(target)\(gestures)\(note)")
        }
        trace = Array(trace.suffix(6))
    }

    @MainActor private static var lastEnd: TimeInterval = 0
    @MainActor private static var ends = 0
    /// Jede Berührung einmal, auch wenn iOS sie ein zweites Mal zustellt. Auch eine abgebrochene kam an.
    /// Zwei Namen im Wechsel: Gleiche Rufe kurz hintereinander darf das System zu einem zusammenfassen, dann fiele ein doppelter Tipp nicht auf.
    @MainActor fileprivate static func seen(_ event: UIEvent) {
        guard event.type == .touches, let end = event.allTouches?.filter({ $0.phase == .ended || $0.phase == .cancelled }).map(\.timestamp).max(), end > lastEnd else { return }
        lastEnd = end; ends += 1
        tell(ends % 2 == 0 ? "lichtstand.beruehrt.a" : "lichtstand.beruehrt.b")
    }

    @MainActor private static var haptics = 0
    /// Meldet dem Bedientest jede Haptik der App, wieder mit zwei Namen im Wechsel. Der Simulator spürt nichts, und was iOS selbst spielt, zählt nicht mit.
    @MainActor static let reportsHaptics: Void = {
        HapticTouch.report = { _ in
            haptics += 1
            tell(haptics % 2 == 0 ? "lichtstand.haptik.a" : "lichtstand.haptik.b")
        }
    }()
}

extension UIApplication {
    /// Nach dem Tausch in `Zuruf.reportsTouches` ist das hier `sendEvent`, und der Aufruf darin meint das Original von iOS.
    @objc fileprivate func sendEventWatched(_ event: UIEvent) {
        Zuruf.seen(event)
        Zuruf.look(event)
        sendEventWatched(event)
        Zuruf.follow(event)
    }
}

/// Hält Nachgestelltes fest, bis der Test mit `Bediener.release` ruft. Eine feste Dauer wäre eine Wette darauf, wie schnell der Mac bedient.
/// Dieselbe Liste steht in `UITests/Hilfen.swift`, `Scripts/pruefe.sh` vergleicht beide.
enum Halt: String, CaseIterable, Sendable {
    /// Der Rest der Antwort, das Ergebnis der Suche, jedes Rechnen und jedes Zurücknehmen mit `-angehalten`.
    case antwort, suche, rechnen, zuruecknehmen
    /// Die fremde KI meldet sich mit dem Code, das Netz kommt wieder, die KI zieht ihren Vorschlag zurück.
    case ki, netz, rueckzug
    /// Mit `-laden-haelt`: zuerst das Lesen der eigenen Daten, danach das Lesen aus Apple Health.
    case laden
    /// Mit `-bild-haelt`: das Bild zum Teilen auf der Seite Biologie. Mit `-sichern-haelt`: die Antwort der Fotos-App. Mit `-auswahl-haelt`: das Laden eines ausgewählten Fotos. Mit `-ausloeser-haelt`: das Foto der Kamera.
    case bild
    /// Mit `-sichern-haelt`: Die Fotos-App hat zu lange nicht geantwortet.
    case frist
    /// Mit `-loeschen-haelt`: Das Training ist aus der Liste, der Rest seines Löschens steht noch aus.
    case loeschen
    /// Eine Meldung, die sonst nach ein paar Sekunden von selbst verschwindet, siehe `Kurzmeldung`.
    case meldung

    var name: String { "lichtstand.weiter.\(rawValue)" }
    private static let lock = NSLock()
    private static var waiting: [Halt: Set<UUID>] = [:]
    private static var early: Set<Halt> = []

    static func called(_ name: String) { allCases.first { $0.name == name }?.release(isKept: true) }

    /// Lässt alles durch, was gerade wartet. `isKept`: Wartet noch nichts, gilt der Ruf für das Nächste. Beim Rechnen nicht, dort ruft der Test, bis die Werte da sind.
    func release(isKept: Bool) {
        Self.lock.withLock {
            if Self.waiting[self]?.isEmpty == false { Self.waiting[self] = [] } else if isKept, self != .rechnen { Self.early.insert(self) }
        }
    }
    /// Für Fragen, die immer wieder kommen: ob inzwischen gerufen wurde. Jeder Ruf zählt einmal.
    func take() -> Bool { Self.lock.withLock { Self.early.remove(self) != nil } }

    /// `goesOn`: Wird es falsch, endet das Warten auch ohne Ruf.
    func wait(while goesOn: () -> Bool = { true }) async {
        let id = UUID()
        let isFree = Self.lock.withLock { () -> Bool in
            if Self.early.remove(self) != nil { return true }
            Self.waiting[self, default: []].insert(id)
            return false
        }
        guard !isFree else { return }
        while goesOn(), !Task.isCancelled, Self.lock.withLock({ Self.waiting[self]?.contains(id) == true }) { try? await Task.sleep(for: .milliseconds(100)) }
        Self.lock.withLock { _ = Self.waiting[self]?.remove(id) }
    }
}

/// Kommt die App in einem Bedientest nicht zur Ruhe oder bewirkt ein Tipp nichts, nennt der Melder jede laufende Animation, jede rollende Fläche, jede Geste, die nicht endet, und die letzten Berührungen.
/// Vor dem Ruf gibt es ihn nicht, damit das Messen nichts zeichnet und keinen Tipp abfängt.
@MainActor
enum Bewegungsmelder {
    private static var window: UIWindow?

    static func show() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first else { return }
        let text = report(scenes.flatMap(\.windows).filter { $0 !== window })
        // Das vorige verschwindet sofort, sonst läse ein Test bei zwei schnellen Rufen die alte Meldung.
        window?.isHidden = true; window = nil
        // Ein eigenes Fenster: Hinter einem offenen Blatt sieht ein Test sonst nichts.
        let new = UIWindow(windowScene: scene)
        new.frame = CGRect(x: 0, y: 0, width: 1, height: 1); new.windowLevel = .alert + 1; new.isUserInteractionEnabled = false
        let field = UIView(frame: new.bounds)
        field.isAccessibilityElement = true; field.accessibilityIdentifier = "bewegungen"; field.accessibilityLabel = text
        new.addSubview(field); new.isHidden = false
        window = new
        Task {
            try? await Task.sleep(for: .seconds(20))
            if window === new { new.isHidden = true; window = nil }
        }
    }

    private static func report(_ windows: [UIWindow]) -> String {
        var lines: [String] = []
        for window in windows {
            collect(window.layer, isHidden: window.isHidden, into: &lines)
            scrolling(window, into: &lines)
        }
        let known = Set(lines)
        let moving = known.isEmpty ? "nichts bewegt sich" : known.sorted().prefix(25).joined(separator: " | ")
        return "\(moving). Zuletzt berührt: \(Zuruf.touches). \(Zeichenzaehler.report). Prozessor \(workingTime) von \(String(format: "%.2f", CACurrentMediaTime())) s"
    }

    /// Sekunden, die der Prozessor bisher für die App gerechnet hat, siehe `BilderTests.testRechenzeit`.
    private static var workingTime: String {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let seconds = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        return String(format: "%.2f", seconds)
    }

    private static func collect(_ layer: CALayer, isHidden: Bool, into lines: inout [String]) {
        let isGone = isHidden || layer.isHidden || layer.opacity == 0
        for key in layer.animationKeys() ?? [] {
            guard let animation = layer.animation(forKey: key) else { continue }
            let owner = layer.delegate.map { String(describing: type(of: $0)) } ?? String(describing: type(of: layer))
            let path = (animation as? CAPropertyAnimation)?.keyPath ?? key
            // Glas folgt damit immer seiner Form, auch wenn alles ruht.
            if path.hasPrefix("match-") { continue }
            let age = animation.beginTime > 0 ? CACurrentMediaTime() - animation.beginTime : 0
            var line = "\(owner).\(path) \(String(format: "%.1f", animation.duration)) s"
            line += " mal \(animation.repeatCount), seit \(Int(age)) s"
            if isGone { line += ", verborgen" }
            lines.append(line)
        }
        for child in layer.sublayers ?? [] { collect(child, isHidden: isGone, into: &lines) }
    }

    private static func scrolling(_ view: UIView, into lines: inout [String]) {
        if let scroll = view as? UIScrollView {
            let states = [(scroll.isTracking, "berührt"), (scroll.isDragging, "gezogen"), (scroll.isDecelerating, "rollt aus"), (scroll.isScrollAnimating, "rollt von selbst")]
            let active = states.filter { $0.0 }.map { $0.1 }
            if !active.isEmpty { lines.append("\(String(describing: type(of: scroll))) \(active.joined(separator: ", ")) bei \(Int(scroll.contentOffset.y)) von \(Int(scroll.contentSize.height))") }
        }
        // Eine Geste, die nicht endet, schluckt den nächsten Tipp.
        for gesture in view.gestureRecognizers ?? [] where gesture.state == .began || gesture.state == .changed {
            lines.append("\(String(describing: type(of: gesture))) an \(String(describing: type(of: view))) läuft")
        }
        for child in view.subviews { scrolling(child, into: &lines) }
    }
}
#endif
