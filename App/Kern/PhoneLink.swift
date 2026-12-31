import Foundation
import LichtstandKit
import OSLog
import WatchConnectivity

/// Verbindung zur Uhr: schickt den neuesten Stand und nimmt Ereignisse an.
/// Ereignisse liegen bis zur Übergabe auf der Platte, denn iOS weckt die App dafür auch ohne Oberfläche und beendet sie wieder.
@MainActor
final class PhoneLink: NSObject {
    static let shared = PhoneLink()

    /// Empfänger der Uhr-Ereignisse. Beim Setzen wird alles nachgeliefert, was vorher ankam.
    var onEvent: (@MainActor (WatchEvent) -> Void)? { didSet { deliver() } }

    /// Nachrichten zum laufenden Krafttraining, siehe `KraftUhr`.
    var onTraining: (@MainActor (TrainingMessage) -> Void)?

    enum WatchLink { case none, appMissing, ok }

    private struct Content: Equatable { var snapshot: Snapshot, routines: [Routine], exercises: [Exercise], maxHeartRate: Double, wake: PhoneWake?, plannedToday: PlannedStrength?, fillsSets: Bool }
    private var latest: Content?, sent: Content?
    /// Zuletzt ohne vollen Stand geschickter Wecker.
    private var sentWake: PhoneWake?
    /// Der echte Wecker. Er kann schon da sein, bevor es einen Stand zum Senden gibt.
    private var wake: PhoneWake?
    private var isActivated = false
    private var lastUrgent = Date.distantPast
    private let log = Logger(subsystem: "Lichtstand", category: "Uhr")
    /// Ein `applicationContext` darf nur klein sein.
    private static let maxBytes = 60_000
    private static var pendingURL: URL { SharedContainer.directory.appendingPathComponent("uhr-eingang.json") }

    /// Früh beim App-Start aufrufen, damit auch im Hintergrund gelieferte Ereignisse ankommen.
    func activate() {
        guard !isActivated, WCSession.isSupported() else { return }
        isActivated = true
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: Senden

    func send(snapshot: Snapshot, routines: [Routine], exercises: [Exercise], maxHeartRate: Double, plannedToday: PlannedStrength?, fillsSets: Bool) {
        activate()
        let used = Set(routines.flatMap(\.blocks).map(\.exerciseID))
        latest = Content(snapshot: snapshot, routines: routines, exercises: exercises.filter { used.contains($0.id) }, maxHeartRate: maxHeartRate, wake: wake, plannedToday: plannedToday, fillsSets: fillsSets)
        push()
    }

    func setWake(_ new: PhoneWake) {
        guard wake.map({ !new.says($0) }) ?? true else { return }
        wake = new; latest?.wake = new
        push()
    }

    /// Beim Löschen aller Daten: Die Uhr soll den alten Wecker ausdrücklich vergessen.
    func forget() {
        latest = nil; sent = nil; sentWake = nil
        // Ohne Verbindung holt es der nächste Kontakt nach, auch nach einem Neustart der App.
        UserDefaults.standard.set(true, forKey: Self.forgetKey)
        wake = Self.noWake
        push()
    }
    private static let forgetKey = "uhr.vergessen"
    private static var noWake: PhoneWake { PhoneWake(alarm: WakeAlarm().turnedOff(at: Date()), isArmed: false, at: Date()) }

    var watch: WatchLink {
        #if DEBUG
        if Pruefansicht.watchAnswers != nil { return .ok }
        #endif
        guard isActivated, WCSession.default.activationState == .activated, WCSession.default.isPaired else { return .none }
        return WCSession.default.isWatchAppInstalled ? .ok : .appMissing
    }

    /// Eine Nachricht zum laufenden Krafttraining: sofort, wenn die Uhr gerade erreichbar ist, und was ankommen muss, zusätzlich über die Warteschlange von iOS.
    /// `false`: Die Verbindung steht noch nicht. Ohne gekoppelte Uhr oder ohne Lichtstand darauf gibt es niemanden, der es erfahren könnte.
    @discardableResult func send(_ message: TrainingMessage) -> Bool {
        guard WCSession.isSupported() else { return true }
        guard isActivated, WCSession.default.activationState == .activated else { return false }
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return true }
        let session = WCSession.default, payload = message.payload
        if session.isReachable { session.sendMessage(payload, replyHandler: nil, errorHandler: nil) }
        if message.mustArrive { session.transferUserInfo(payload) }
        return true
    }

    /// Trainings, die es hier nicht mehr gibt. Hier und nicht bei den Trainings, denn auch nach „Alle eigenen Daten löschen“ darf die Uhr keines zurückbringen.
    var closed: ClosedTrainings {
        UserDefaults.standard.data(forKey: Self.closedKey).flatMap { try? JSONDecoder().decode(ClosedTrainings.self, from: $0) } ?? ClosedTrainings()
    }
    func remember(_ id: UUID, as fate: ClosedTrainings.Fate) {
        var list = closed
        list.remember(id, as: fate)
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: Self.closedKey)
    }
    func forget(_ id: UUID) {
        var list = closed
        list.forget(id)
        UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: Self.closedKey)
    }
    private static let closedKey = "uhr.verworfen"

    private func push() {
        guard isActivated else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        if wake == nil, UserDefaults.standard.bool(forKey: Self.forgetKey) { wake = Self.noWake; latest?.wake = wake }
        guard let content = latest else { pushWake(over: session); return }
        var comparable = content; comparable.snapshot.updated = .distantPast
        guard comparable != sent else { return }
        do {
            let message = try Self.message(for: content)
            try session.updateApplicationContext(message)
            sent = comparable
            if content.wake != nil { UserDefaults.standard.removeObject(forKey: Self.forgetKey) }
            pushToComplication(message, over: session)
        } catch { log.error("Stand nicht an die Uhr übertragen: \(error.localizedDescription, privacy: .public)") }
    }

    /// Solange es keinen vollen Stand gibt, etwa bei gesperrtem iPhone, geht wenigstens der Wecker hinaus.
    private func pushWake(over session: WCSession) {
        guard let wake, wake != sentWake else { return }
        do {
            try session.updateApplicationContext(try WireFormat.encode(wake))
            sentWake = wake
            UserDefaults.standard.removeObject(forKey: Self.forgetKey)
        } catch { log.error("Wecker nicht an die Uhr übertragen: \(error.localizedDescription, privacy: .public)") }
    }

    /// Der normale Weg weckt die Uhr nicht sofort. Für Komplikationen gibt es 50 dringende Sendungen am Tag, also höchstens alle 30 Minuten eine.
    private func pushToComplication(_ message: [String: Any], over session: WCSession) {
        guard session.isComplicationEnabled, session.remainingComplicationUserInfoTransfers > 0,
              Date().timeIntervalSince(lastUrgent) > 30 * 60 else { return }
        session.transferCurrentComplicationUserInfo(message)
        lastUrgent = Date()
    }

    /// Kürzt bei Bedarf in der Reihenfolge, in der es auf der Uhr am wenigsten fehlt.
    private static func message(for content: Content) throws -> [String: Any] {
        var state = PhoneState(snapshot: content.snapshot, routines: content.routines, exercises: content.exercises, maxHeartRate: content.maxHeartRate, wake: content.wake,
                               plannedToday: content.plannedToday, fillsSets: content.fillsSets)
        func encoded() throws -> (message: [String: Any], bytes: Int) {
            let message = try WireFormat.encode(state)
            return (message, (message[WireFormat.key] as? Data)?.count ?? 0)
        }
        var result = try encoded()
        if result.bytes > maxBytes {
            for i in state.exercises.indices { state.exercises[i].hint = "" }
            result = try encoded()
        }
        if result.bytes > maxBytes {
            state.snapshot.energyCurve = []; state.snapshot.stressCurve = []
            result = try encoded()
        }
        while result.bytes > maxBytes, !state.routines.isEmpty {
            state.routines.removeLast()
            let used = Set(state.routines.flatMap(\.blocks).map(\.exerciseID))
            state.exercises.removeAll { !used.contains($0.id) }
            result = try encoded()
        }
        return result.message
    }

    // MARK: Empfangen

    private func receive(_ event: WatchEvent) {
        switch event {
        // Der Wecker wartet nicht auf die Oberfläche und nicht auf die eigenen Daten.
        case .wakeReadiness(let readiness): Task { await Wecker.shared.report(readiness) }; return
        // „Ich bin wach“ zählt nur als direkte Nachricht mit Antwort. Nachgereicht käme es zu spät.
        case .wakeConfirmed: return
        case .finishedStrength, .effort, .strengthEffort: break
        }
        postpone(event)
        deliver()
    }

    /// Legt ein Ereignis zurück; es kommt beim nächsten Setzen von `onEvent` wieder.
    func postpone(_ event: WatchEvent) { store(pending() + [event]) }

    func forgetPending() { try? FileManager.default.removeItem(at: Self.pendingURL) }

    private func deliver() {
        guard let onEvent else { return }
        let events = pending()
        guard !events.isEmpty else { return }
        forgetPending()
        for event in events { onEvent(event) }
    }

    private func pending() -> [WatchEvent] {
        (try? Data(contentsOf: Self.pendingURL)).flatMap { try? JSONDecoder().decode([WatchEvent].self, from: $0) } ?? []
    }

    private func store(_ events: [WatchEvent]) {
        do { try JSONEncoder().encode(events).write(to: Self.pendingURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        catch { log.error("Ereignis der Uhr nicht gesichert: \(error.localizedDescription, privacy: .public)") }
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        Task { @MainActor in self.push(); Wecker.shared.watchChanged() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Wechsel auf eine andere Uhr: neu verbinden und den Stand noch einmal schicken.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
        Task { @MainActor in self.sent = nil; self.sentWake = nil }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.sent = nil; self.sentWake = nil; self.push(); Wecker.shared.watchChanged() }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if let message = TrainingMessage(payload: userInfo) { Task { @MainActor in self.onTraining?(message) }; return }
        guard let event = try? WireFormat.decode(WatchEvent.self, from: userInfo) else { return }
        Task { @MainActor in self.receive(event) }
    }

    /// Lichtstand ist auf der Uhr gerade offen. Läuft hier ein gemeinsames Training, sieht sie es gleich.
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in self.onTraining?(.ask) }
    }

    /// Ein Schritt im laufenden Krafttraining. iOS weckt die App dafür auch im Hintergrund.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let message = TrainingMessage(payload: message) else { return }
        Task { @MainActor in self.onTraining?(message) }
    }

    /// „Ich bin wach“ mit Antwort. iOS weckt die App dafür auch im Hintergrund.
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        let answer = Answer(send: replyHandler)
        guard case .wakeConfirmed(let confirmation)? = try? WireFormat.decode(WatchEvent.self, from: message) else { answer.give(WakeReply(isOff: false)); return }
        Task { @MainActor in answer.give(await Wecker.shared.confirm(confirmation)) }
    }
}

/// Trägt den Antwort-Rückruf auf den Hauptthread. Er ist im SDK nicht als `Sendable` markiert, wird hier aber genau einmal aufgerufen.
private struct Answer: @unchecked Sendable {
    let send: ([String: Any]) -> Void
    func give(_ reply: WakeReply) { send((try? WireFormat.encode(reply)) ?? [:]) }
}

extension AppModel {
    /// Übernimmt ein Ereignis der Uhr. Das Training steht dann schon in Apple Health und wird nicht noch einmal geschrieben.
    func receive(_ event: WatchEvent) {
        guard !event.isForOlderPhone else { return }
        // Beispieldaten nicht mit echten Einträgen mischen: Dann wartet es auf den nächsten Start.
        guard !showsSamples else { PhoneLink.shared.postpone(event); return }
        switch event {
        case .finishedStrength(let session, _):
            // Eine Uhr mit dieser Fassung schickt daneben eine Nachricht, die auch kennt, was wieder geöffnet wurde. Die zählt zuerst.
            KraftUhr.shared.afterMessages { [weak self] in self?.takeFinished(session, writesIfNeeded: false) }
        case .effort(let workoutID, let value):
            update(\.efforts) { $0[workoutID] = value }
        case .strengthEffort(let sessionID, let value):
            // Danach, sonst gäbe es das Training vielleicht noch nicht.
            KraftUhr.shared.afterMessages { [weak self] in
                self?.update(\.sessions) { list in if let i = list.firstIndex(where: { $0.id == sessionID }) { list[i].effort = value } }
            }
        // Gehen in `PhoneLink` direkt an den Wecker.
        case .wakeReadiness, .wakeConfirmed: break
        }
    }
    /// Ein auf der Uhr beendetes Krafttraining. Es kommt über zwei Wege, damit es sicher ankommt, und zählt trotzdem einmal: Läuft es hier noch, endet es,
    /// ist es schon gesichert, kommt nur dazu, was fehlt. `writesIfNeeded`: Konnte die Uhr nicht messen, trägt das iPhone es in Apple Health ein.
    /// Eine ältere Uhr hat es immer selbst getan, sagt es aber nicht.
    func takeFinished(_ session: StrengthSession, last: StrengthSession? = nil, writesIfNeeded: Bool) {
        guard PhoneLink.shared.closed.fate(of: session.id) == nil else { return }
        defer { if writesIfNeeded { writeStrengthIfNeeded(session.id) } }
        if let control = TrainingAblauf.shared.control, control.id == session.id, !control.isClosed { control.finish(with: session, last: last); return }
        if data.sessions.contains(where: { $0.id == session.id }) {
            update(\.sessions) { list in if let i = list.firstIndex(where: { $0.id == session.id }) { list[i].complete(with: session, last: last) } }
            return
        }
        // Ohne einen erledigten Satz gibt es nichts zu zeigen. Zeit und Puls stehen als Training der Uhr in Apple Health.
        guard session.doneSets > 0 else { PhoneLink.shared.remember(session.id, as: .empty); return }
        var done = session.restoringCooldown(from: data.routines)
        if done.end == nil { done.end = Date() }
        if !writesIfNeeded { done.endedOnOlderWatch() }
        done.takeNotes(from: data.routines.first { $0.id == done.routineID })
        // In einen eigenen Wert: Die Änderung darf nichts aus dem Modell lesen.
        let new = done
        update(\.sessions) { list in list.append(new) }
        // Die Uhr meldet sich erst nach dem Aufräumen beim Laden. Eine dort benutzte mitgelieferte Routine ist dann wieder da.
        let missing = StarterRoutines.missing([new.routineID].compactMap { $0 }, in: data.routines)
        if !missing.isEmpty { update(\.routines) { $0 += missing } }
    }
}
